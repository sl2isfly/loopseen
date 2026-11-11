package com.loopseen.app.collect.todo

import com.loopseen.app.collect.Node
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class TodoPipelineTest {
    private class FakeSink : TodoSink {
        val inserted = ArrayList<String>()
        var done = 0
        override fun insert(phrase: String, ts: Long): Boolean { inserted += phrase; return true }
        override fun markRecentDone(since: Long): Int { done++; return 1 }
    }

    private val W = 1000
    private fun list() = Node(null, null, "com.kakao.talk:id/chat_log_recycler_list", "RecyclerView", 3)
    // mine=false → 왼쪽(상대), true → 오른쪽(나)
    private fun msg(mine: Boolean, t: String) =
        Node(t, null, "com.kakao.talk:id/message", "TextView", 5, true, if (mine) 600 else 50, if (mine) 950 else 400)
    private fun screen(vararg m: Pair<Boolean, String>) = listOf(list()) + m.map { msg(it.first, it.second) }

    private val a = false to "오늘 뭐해?"
    private val ask = true to "도서관 책 반납해야 되는데"
    private val done = true to "반납했다"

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

    @Test fun doneSignalMarks() {
        val s = FakeSink(); val p = TodoPipeline(s)
        p.onChatScreen(screen(a), W, 1000)
        p.onChatScreen(screen(a, ask), W, 2000)
        p.onChatScreen(screen(a, ask, done), W, 3000)
        assertEquals(1, s.done)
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
        assertEquals(0, p.onChatScreen(listOf(Node("친구", null, null, null, 1)), W, 1500))
        assertEquals(0, p.onChatScreen(screen(a, ask), W, 2000))
    }

    @Test fun todoGateOff() {
        assertFalse(TodoPipeline.shouldReadChat("com.kakao.talk", false, false))
        assertTrue(TodoPipeline.shouldReadChat("com.kakao.talk", false, true))
        assertFalse(TodoPipeline.shouldReadChat("com.kakao.talk", true, true))
        assertFalse(TodoPipeline.shouldReadChat("com.android.chrome", false, true))
    }
}
