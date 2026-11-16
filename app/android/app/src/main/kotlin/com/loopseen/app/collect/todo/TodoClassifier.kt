package com.loopseen.app.collect.todo

import java.io.File
import java.io.InputStream
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.text.Normalizer
import java.util.zip.CRC32

/**
 * 자모·음절 조각 해시 + 로지스틱 회귀. 특징은 app/tool/todo_clf/featurize.py와 똑같이 만든다.
 * 한글 음절은 계산으로 초성·중성·(종성) 자모(U+1100.., U+1161.., U+11A8..)로 나눠서
 * 자모 한 개만 다른 오타(샀어→삿어)도 조각 대부분을 같이 쓴다.
 * 입력은 올바른 UTF-16(짝 없는 서로게이트 없음)이라고 가정한다.
 * 파일 형식: "TDC1" + u32 LE [version, buckets, classes, maxCps] + W(C*B f32 LE) + b(C f32 LE) + CRC32(앞 전부).
 * version 2 = 자모 특징(1 = 옛 음절 2/3-gram, 특징이 달라 거부).
 */
class TodoClassifier private constructor(
    val version: Int, val buckets: Int, private val maxCps: Int,
    private val w: FloatArray, private val b: FloatArray,
) : TodoModel {

    companion object {
        private const val HEADER = 20
        private const val CLASSES = 3

        const val FORMAT_VERSION = 2
        private val JAMO_ORDERS = intArrayOf(2, 3)
        private val SYL_ORDERS = intArrayOf(2)
        private const val JAMO_TAIL = 8
        private const val SYL_TAIL = 4
        private const val TAG_JAMO = 0x00
        private const val TAG_SYL = 0x40
        private const val TAG_TAIL = 0x80

        private fun fnv1a(prefix: Int, cps: IntArray, from: Int, n: Int): Int {
            var h = 0x811C9DC5.toInt()
            h = (h xor prefix) * 0x01000193
            val bytes = String(cps, from, n).toByteArray(Charsets.UTF_8)
            for (x in bytes) h = (h xor (x.toInt() and 0xFF)) * 0x01000193
            return h
        }

        private fun isWs(cp: Int) = Character.isWhitespace(cp) || cp == 0xA0

        /** featurize.prep 뒤의 글자들(마지막 maxCps개). */
        private fun prep(text: String, maxCps: Int): IntArray {
            val t = Normalizer.normalize(text, Normalizer.Form.NFC)
            val kept = ArrayList<Int>(t.length)
            var pending = false
            var i = 0
            while (i < t.length) {
                val cp = t.codePointAt(i)
                i += Character.charCount(cp)
                if (Character.getType(cp) == Character.FORMAT.toInt()) continue
                if (isWs(cp)) { pending = kept.isNotEmpty(); continue }
                if (pending) { kept.add(0x20); pending = false }
                kept.add(if (cp in 'A'.code..'Z'.code) cp + 32 else cp)
            }
            val from = maxOf(0, kept.size - maxCps)
            return IntArray(kept.size - from) { kept[from + it] }
        }

        /** 앞뒤 표시(2, 3)를 붙인 자모 열. 음절은 계산으로 나눔(플랫폼 NFD 안 씀). */
        private fun jamoSeq(cps: IntArray): IntArray {
            val out = ArrayList<Int>(cps.size * 3 + 2)
            out.add(2)
            for (c in cps) {
                val o = c - 0xAC00
                if (o in 0 until 11172) {
                    out.add(0x1100 + o / 588)
                    out.add(0x1161 + (o % 588) / 28)
                    if (o % 28 != 0) out.add(0x11A7 + o % 28)
                } else out.add(c)
            }
            out.add(3)
            return out.toIntArray()
        }

        private fun grams(seq: IntArray, orders: IntArray, tail: Int, tag: Int, mask: Int, res: ArrayList<Int>) {
            for (n in orders) {
                for (s in 0..seq.size - n) {
                    res.add(fnv1a(tag or n, seq, s, n) and mask)
                    if (s >= seq.size - tail) res.add(fnv1a(tag or TAG_TAIL or n, seq, s, n) and mask)
                }
            }
        }

        fun features(text: String, buckets: Int = 65536, maxCps: Int = 64): IntArray {
            val cps = prep(text, maxCps)
            val syl = IntArray(cps.size + 2).also { it[0] = 2; cps.copyInto(it, 1); it[it.size - 1] = 3 }
            val mask = buckets - 1
            val res = ArrayList<Int>(cps.size * 12 + 8)
            grams(jamoSeq(cps), JAMO_ORDERS, JAMO_TAIL, TAG_JAMO, mask, res)
            grams(syl, SYL_ORDERS, SYL_TAIL, TAG_SYL, mask, res)
            return res.toIntArray()
        }

        fun load(input: InputStream): TodoClassifier = parse(input.readBytes())

        fun load(file: File): TodoClassifier = parse(file.readBytes())

        private fun parse(d: ByteArray): TodoClassifier {
            require(d.size >= 24) { "too small" }
            require(d[0] == 'T'.code.toByte() && d[1] == 'D'.code.toByte() &&
                d[2] == 'C'.code.toByte() && d[3] == '1'.code.toByte()) { "bad magic" }
            val bb = ByteBuffer.wrap(d).order(ByteOrder.LITTLE_ENDIAN)
            val version = bb.getInt(4)
            val buckets = bb.getInt(8)
            val classes = bb.getInt(12)
            val maxCps = bb.getInt(16)
            require(version == FORMAT_VERSION) { "bad version $version" }
            require(classes == CLASSES) { "bad classes" }
            require(buckets > 0 && buckets and (buckets - 1) == 0 && buckets <= (1 shl 24)) { "bad buckets" }
            require(maxCps in 1..4096) { "bad maxCps" }
            require(d.size.toLong() == 24L + 4L * classes * buckets + 4L * classes) { "bad size" }
            val crc = CRC32().apply { update(d, 0, d.size - 4) }.value
            require(crc == (bb.getInt(d.size - 4).toLong() and 0xFFFFFFFFL)) { "bad crc" }
            bb.position(HEADER)
            val fb = bb.asFloatBuffer()
            val w = FloatArray(classes * buckets).also { fb.get(it) }
            val b = FloatArray(classes).also { fb.get(it) }
            return TodoClassifier(version, buckets, maxCps, w, b)
        }
    }

    /** [todo, done, none], 합 1. */
    override fun classify(text: String): FloatArray {
        val f = features(text, buckets, maxCps)
        f.sort()
        val logit = b.copyOf()
        // 같은 버킷 개수를 모아 L2 정규화한 값 x = count/norm.
        var sq = 0.0
        var i = 0
        while (i < f.size) {
            var j = i
            while (j < f.size && f[j] == f[i]) j++
            val c = (j - i).toDouble(); sq += c * c; i = j
        }
        val inv = if (sq > 0) (1.0 / Math.sqrt(sq)).toFloat() else 0f
        i = 0
        while (i < f.size) {
            var j = i
            while (j < f.size && f[j] == f[i]) j++
            val x = (j - i) * inv
            for (c in logit.indices) logit[c] += w[c * buckets + f[i]] * x
            i = j
        }
        val m = logit.max()
        var s = 0f
        for (c in logit.indices) { logit[c] = Math.exp((logit[c] - m).toDouble()).toFloat(); s += logit[c] }
        for (c in logit.indices) logit[c] /= s
        return logit
    }
}
