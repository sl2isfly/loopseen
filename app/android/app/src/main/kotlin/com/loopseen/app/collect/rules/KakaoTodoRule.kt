package com.loopseen.app.collect.rules

import com.loopseen.app.collect.Node
import com.loopseen.app.collect.todo.Bubble

// 카톡 대화 화면에서 말풍선 글자와 좌우(내 것/상대 것)만 읽는다. 저장·로그 안 함.
// 말풍선 뷰 ID는 아직 실기기로 확인 전이라 id에 message/bubble이 든 글자 노드로 판정(Task 10에서 확인).
object KakaoTodoRule {
    private const val LIST_ID = "chat_log_recycler_list"
    private const val BROWSER_BAR_ID = "webview_navi_address_bar"

    /** 대화 화면이 아니면 null. 말풍선은 위→아래 순서. */
    fun bubbles(nodes: List<Node>, screenW: Int): List<Bubble>? {
        if (nodes.any { it.shortId == BROWSER_BAR_ID }) return null
        val start = nodes.indexOfFirst { it.shortId == LIST_ID }
        if (start < 0) return null
        val listDepth = nodes[start].depth
        val out = ArrayList<Bubble>()
        for (i in start + 1 until nodes.size) {
            val n = nodes[i]
            if (n.depth <= listDepth) break
            val sid = n.shortId ?: continue
            if (!sid.contains("message") && !sid.contains("bubble")) continue
            val text = n.text?.takeIf { it.isNotBlank() } ?: continue
            if (n.left < 0 || n.right < 0) continue
            out += Bubble(mine = (n.left + n.right) / 2 > screenW / 2, text = text)
        }
        return out
    }
}
