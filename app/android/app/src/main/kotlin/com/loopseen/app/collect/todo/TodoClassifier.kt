package com.loopseen.app.collect.todo

import java.io.File
import java.io.InputStream
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.text.Normalizer
import java.util.zip.CRC32

/**
 * 글자 조각 해시 + 로지스틱 회귀. 특징은 app/tool/todo_clf/featurize.py와 똑같이 만든다.
 * 입력은 올바른 UTF-16(짝 없는 서로게이트 없음)이라고 가정한다.
 * 파일 형식: "TDC1" + u32 LE [version, buckets, classes, maxCps] + W(C*B f32 LE) + b(C f32 LE) + CRC32(앞 전부).
 */
class TodoClassifier private constructor(
    val version: Int, val buckets: Int, private val maxCps: Int,
    private val w: FloatArray, private val b: FloatArray,
) : TodoModel {

    companion object {
        private const val HEADER = 20
        private const val CLASSES = 3

        private fun fnv1a(prefix: Int, cps: IntArray, from: Int, n: Int): Int {
            var h = 0x811C9DC5.toInt()
            h = (h xor prefix) * 0x01000193
            val bytes = String(cps, from, n).toByteArray(Charsets.UTF_8)
            for (x in bytes) h = (h xor (x.toInt() and 0xFF)) * 0x01000193
            return h
        }

        private fun isWs(cp: Int) = Character.isWhitespace(cp) || cp == 0xA0

        fun features(text: String, buckets: Int = 65536, maxCps: Int = 64): IntArray {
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
            val cps = IntArray(kept.size - from + 2)
            cps[0] = 2
            for (k in from until kept.size) cps[k - from + 1] = kept[k]
            cps[cps.size - 1] = 3
            val mask = buckets - 1
            val res = ArrayList<Int>(cps.size * 3)
            for (n in 2..3) {
                for (s in 0..cps.size - n) {
                    res.add(fnv1a(0, cps, s, n) and mask)
                    if (s >= cps.size - 4) res.add(fnv1a(1, cps, s, n) and mask)
                }
            }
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
            require(version == 1) { "bad version" }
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
