package com.loopseen.app.collect.todo

import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class TodoModelHookTest {
    private fun a(t: String) = Bubble(true, t)
    private fun b(t: String) = Bubble(false, t)

    class Fake(val f: (String) -> FloatArray) : TodoModel {
        var calls = 0
        override fun classify(text: String): FloatArray { calls++; return f(text) }
    }

    private val todo = floatArrayOf(0.99f, 0f, 0.01f)
    private val done = floatArrayOf(0f, 0.99f, 0.01f)
    private val none = floatArrayOf(0f, 0.001f, 0.999f)

    @After fun reset() { TodoExtractor.classifier = null }

    private fun scan(vararg bs: Bubble) = TodoExtractor.scan(bs.toList())

    @Test
    fun nullModelUnchanged() {
        TodoExtractor.classifier = null
        val s1 = scan(a("아 맞다 나 도서관 책 반납해야 되는데"))
        assertEquals(listOf("도서관 책 반납해야 함"), s1.hits.map { it.phrase })
        assertEquals("0H", s1.why)
        val s2 = scan(a("파일은 내가 이따 보낼게"))
        assertEquals(1, s2.hits.size)
        assertTrue(s2.hits[0].phrase.contains("파일"))
        assertEquals("0H", s2.why)
        val s3 = scan(a("지금 카톡 보냄"))
        assertTrue(s3.hits.isEmpty())
        assertEquals(0, s3.doneAt)
        assertEquals("0D", s3.why)
    }

    @Test
    fun modelAddsTodo() {
        TodoExtractor.classifier = Fake { todo }
        val s = scan(a("우유 사야뎀"))
        assertEquals(listOf("우유 사야 함"), s.hits.map { it.phrase })
        assertEquals("0M", s.why)
    }

    @Test
    fun nonPredicateYaNeverUsesOtherBubble() {
        TodoExtractor.classifier = Fake { todo }
        // "야근"의 야는 서술이 아님: 상대 말("회의 자료 봤어?")에서 문구를 만들면 안 됨
        val s = scan(b("회의 자료 봤어?"), a("오늘 야근"))
        assertTrue(s.hits.none { it.phrase.contains("회의") })
        val s2 = scan(b("회의 자료 봤어?"), a("내일 야식"))
        assertTrue(s2.hits.none { it.phrase.contains("회의") })
    }

    @Test
    fun modelAddsTodoDeterministic() {
        TodoExtractor.classifier = Fake { todo }
        assertEquals(scan(a("우유 사야뎀")).hits.map { it.phrase }, scan(a("우유 사야뎀")).hits.map { it.phrase })
    }

    @Test
    fun modelTodoBareTakesOther() {
        val f = Fake { todo }
        TodoExtractor.classifier = f
        val s = scan(b("과제 냈어?"), a("해야뎀"))
        assertEquals(1, s.hits.size)
        assertTrue(s.hits[0].phrase.contains("과제"))
        assertTrue(s.why.endsWith("M"))
        assertTrue(f.calls > 0)
    }

    @Test
    fun modelTodoNoObjectNoHit() {
        val f = Fake { todo }
        TodoExtractor.classifier = f
        val s = scan(a("해야뎀"))
        assertTrue(s.hits.isEmpty())
        assertEquals("0E", s.why)
        assertTrue(f.calls > 0)
    }

    @Test
    fun modelTodoEmptyWordsTakesOther() {
        val f = Fake { todo }
        TodoExtractor.classifier = f
        val s = scan(b("과제 냈어?"), a("알겠어"))
        assertEquals(1, s.hits.size)
        assertTrue(s.hits[0].phrase.contains("과제"))
        assertTrue(s.why.endsWith("M"))
        assertTrue(f.calls > 0)
    }

    @Test
    fun modelSkipsNoHangul() {
        val f = Fake { todo }
        TodoExtractor.classifier = f
        val s = scan(b("우유 샀어?"), a("😀😀"), a("ㅋㅋㅋ"), a("ㅇㅇ"))
        assertTrue(s.hits.isEmpty())
        assertEquals(0, f.calls)
    }

    @Test
    fun modelLongBubbleCut() {
        TodoExtractor.classifier = Fake { todo }
        val s = scan(a("가".repeat(200)))
        assertEquals(1, s.hits.size)
        assertTrue(s.hits[0].phrase.length <= 20)
    }

    @Test
    fun excludedNeverReachModel() {
        val f = Fake { todo }
        TodoExtractor.classifier = f
        scan(a("너 그거 오늘 해야 돼"), a("미리 확인할 걸"), a("언제 내야되지"))
        assertEquals(0, f.calls)
    }

    @Test
    fun modelDoneClears() {
        TodoExtractor.classifier = Fake { if (it == "사써") done else none.copyOf().also { p -> p[2] = 0f } }
        val s = scan(a("우유 사야 돼"), a("사써"))
        assertTrue(s.hits.isEmpty())
        assertEquals(listOf("우유 사야 함"), s.cleared)
        assertTrue(s.why.contains("1m"))
    }

    @Test
    fun modelDoneNoPriorTodo() {
        TodoExtractor.classifier = Fake { done }
        val s = scan(a("사써"))
        assertTrue(s.hits.isEmpty())
        assertTrue(s.cleared.isEmpty())
        assertEquals(0, s.doneAt)
        assertTrue(s.dones.single().bare)
    }

    @Test
    fun modelDoneOwnWords() {
        TodoExtractor.classifier = Fake { done }
        val s = scan(a("우유 사써"))
        val d = s.dones.single()
        assertFalse(d.bare)
        assertTrue(d.closes("우유 사야 함"))
        assertFalse(d.closes("과제 내야 함"))
    }

    @Test
    fun cancelRuleHit() {
        TodoExtractor.classifier = Fake { none }
        val s = scan(a("우유 사야 돼"))
        if (TodoExtractor.CANCEL_ON) {
            assertTrue(s.hits.isEmpty())
            assertEquals("0X", s.why)
        } else {
            // 취소를 끈 동안은 규칙 hit이 그대로 남아야 함
            assertEquals(1, s.hits.size)
            assertEquals("0H", s.why)
        }
    }

    @Test
    fun cancelSkipsNegAndCommon() {
        TodoExtractor.classifier = Fake { none }
        assertEquals(1, scan(b("카페 예약은 했어?"), a("아직..")).hits.size)
        assertEquals(1, scan(a("이따 자야겠다")).hits.size)
    }

    @Test
    fun belowThresholdNothing() {
        TodoExtractor.classifier = Fake { floatArrayOf(0.4f, 0.3f, 0.3f) }
        val s = scan(a("우유 사야뎀"))
        assertTrue(s.hits.isEmpty())
        assertEquals("0-", s.why)
    }
}
