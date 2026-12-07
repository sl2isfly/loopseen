package com.loopseen.app.collect.todo

import com.loopseen.app.collect.Node
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test

class TodoPipelineTest {
    @Before fun resetModel() { TodoExtractor.classifier = null }

    private data class Close(val phrases: List<String>, val state: String, val since: Long)
    private class FakeSink : TodoSink {
        val inserted = ArrayList<String>()
        val closes = ArrayList<Close>()
        val near = ArrayList<Close>()
        override fun insert(phrase: String, ts: Long): Boolean { inserted += phrase; return true }
        override fun closeByPhrases(phrases: List<String>, state: String, since: Long): Int {
            closes += Close(phrases, state, since); return phrases.size
        }
        override fun closeNear(phrases: List<String>, state: String, since: Long, gapMs: Long): Int {
            near += Close(phrases, state, since); return phrases.size
        }
    }

    private val W = 1000
    private val DAY = 24L * 60 * 60 * 1000
    private fun list() = Node(null, null, "com.kakao.talk:id/chat_log_recycler_list", "RecyclerView", 3)
    // mine=false → 왼쪽(상대), true → 오른쪽(나)
    private fun msg(mine: Boolean, t: String) =
        Node(t, null, "com.kakao.talk:id/message", "TextView", 5, true, if (mine) 600 else 50, if (mine) 950 else 400)
    private fun screen(vararg m: Pair<Boolean, String>) = listOf(list()) + m.map { msg(it.first, it.second) }
    private fun phrase(t: String) = TodoExtractor.scan(listOf(Bubble(true, t))).hits.single().phrase
    private val notChat = listOf(Node("친구", null, null, null, 1))

    private val a = false to "오늘 뭐해?"
    private val ask = true to "도서관 책 반납해야 되는데"
    private val done = true to "반납했다"
    private val uyu = true to "우유 사야 돼"

    @Test fun firstScreenSavesNothing() {
        val s = FakeSink()
        assertEquals(0, TodoPipeline(s).onChatScreen(screen(a, ask), W, 1000))
        assertTrue(s.inserted.isEmpty())
    }

    @Test fun newBubbleSaved() {
        val s = FakeSink(); val p = TodoPipeline(s)
        p.onChatScreen(screen(a), W, 1000)
        assertEquals(1, p.onChatScreen(screen(a, ask), W, 2000))
        assertEquals(1, s.inserted.size)
    }

    // 11-30: 누구와의 대화인지는 설정에서 켰을 때만 넘어오고, 그 값이 저장 호출까지 그대로 감
    @Test fun whoIsPassedOnlyWhenGiven() {
        val whos = ArrayList<String?>()
        val s = object : TodoSink {
            override fun insert(phrase: String, ts: Long) = insertFrom(phrase, ts, null)
            override fun insertFrom(phrase: String, ts: Long, who: String?): Boolean { whos += who; return true }
            override fun closeByPhrases(phrases: List<String>, state: String, since: Long) = 0
            override fun closeNear(phrases: List<String>, state: String, since: Long, gapMs: Long) = 0
        }
        val p = TodoPipeline(s)
        p.onChatScreen(screen(a), W, 1000, "동아리방")
        p.onChatScreen(screen(a, ask), W, 2000, "동아리방")
        p.onChatScreen(screen(a, ask, uyu), W, 3000)
        assertEquals(listOf<String?>("동아리방", null), whos)
    }

    // 12-02: 상대가 새로 보낸 "~ 제출 부탁드립니다"도 저장됨 (화면에 원래 있던 것은 기준선이라 저장 안 함)
    @Test fun askedByOtherSaved() {
        val s = FakeSink(); val p = TodoPipeline(s)
        val req = false to "금요일까지 과제 제출 부탁드립니다"
        p.onChatScreen(screen(a), W, 1000)
        assertEquals(1, p.onChatScreen(screen(a, req), W, 2000))
        assertEquals(listOf("금요일까지 과제 제출해야 함"), s.inserted)
        val s2 = FakeSink()
        assertEquals(0, TodoPipeline(s2).onChatScreen(screen(a, req), W, 1000))
    }

    // 12-02: 부탁이 방에 들어왔을 때 이미 화면에 있었으면(기준선) 내 대답이 올 때 저장하고, 부탁 때 저장했으면 대답 땐 다시 안 함
    @Test fun askedAnswerSavedOnce() {
        val req = false to "금요일까지 과제 제출 부탁드립니다"
        val reply = true to "네 제출할게요"
        val s = FakeSink(); val p = TodoPipeline(s)
        p.onChatScreen(screen(a, req), W, 1000)
        assertEquals(1, p.onChatScreen(screen(a, req, reply), W, 2000))
        assertEquals(listOf("금요일까지 과제 제출해야 함"), s.inserted)
        val s2 = FakeSink(); val p2 = TodoPipeline(s2)
        p2.onChatScreen(screen(a), W, 1000)
        p2.onChatScreen(screen(a, req), W, 2000)
        assertEquals(0, p2.onChatScreen(screen(a, req, reply), W, 3000))
        assertEquals(listOf("금요일까지 과제 제출해야 함"), s2.inserted)
    }

    @Test fun doneSignalMarks() {
        val s = FakeSink(); val p = TodoPipeline(s)
        p.onChatScreen(screen(a), W, 1000)
        p.onChatScreen(screen(a, ask), W, 2000)
        p.onChatScreen(screen(a, ask, done), W, 3000)
        assertEquals(listOf(Close(listOf(phrase(ask.second)), "done", 3000 - DAY)), s.near)
        assertTrue(s.closes.isEmpty())
    }

    // 1. 방 A "우유 사야 돼" 저장 → 방 바꿈 → 방 B "응 먹었어" → 아무것도 안 닫음
    @Test fun unrelatedDoneOtherRoomClosesNothing() {
        val s = FakeSink(); val p = TodoPipeline(s)
        p.onChatScreen(screen(a), W, 1000)
        assertEquals(1, p.onChatScreen(screen(a, uyu), W, 2000))
        p.onChatScreen(notChat, W, 3000)
        val b = false to "밥 먹었어?"
        p.onChatScreen(screen(b), W, 4000)
        p.onChatScreen(screen(b, true to "응 먹었어"), W, 5000)
        assertTrue(s.closes.isEmpty())
    }

    // 1-1. 목록 화면 없이 다른 방으로 바로 넘어가도(알림 눌러 들어감) 앞 방 할 일을 안 닫음
    @Test fun unrelatedDoneAfterDirectRoomJumpClosesNothing() {
        val s = FakeSink(); val p = TodoPipeline(s)
        p.onChatScreen(screen(a), W, 1000)
        p.onChatScreen(screen(a, uyu), W, 2000)
        val b = false to "밥 먹었어?"
        p.onChatScreen(screen(b), W, 4000)
        p.onChatScreen(screen(b, true to "응 먹었어"), W, 5000)
        assertTrue(s.closes.isEmpty())
    }

    // 2. 같은 읽기 안 hit+완료: 그 문구만 닫고 다른 행은 안 건드림
    @Test fun hitAndDoneSameReadClosesOnlyThat() {
        val s = FakeSink(); val p = TodoPipeline(s)
        val hw = true to "과제 내야 돼"
        p.onChatScreen(screen(a), W, 1000)
        p.onChatScreen(screen(a, hw), W, 2000)
        p.onChatScreen(screen(a, hw, false to "ㅇㅋ", uyu, true to "우유 샀어"), W, 3000)
        assertEquals(listOf(phrase(hw.second)), s.inserted)
        assertEquals(listOf(Close(listOf(phrase(uyu.second)), "done", 3000 - DAY)), s.closes)
    }

    // 3. 두 번 읽기: 내 말만 → 저장, 다음 읽기에 상대 "내가 사갈게" → dismissed
    @Test fun takenInLaterReadDismisses() {
        val s = FakeSink(); val p = TodoPipeline(s)
        val tissue = true to "휴지 사가야 돼"
        p.onChatScreen(screen(a), W, 1000)
        assertEquals(1, p.onChatScreen(screen(a, tissue), W, 2000))
        p.onChatScreen(screen(a, tissue, false to "내가 사갈게"), W, 60_000)
        assertEquals(listOf(Close(listOf(phrase(tissue.second)), "dismissed", 60_000 - DAY)), s.closes)
    }

    // 4. 스크롤로 할 일이 화면 밖: 같은 방 "샀으"만 보여도 그 문구를 닫음
    @Test fun doneAfterScrollClosesSavedPhrase() {
        val s = FakeSink(); val p = TodoPipeline(s)
        val o1 = false to "ㅇㅋ"; val o2 = false to "근데"
        p.onChatScreen(screen(a), W, 1000)
        p.onChatScreen(screen(a, uyu), W, 2000)
        p.onChatScreen(screen(a, uyu, o1, o2), W, 3000)
        p.onChatScreen(screen(o1, o2, true to "샀으"), W, 4000)
        assertEquals(listOf(Close(listOf(phrase(uyu.second)), "done", 4000 - DAY)), s.closes)
    }

    // 4-1. 같은 방이어도 다른 일 얘기인 완료 말("빵 먹었어")은 화면 밖 할 일을 안 닫음
    @Test fun unrelatedWordedDoneAfterScrollClosesNothing() {
        val s = FakeSink(); val p = TodoPipeline(s)
        val o1 = false to "ㅇㅋ"; val o2 = false to "근데"
        p.onChatScreen(screen(a), W, 1000)
        p.onChatScreen(screen(a, uyu), W, 2000)
        p.onChatScreen(screen(a, uyu, o1, o2), W, 3000)
        p.onChatScreen(screen(o1, o2, true to "빵 먹었어"), W, 4000)
        assertTrue(s.closes.isEmpty())
    }

    // 낱말 안 겹치는 "샀으"가 이어진 내 말풍선 할 일을 지움 → 전날 말일 수 있으니 closeNear로(가장 최근 것 근처만)
    @Test fun bareDoneOverRunClosesNearOnly() {
        val s = FakeSink(); val p = TodoPipeline(s)
        val old = true to "빨래 해야 돼"
        p.onChatScreen(screen(a, old), W, 1000)
        p.onChatScreen(screen(a, old, uyu), W, 2000)
        p.onChatScreen(screen(a, old, uyu, true to "샀으"), W, 3000)
        assertTrue(s.closes.isEmpty())
        assertEquals(listOf(Close(listOf(phrase(old.second), phrase(uyu.second)), "done", 3000 - DAY)), s.near)
    }

    @Test fun leftChatResets() {
        val s = FakeSink(); val p = TodoPipeline(s)
        p.onChatScreen(screen(a), W, 1000)
        p.onLeftChat()
        // 다시 들어오면 첫 화면으로 쳐서 저장 안 함
        assertEquals(0, p.onChatScreen(screen(a, ask), W, 2000))
        assertTrue(s.inserted.isEmpty())
    }

    @Test fun nonChatScreenReturnsZeroAndResets() {
        val s = FakeSink(); val p = TodoPipeline(s)
        p.onChatScreen(screen(a), W, 1000)
        assertEquals(0, p.onChatScreen(notChat, W, 1500))
        assertEquals(0, p.onChatScreen(screen(a, ask), W, 2000))
    }

    @Test fun todoGateOff() {
        assertFalse(TodoPipeline.shouldReadChat("com.kakao.talk", false, false))
        assertTrue(TodoPipeline.shouldReadChat("com.kakao.talk", false, true))
        assertFalse(TodoPipeline.shouldReadChat("com.kakao.talk", true, true))
        assertFalse(TodoPipeline.shouldReadChat("com.android.chrome", false, true))
    }

    // 카톡 방이 앞에 있는데 뒤에서 다른 앱 이벤트가 와도 본 기록을 비우면 안 됨(보낸 말이 기준선이 됨)
    @Test fun backgroundEventDoesNotLeaveChat() {
        assertFalse(TodoPipeline.leftChat("com.google.android.gms", "com.kakao.talk"))
        assertTrue(TodoPipeline.leftChat("com.android.chrome", "com.android.chrome"))
        assertTrue(TodoPipeline.leftChat("com.android.chrome", null))
        assertFalse(TodoPipeline.leftChat("com.kakao.talk", "com.android.chrome"))
        val ig = "com.instagram.android"
        assertFalse(TodoPipeline.leftChat("com.google.android.gms", ig, ig))
        assertTrue(TodoPipeline.leftChat("com.kakao.talk", "com.kakao.talk", ig))
    }

    // 서버 판정: 실패(null)면 규칙 hit 저장
    @Test fun judgeFailFallsBackToRule() {
        val s = FakeSink(); val p = TodoPipeline(s)
        var sent: String? = null
        p.judge = TodoJudge { j, cb -> sent = j; cb(null) }
        p.onChatScreen(screen(a), W, 1000)
        p.onChatScreen(screen(a, uyu), W, 2000)
        assertTrue(sent!!.contains("우유 사야 돼"))
        assertEquals(listOf(phrase(uyu.second)), s.inserted)
    }

    // 서버가 할 일 없다고 하면 규칙 hit도 저장 안 함
    @Test fun judgeEmptySavesNothing() {
        val s = FakeSink(); val p = TodoPipeline(s)
        p.judge = TodoJudge { _, cb -> cb(emptyList()) }
        p.onChatScreen(screen(a), W, 1000)
        assertEquals(0, p.onChatScreen(screen(a, uyu), W, 2000))
        assertTrue(s.inserted.isEmpty())
    }

    // 서버 문구로 저장, 후보 아닌 번호(상대 말)는 무시, 가린 값은 되돌림
    @Test fun judgePhraseSaved() {
        val s = FakeSink(); val p = TodoPipeline(s)
        p.judge = TodoJudge { _, cb -> cb(listOf(0 to "상대 일", 1 to "우유 사기", 2 to "<전화1> 전화하기")) }
        p.onChatScreen(screen(a), W, 1000)
        p.onChatScreen(screen(a, uyu, true to "010-1234-5678 전화해야 돼"), W, 2000)
        assertEquals(listOf("우유 사기", "010-1234-5678 전화하기"), s.inserted)
    }

    // 같은 화면에서 이미 끝냈다고 한 할 일은 서버가 뽑아도 저장 안 함
    @Test fun judgeSkipsDoneLater() {
        val s = FakeSink(); val p = TodoPipeline(s)
        p.judge = TodoJudge { _, cb -> cb(listOf(1 to "책 반납")) }
        p.onChatScreen(screen(a), W, 1000)
        p.onChatScreen(screen(a, ask, done), W, 2000)
        assertTrue(s.inserted.isEmpty())
    }
}
