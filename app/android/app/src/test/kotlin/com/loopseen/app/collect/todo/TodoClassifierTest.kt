package com.loopseen.app.collect.todo

import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Test
import java.io.File

class TodoClassifierTest {
    private val binFile = File("src/main/assets/todo_clf.bin")
    private val model by lazy { TodoClassifier.load(binFile) }

    private fun hexToString(h: String): String {
        val b = ByteArray(h.length / 2) { h.substring(it * 2, it * 2 + 2).toInt(16).toByte() }
        return String(b, Charsets.UTF_8)
    }

    private fun argmax(p: FloatArray) = p.indices.maxByOrNull { p[it] }!!

    @Test fun vectorsMatchPython() {
        val lines = javaClass.getResourceAsStream("/todo_clf/vectors.tsv")!!
            .readBytes().toString(Charsets.UTF_8).split("\n").filter { it.isNotEmpty() }
        assertTrue(lines.size >= 20)
        for ((n, line) in lines.withIndex()) {
            val parts = line.split('\t', limit = 3)
            val text = hexToString(parts[0])
            val want = if (parts[1].isEmpty()) emptyList() else parts[1].split(" ").map { it.toInt() }
            assertEquals("line ${n + 1}", want, TodoClassifier.features(text).toList())
        }
    }

    @Test fun longBubbleUsesLast64() {
        val long = "가".repeat(500) + "우유 사야 돼"
        val tail = long.codePoints().toArray().let { String(it, it.size - 64, 64) }
        assertEquals(TodoClassifier.features(tail).toList(), TodoClassifier.features(long).toList())
    }

    @Test fun probsSumToOne() {
        for (t in listOf("우유 사야 돼", "샀어", "ㅋㅋㅋ", "", "오늘 날씨 좋다")) {
            val p = model.classify(t)
            assertEquals(3, p.size)
            assertEquals(1f, p.sum(), 1e-4f)
            assertTrue(p.all { it in 0f..1f })
        }
    }

    @Test fun sanity() {
        assertEquals(0, argmax(model.classify("우유 사야 돼")))
        assertEquals(1, argmax(model.classify("샀어")))
        assertEquals(2, argmax(model.classify("ㅋㅋㅋ 웃기다")))
    }

    @Test fun truncatedThrows() {
        try { TodoClassifier.load(binFile.readBytes().copyOf(1000).inputStream()); fail() }
        catch (e: IllegalArgumentException) { }
        try { TodoClassifier.load(ByteArray(10).inputStream()); fail() }
        catch (e: IllegalArgumentException) { }
    }

    @Test fun badMagicThrows() {
        val b = binFile.readBytes(); b[0] = (b[0] + 1).toByte()
        try { TodoClassifier.load(b.inputStream()); fail() } catch (e: IllegalArgumentException) { }
    }

    @Test fun crcMismatchThrows() {
        val b = binFile.readBytes(); b[b.size / 2] = (b[b.size / 2] + 1).toByte()
        try { TodoClassifier.load(b.inputStream()); fail() } catch (e: IllegalArgumentException) { }
    }

    @Test fun speed() {
        val rnd = java.util.Random(1)
        val syn = List(500) { i -> (0 until 4 + i % 20).map { "가나다라마바사아자차카타파하샀사야돼".let { s -> s[rnd.nextInt(s.length)] } }.joinToString("") }
        repeat(2000) { model.classify(syn[it % 500]) }
        val t0 = System.nanoTime()
        repeat(1000) { model.classify(syn[it % 500]) }
        val ms = (System.nanoTime() - t0) / 1e6 / 1000
        println("classify avg ms = $ms")
        assertTrue("avg $ms ms", ms < 2.0)
    }

    @Test fun loadFromStreamOfAssetBytes() {
        val c = TodoClassifier.load(java.io.ByteArrayInputStream(binFile.readBytes()))
        assertEquals(TodoClassifier.FORMAT_VERSION, c.version)
        assertEquals(2, c.version)
        assertTrue(c.buckets > 0)
    }

    /** 옛 음절 특징용 파일(version 1)은 새 자모 특징과 맞지 않으므로 거부. */
    @Test fun oldVersionRejected() {
        val b = binFile.readBytes()
        java.nio.ByteBuffer.wrap(b).order(java.nio.ByteOrder.LITTLE_ENDIAN).putInt(4, 1)
        val crc = java.util.zip.CRC32().apply { update(b, 0, b.size - 4) }.value.toInt()
        java.nio.ByteBuffer.wrap(b).order(java.nio.ByteOrder.LITTLE_ENDIAN).putInt(b.size - 4, crc)
        try { TodoClassifier.load(b.inputStream()); fail() }
        catch (e: IllegalArgumentException) { assertTrue(e.message!!.contains("version")) }
    }

    /** 자모 한 개 오타는 조각을 절반 넘게 같이 씀. */
    @Test fun typoSharesFeatures() {
        for ((a, b) in listOf("우유 샀어" to "우유 삿어", "이따 보낼게" to "이따 보낼꼐")) {
            val fa = TodoClassifier.features(a).toSet(); val fb = TodoClassifier.features(b).toSet()
            assertTrue("$a/$b", (fa intersect fb).size.toDouble() / (fa union fb).size > 0.45)
        }
    }

    @Test fun fileSize() {
        assertTrue(binFile.length() <= 5L * 1024 * 1024)
    }

    // 모델 "완료" 경로는 지금 사실상 inert: 완료 오타("사써"·"보냇음")는 ADD_DONE 아래라 규칙에 의존한다.
    // 재학습으로 이 값이 ADD_DONE을 넘으면 맨 "다 함"이 화면 밖 할 일을 닫으니 이 테스트와 "집 옴" 류 오탐을 다시 볼 것.
    @Test fun doneTypoStaysBelowAddDone() {
        for (t in listOf("사써", "보냇음")) {
            val p = model.classify(t)
            assertTrue("$t p_done=${p[1]}", p[1] < TodoExtractor.ADD_DONE)
        }
    }
}
