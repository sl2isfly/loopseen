package com.loopseen.app.collect.rules

import com.loopseen.app.collect.Node
import org.junit.Test
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull

class InstagramTodoRuleTest {
    private val k = "com.instagram.android"
    private fun list() = Node(null, null, "$k:id/message_list", "androidx.recyclerview.widget.RecyclerView", 5)
    private fun msg(t: String?, l: Int, r: Int, depth: Int = 9) = Node(t, null, null, "android.widget.TextView", depth, true, l, r)

    // S25 프로브: 상대 말 왼쪽 168, 내 말 오른쪽 끝 1008~1056
    @Test fun probeCoordinates() {
        val bs = InstagramTodoRule.bubbles(listOf(list(), msg("상대말", 168, 600), msg("내말", 700, 1056), msg("긴 내 말", 230, 1008)), 1080)
        assertEquals(listOf(false, true, true), bs!!.map { it.mine })
        assertEquals(listOf("상대말", "내말", "긴 내 말"), bs.map { it.text })
    }

    @Test fun centerAndIdSkipped() {
        val seen = Node("읽음", null, "$k:id/seen_state_text", "android.widget.TextView", 9, true, 900, 1040)
        val bs = InstagramTodoRule.bubbles(listOf(list(), msg("오후 3:12", 450, 630), seen, msg("진짜", 700, 1040)), 1080)
        assertEquals(listOf("진짜"), bs!!.map { it.text })
    }

    @Test fun notDmScreen() {
        assertNull(InstagramTodoRule.bubbles(listOf(msg("x", 168, 600)), 1080))
    }

    @Test fun headerAndOutsideExcluded() {
        val header = Node("상대이름", null, "$k:id/header_title", "android.widget.TextView", 3, true, 200, 600)
        val composer = msg("입력창 밖", 168, 1056, depth = 5)
        val bs = InstagramTodoRule.bubbles(listOf(header, list(), msg(null, 168, 600), msg(" ", 700, 1040), msg("안", 700, 1040), composer), 1080)
        assertEquals(listOf("안"), bs!!.map { it.text })
    }
}
