package com.loopseen.app.collect.todo

import com.loopseen.app.collect.Apps
import com.loopseen.app.collect.Node
import com.loopseen.app.collect.rules.KakaoTodoRule

interface TodoSink {
    fun insert(phrase: String, ts: Long): Boolean
    fun markRecentDone(since: Long): Int
}

// 카톡 대화 화면 → 말풍선 → 새 말풍선의 "해야 할 일"만 저장. 대화 글자는 저장·로그 안 함(phrase만 저장).
class TodoPipeline(private val sink: TodoSink) {
    private val seen = TodoSeen()

    companion object {
        private const val DONE_WINDOW_MS = 10 * 60_000L

        // 토글이 꺼져 있으면 대화 화면 글자를 아예 읽지 않는다
        fun shouldReadChat(pkg: String, browser: Boolean, todoOn: Boolean): Boolean =
            todoOn && pkg == Apps.KAKAO && !browser
    }

    // 디버그 로그용 개수·위치(글자 없음)
    var lastFresh = 0; private set
    var lastHits = 0; private set
    var lastDebug = ""; private set

    /** 저장한 개수. 대화 화면이 아니면 0 (그리고 본 기록을 비움) */
    fun onChatScreen(nodes: List<Node>, screenW: Int, now: Long): Int {
        val bubbles = KakaoTodoRule.bubbles(nodes, screenW)
        if (bubbles == null) { seen.reset(); return 0 }
        val fresh = seen.fresh(bubbles)
        lastFresh = fresh.size; lastHits = 0
        val mine = bubbles.joinToString("") { if (it.mine) "M" else "o" }
        lastDebug = "mine=$mine fresh=${fresh.sorted()}"
        if (fresh.isEmpty()) return 0
        val scan = TodoExtractor.scan(bubbles)
        lastHits = scan.hits.size
        val lastMine = bubbles.lastOrNull { it.mine }?.text
        lastDebug += " at=${scan.hits.map { it.at }} done=${scan.doneAt} why=[${scan.why}]" +
            (lastMine?.let { " last{${TodoExtractor.shape(it)}}" } ?: "")
        var saved = 0
        for (h in scan.hits) if (h.at in fresh && sink.insert(h.phrase, now)) saved++
        if (scan.doneAt != null && scan.doneAt in fresh) sink.markRecentDone(now - DONE_WINDOW_MS)
        return saved
    }

    fun onLeftChat() = seen.reset()
}
