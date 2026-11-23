package com.loopseen.app.collect.todo

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test

class TodoLlmTest {
    @Before fun resetModel() { TodoExtractor.classifier = null }

    @Test fun pseudoRoundTrip() {
        val (out, back) = TodoLlm.pseudo(listOf("내 번호 010-1234-5678", "메일 a.b@x.com 으로, 010-1234-5678 다시"))
        assertEquals("내 번호 <전화1>", out[0])
        assertEquals("메일 <메일2> 으로, <전화1> 다시", out[1])
        assertEquals("010-1234-5678", back["<전화1>"])
        assertEquals("a.b@x.com 보내기", TodoLlm.unpseudo("<메일2> 보내기", back))
    }

    @Test fun pseudoAccount() {
        val (out, back) = TodoLlm.pseudo(listOf("110-123-456789로 보내"))
        assertEquals("<계좌1>로 보내", out[0])
        assertEquals("110-123-456789", back["<계좌1>"])
    }

    @Test fun selectSendsContextBeforeShortReply() {
        val b = listOf(Bubble(false, "우유 샀어?"), Bubble(true, "아직"), Bubble(true, "이따 사갈게"))
        val hits = TodoExtractor.scan(b).hits
        val r = TodoLlm.select(b, hits, setOf(0, 1, 2))
        assertNotNull(r)
        assertEquals(setOf(1, 2), r!!.cand)
        assertEquals(listOf(0, 1, 2), r.lines.map { it.i })
        assertEquals(listOf(false, true, true), r.lines.map { it.me })
    }

    @Test fun selectSkipsOtherSideWithoutShortReply() {
        val b = listOf(Bubble(false, "주말에 뭐해"), Bubble(true, "도서관 가서 과제 해야 돼 진짜로")) // 14자 넘음 → 짧은 대답 아님
        val r = TodoLlm.select(b, TodoExtractor.scan(b).hits, setOf(0, 1))!!
        assertEquals(listOf(1), r.lines.map { it.i })
    }

    @Test fun selectNullWithoutFreshCandidate() {
        val b = listOf(Bubble(false, "우유 사야 돼"), Bubble(true, "ㅋㅋ 그래"), Bubble(true, "우유 사야 돼"))
        assertNull(TodoLlm.select(b, TodoExtractor.scan(b).hits, setOf(0, 1))) // 2는 새 말 아님
    }

    @Test fun requestJsonEscapesAndParses() {
        val lines = listOf(TodoLlm.Line(3, true, "따옴표\" 역슬래시\\ 탭\t", "규칙"), TodoLlm.Line(4, false, "줄"))
        val o = MiniJson(TodoLlm.requestJson(lines)).parseTop() as Map<*, *>
        val ls = o["lines"] as List<*>
        val first = ls[0] as Map<*, *>
        assertEquals("따옴표\" 역슬래시\\ 탭\t", first["t"])
        assertEquals("규칙", first["rule"])
        assertEquals(3.0, first["i"])
        assertTrue((ls[1] as Map<*, *>)["rule"] == null)
    }

    @Test fun parseResponse() {
        assertEquals(listOf(3 to "우유 사기"), TodoLlm.parseResponse("""{"todos":[{"i":3,"phrase":" 우유 사기 "}]}"""))
        assertEquals(emptyList<Pair<Int, String>>(), TodoLlm.parseResponse("""{"todos":[]}"""))
        assertNull(TodoLlm.parseResponse("""{"todos":null}"""))
        assertNull(TodoLlm.parseResponse("not json"))
        assertNull(TodoLlm.parseResponse("""{"error":"x"}"""))
        // 이상한 항목은 건너뜀
        assertEquals(
            listOf(5 to "b"),
            TodoLlm.parseResponse("""{"todos":[{"i":1.5,"phrase":"a"},{"i":-1,"phrase":"a"},{"i":2,"phrase":""},"x",{"i":5,"phrase":"b"}]}"""),
        )
    }
}
