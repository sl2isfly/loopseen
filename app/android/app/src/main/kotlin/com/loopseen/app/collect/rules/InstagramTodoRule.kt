package com.loopseen.app.collect.rules

import com.loopseen.app.collect.Node
import com.loopseen.app.collect.todo.Bubble

// 인스타 DM 대화 화면 → 말풍선(글자만). 저장은 TodoPipeline이 할 일 문구만.
// S25 프로브(11-23): 대화 목록은 message_list(RecyclerView, 화면 폭 전체), 말풍선 글은 ID 없는 TextView.
// 상대 말은 프로필 사진 옆이라 왼쪽 끝이 168(폭의 16%), 내 말은 오른쪽 끝이 1008~1056.
// 읽음 표시(seen_state_text)처럼 ID 있는 줄, 가운데 시각 줄은 말풍선 아님. 상대 이름(header_title)은 목록 밖이라 안 읽음.
object InstagramTodoRule {
    private const val LIST_ID = "message_list"

    fun bubbles(nodes: List<Node>, screenW: Int): List<Bubble>? {
        val start = nodes.indexOfFirst { it.shortId == LIST_ID }
        if (start < 0) return null
        val listDepth = nodes[start].depth
        val theirsMax = screenW * 20 / 100 // 상대 말 왼쪽 끝 상한(216/1080)
        val mineMin = screenW * 85 / 100 // 내 말 오른쪽 끝 하한(918/1080)
        val out = ArrayList<Bubble>()
        for (i in start + 1 until nodes.size) {
            val n = nodes[i]
            if (n.depth <= listDepth) break
            if (n.id != null || !n.visible) continue
            if (n.cls?.endsWith("TextView") != true) continue
            val text = n.text?.takeIf { it.isNotBlank() } ?: continue
            if (n.left < 0 || n.right < 0) continue
            val mine = when {
                n.left <= theirsMax -> false
                n.right >= mineMin -> true
                else -> continue // 가운데(날짜·시각)
            }
            out += Bubble(mine = mine, text = text)
        }
        return out
    }
}
