package com.loopseen.app.collect.rules

import com.loopseen.app.collect.Node
import org.junit.Test
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull

class KakaoTodoRuleTest {
    private val k = "com.kakao.talk"
    private fun list() = Node(null, null, "$k:id/chat_log_recycler_list", "androidx.recyclerview.widget.RecyclerView", 3)
    private fun msg(t: String?, l: Int, r: Int) = Node(t, null, "$k:id/message", "android.widget.TextView", 6, true, l, r)

    @Test fun rightIsMine() {
        val bs = KakaoTodoRule.bubbles(listOf(list(), msg("내말", 700, 1040), msg("상대말", 40, 400)), 1080)
        assertNotNull(bs)
        assertEquals(listOf(true, false), bs!!.map { it.mine })
        assertEquals(listOf("내말", "상대말"), bs!!.map { it.text })
    }

    // S25 프로브 좌표: 긴 내 말 360-840, 긴 상대 말 170-855(가운데 512라 가운데 기준이면 아슬아슬)
    @Test fun probeCoordinates() {
        val bs = KakaoTodoRule.bubbles(listOf(list(), msg("긴 내 말", 360, 840), msg("긴 상대 말", 170, 855)), 1080)
        assertEquals(listOf(true, false), bs!!.map { it.mine })
    }

    @Test fun notChatScreen() {
        assertNull(KakaoTodoRule.bubbles(listOf(msg("x", 40, 400)), 1080))
        val bar = Node("a.com", null, "$k:id/webview_navi_address_bar", "android.widget.EditText", 5)
        assertNull(KakaoTodoRule.bubbles(listOf(bar, list(), msg("x", 40, 400)), 1080))
    }

    @Test fun nonTextSkipped() {
        val room = Node("방 이름", null, "$k:id/title", "android.widget.TextView", 2)
        val outside = Node("밖", null, "$k:id/message", "android.widget.TextView", 3, true, 40, 400)
        val bs = KakaoTodoRule.bubbles(listOf(room, list(), msg(null, 40, 400), msg("  ", 40, 400), msg("진짜", 40, 400), outside), 1080)
        assertEquals(listOf("진짜"), bs!!.map { it.text })
    }
}
