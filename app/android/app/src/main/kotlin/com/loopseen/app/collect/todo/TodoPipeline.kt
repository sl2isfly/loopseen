package com.loopseen.app.collect.todo

import com.loopseen.app.collect.Apps
import com.loopseen.app.collect.Node
import com.loopseen.app.collect.rules.KakaoTodoRule

interface TodoSink {
    fun insert(phrase: String, ts: Long): Boolean
    /** who: 누구와의 대화인지(방·상대 이름). 설정에서 켰을 때만 값이 옴. 로그·서버엔 안 감 */
    fun insertFrom(phrase: String, ts: Long, who: String?): Boolean = insert(phrase, ts)
    /** 그 문구들 중 since 이후 열린(new|seen) 행을 state(done|dismissed)로. 바꾼 행 수 */
    fun closeByPhrases(phrases: List<String>, state: String, since: Long): Int
    /** closeByPhrases와 같되, 그 중 가장 최근 열린 행에서 gapMs 안의 행만(전날 한 말은 남김). 바꾼 행 수 */
    fun closeNear(phrases: List<String>, state: String, since: Long, gapMs: Long): Int
}

// 카톡 대화 화면 → 말풍선 → 새 말풍선의 "해야 할 일"만 저장. 대화 글자는 저장·로그 안 함(phrase만 저장).
// parse: 화면 노드 → 말풍선(대화 화면 아니면 null). 카톡이 기본, 인스타 DM은 InstagramTodoRule
class TodoPipeline(
    private val sink: TodoSink,
    private val parse: (List<Node>, Int) -> List<Bubble>? = KakaoTodoRule::bubbles,
) {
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
        fun leftChat(evPkg: String, fgPkg: String?, chatPkg: String = Apps.KAKAO): Boolean =
            evPkg != chatPkg && fgPkg != chatPkg
    }

    /** 켜면 할 일 후보 말풍선을 중계 서버(Claude)에 한 번 더 물어봄. 실패하면 규칙 결과 그대로. 콜백은 메인 스레드에서 */
    var judge: TodoJudge? = null
    /** 방이 바뀔 때마다 올림 → 늦게 온 답은 저장만 하고 이 방 기억(roomSaved)엔 안 넣음 */
    private var gen = 0

    // 디버그 로그용 개수·위치(글자 없음)
    var lastLlm = ""; private set
    var lastFresh = 0; private set
    var lastHits = 0; private set
    var lastDebug = ""; private set

    /** 저장한 개수. 대화 화면이 아니면 0 (그리고 본 기록을 비움) */
    fun onChatScreen(nodes: List<Node>, screenW: Int, now: Long, who: String? = null): Int {
        val bubbles = parse(nodes, screenW)
        if (bubbles == null) { onLeftChat(); return 0 }
        val fresh = seen.fresh(bubbles)
        // 앞 화면과 겹치는 말풍선이 하나도 없으면 다른 방으로 바로 넘어간 것일 수 있음 → 이 방 기억 비움
        if (seen.disjoint) { roomSaved.clear(); gen++ }
        lastFresh = fresh.size; lastHits = 0
        val mine = bubbles.joinToString("") { if (it.mine) "M" else "o" }
        lastDebug = "mine=$mine fresh=${fresh.sorted()}"
        if (fresh.isEmpty()) return 0
        val scan = TodoExtractor.scan(bubbles)
        lastHits = scan.hits.size
        val lastMine = bubbles.lastOrNull { it.mine }?.text
        lastDebug += " at=${scan.hits.map { it.at }} done=${scan.doneAt} why=[${scan.why}]" +
            (lastMine?.let { " last{${TodoExtractor.shape(it)}}" } ?: "")
        val j = judge
        val req = if (j != null) TodoLlm.select(bubbles, scan.hits, fresh) else null
        var saved = 0
        val deferred = ArrayList<Hit>() // 서버 답을 기다리는 규칙 hit(실패하면 이걸 저장)
        // 상대가 부탁했을 때 이미 저장한 일에 내가 "네 제출할게요"라고 답한 자리: 다시 저장하지 않고, 서버가 뽑아도 안 받음
        val answered = HashSet<Int>()
        for (h in scan.hits) if (h.at in fresh) {
            if (h.asked && bubbles[h.at].mine && h.phrase in roomSaved) { answered += h.at; continue }
            if (req != null && h.at in req.cand) { deferred += h; continue }
            if (sink.insertFrom(h.phrase, now, who)) saved++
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

        if (j != null && req != null) {
            // 이 화면에서 이미 지워지거나 상대가 가져간 hit 자리, 완료 말 → 서버가 뽑아도 저장 안 함
            val gone = scan.cleared.toSet() + scan.taken
            val blocked = scan.hits.filter { it.phrase in gone }.map { it.at }.toSet() + answered
            val dones = scan.dones
            val myGen = gen
            lastDebug += " llm?${req.cand.size}"
            j.judge(TodoLlm.requestJson(req.lines)) { res -> onJudged(res, req, deferred, blocked, dones, now, myGen, who) }
        }
        return saved
    }

    private fun onJudged(
        res: List<Pair<Int, String>>?, req: TodoLlm.Req, deferred: List<Hit>,
        blocked: Set<Int>, dones: List<DoneSig>, now: Long, myGen: Int, who: String? = null,
    ) {
        var n = 0
        if (res == null) {
            for (h in deferred) { if (sink.insertFrom(h.phrase, now, who)) n++; if (gen == myGen) remember(h.phrase) }
            lastLlm = "fail rule=$n"
            return
        }
        val used = HashSet<Int>()
        for ((i, p0) in res) {
            if (i !in req.cand || i in blocked || !used.add(i)) continue
            val p = TodoLlm.unpseudo(p0, req.back)
            if (dones.any { it.at > i && (it.bare || it.mentions(p)) }) continue
            if (sink.insertFrom(p, now, who)) n++
            if (gen == myGen) remember(p)
        }
        lastLlm = "ok cand=${req.cand.size} rule=${deferred.size} llm=${res.size} saved=$n"
    }

    private fun remember(phrase: String) {
        roomSaved.remove(phrase)
        roomSaved += phrase
        while (roomSaved.size > ROOM_SAVED_MAX) roomSaved.removeAt(0)
    }

    /** 대화 방 기준선을 잡아 둔 상태(비울 게 있음) */
    val inChat: Boolean get() = seen.active

    fun onLeftChat() {
        gen++
        seen.reset()
        roomSaved.clear()
    }
}
