package com.loopseen.app.collect.todo

import com.loopseen.app.collect.Apps
import com.loopseen.app.collect.Node
import com.loopseen.app.collect.rules.KakaoTodoRule

interface TodoSink {
    fun insert(phrase: String, ts: Long): Boolean
    /** 그 문구들 중 since 이후 열린(new|seen) 행을 state(done|dismissed)로. 바꾼 행 수 */
    fun closeByPhrases(phrases: List<String>, state: String, since: Long): Int
    /** closeByPhrases와 같되, 그 중 가장 최근 열린 행에서 gapMs 안의 행만(전날 한 말은 남김). 바꾼 행 수 */
    fun closeNear(phrases: List<String>, state: String, since: Long, gapMs: Long): Int
}

// 카톡 대화 화면 → 말풍선 → 새 말풍선의 "해야 할 일"만 저장. 대화 글자는 저장·로그 안 함(phrase만 저장).
class TodoPipeline(private val sink: TodoSink) {
    private val seen = TodoSeen()
    /** 이 방에서 저장(또는 다시 말)한 문구, 오래된 것부터. 방이 바뀌면 비움. 메모리만. */
    private val roomSaved = ArrayList<String>()

    companion object {
        // 닫기 창: 저장 중복 창(24시간)과 같게. 다시 말하면 행 시각이 갱신됨
        private const val CLOSE_WINDOW_MS = TodoDbLogic.DEDUP_WINDOW_MS
        private const val ROOM_SAVED_MAX = 5
        // 낱말 겹침 없이 "이어진 내 말풍선"이라서만 지운 할 일: 가장 최근 것에서 이 안에 말한 것만 닫음.
        // 카톡 말풍선엔 날짜가 없어 어제 한 말도 이어져 보임(11-19 리허설: 오늘 "샀으"가 전날 "사야 함"까지 닫음)
        const val RUN_GAP_MS = 3L * 60 * 60 * 1000

        // 토글이 꺼져 있으면 대화 화면 글자를 아예 읽지 않는다
        fun shouldReadChat(pkg: String, browser: Boolean, todoOn: Boolean): Boolean =
            todoOn && pkg == Apps.KAKAO && !browser

        // 카톡 아닌 앱 이벤트라도 앞 화면(루트)이 아직 카톡이면 방을 떠난 게 아님.
        // 뒤에서 오는 다른 앱 이벤트로 본 기록을 비우면 보낸 직후 첫 읽기가 기준선이 돼서 못 잡았음(11-18 S25)
        fun leftChat(evPkg: String, fgPkg: String?): Boolean = evPkg != Apps.KAKAO && fgPkg != Apps.KAKAO
    }

    // 디버그 로그용 개수·위치(글자 없음)
    var lastFresh = 0; private set
    var lastHits = 0; private set
    var lastDebug = ""; private set

    /** 저장한 개수. 대화 화면이 아니면 0 (그리고 본 기록을 비움) */
    fun onChatScreen(nodes: List<Node>, screenW: Int, now: Long): Int {
        val bubbles = KakaoTodoRule.bubbles(nodes, screenW)
        if (bubbles == null) { onLeftChat(); return 0 }
        val fresh = seen.fresh(bubbles)
        // 앞 화면과 겹치는 말풍선이 하나도 없으면 다른 방으로 바로 넘어간 것일 수 있음 → 이 방 기억 비움
        if (seen.disjoint) roomSaved.clear()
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
        for (h in scan.hits) if (h.at in fresh) {
            if (sink.insert(h.phrase, now)) saved++
            remember(h.phrase)
        }

        // 완료: 새 완료 말이 지운 hit 문구만
        val done = LinkedHashSet<String>()
        val runOnly = LinkedHashSet<String>()
        scan.cleared.forEachIndexed { k, p ->
            if (scan.clearedAt[k] !in fresh) return@forEachIndexed
            if (scan.clearedByRun.getOrElse(k) { false }) runOnly += p else done += p
        }
        runOnly.removeAll(done)
        // 할 일이 화면 밖(스크롤)일 때: 이 방에서 저장한 문구 중 완료 말과 낱말이 겹치는 것, 맨 "샀어"면 가장 최근 1개
        val onScreen = scan.hits.map { it.phrase }.toSet() + scan.cleared + scan.taken
        done += runOnly // 아래 대체(fallback)가 같은 문구를 다시 고르지 않게 잠깐 넣었다가 뺌
        var fallback = 0
        for (d in scan.dones) {
            if (d.at !in fresh || d.at in scan.clearedAt) continue
            val cand = roomSaved.filter { it !in onScreen && it !in done }
            val pick = if (d.bare) listOfNotNull(cand.lastOrNull()) else cand.filter { d.mentions(it) }
            done += pick; fallback += pick.size
        }
        // 상대가 가져감: 새 상대 말이 가져간 문구만
        val taken = LinkedHashSet<String>()
        scan.taken.forEachIndexed { k, p -> if (scan.takenAt[k] in fresh) taken += p }

        done.removeAll(runOnly)
        val since = now - CLOSE_WINDOW_MS
        if (done.isNotEmpty()) { sink.closeByPhrases(done.toList(), "done", since); roomSaved.removeAll(done) }
        if (runOnly.isNotEmpty()) { sink.closeNear(runOnly.toList(), "done", since, RUN_GAP_MS); roomSaved.removeAll(runOnly) }
        if (taken.isNotEmpty()) { sink.closeByPhrases(taken.toList(), "dismissed", since); roomSaved.removeAll(taken) }
        lastDebug += " close=${done.size}+${runOnly.size}/${taken.size} fb=$fallback"
        return saved
    }

    private fun remember(phrase: String) {
        roomSaved.remove(phrase)
        roomSaved += phrase
        while (roomSaved.size > ROOM_SAVED_MAX) roomSaved.removeAt(0)
    }

    /** 대화 방 기준선을 잡아 둔 상태(비울 게 있음) */
    val inChat: Boolean get() = seen.active

    fun onLeftChat() {
        seen.reset()
        roomSaved.clear()
    }
}
