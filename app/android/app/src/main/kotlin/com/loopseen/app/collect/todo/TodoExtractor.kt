package com.loopseen.app.collect.todo

/** 화면에 보이는 말풍선 하나. mine = 내가 보낸 것(오른쪽). */
data class Bubble(val mine: Boolean, val text: String)

/** at = 신호가 든 내 말풍선 인덱스. common = 자/먹/씻 같은 흔한 말(빼지 않고 잡되 표시만). */
data class Hit(val phrase: String, val at: Int, val common: Boolean)

/** doneAt = 마지막 완료 신호가 든 내 말풍선 인덱스(그 뒤에 새 hit이 없을 때만, 아니면 null). */
data class Scan(val hits: List<Hit>, val doneAt: Int?)

// ---- 튜닝용 목록 (신호·빼기 단어) ----
private val REGRET = Regex("했어야|할\\s?걸|할\\s?껄")
private val CANCEL = Regex("안\\s?해도|안\\s?하셔도|취소")
private val QUESTION_TAIL = Regex("(하나|되지|하지|할까|할래|되나|인가|던가)$")
private val RESOLUTION = Regex("(살|다이어트|운동|공부).{0,6}(야지|시작)")
private val ORDER_TOKEN = Regex("^(너|네가|니가|너가|넌|너는|너도)$")
private val ORDER_TAIL = Regex("(줘|주라|줄래)$")
private val OTHER_TAKES = Regex("(내가|제가)[^?]*게")
private val NEG = Regex("(안|못)\\s?했|아직|까먹|깜빡|잊어")
private val NEG_TOKEN = Regex("^(아직|안|못|안했\\S*|못했\\S*|했(어|다|음|네)\\S*|까먹\\S*|깜빡\\S*|잊\\S*)$")
private val COMPLETE = Regex("했[다어음네]|보냄|올렸[다어]|냈[다어]|보냈[다어]|끝냈|끝났|없어!!|완료")
private val MUST_AHEAD = Regex("야(?=(하|되|돼|대|함|겠|한다))")
private val MUST_NEXT = Regex("^(하는\\S*|한다\\S*|하네\\S*|돼|됨|되는\\S*|된다\\S*|되지\\S*|대|함|겠\\S*)$")
private val POSTPONE_TOKEN = Regex("^(.*?)(사갈|보낼|올릴|챙길|놓을|넣을|할|낼|갈|볼|올|줄)(게요|게|거임|께)$")
private val POSTPONE_NOUN = Regex("^(.*?(제출|신청|확인|연락|정리|예약|결제|반납|작성|발송|등록))함$")
private val POSTPONE_STEM = mapOf(
    "사갈" to "사가", "보낼" to "보내", "올릴" to "올려", "챙길" to "챙겨", "놓을" to "놔", "넣을" to "넣어",
    "할" to "해", "낼" to "내", "갈" to "가", "볼" to "봐", "올" to "와", "줄" to "줘",
)
private val OTHER_VERB = Regex("^(.*?)(보냈|올렸|끝냈|받았|가능하|했|냈|샀|갔|봤|썼)(어요|나요|어|음|니|나|냐|대|지|는지|ㅁ)?$")
private val OTHER_STEM = mapOf(
    "보냈" to "보내", "올렸" to "올려", "끝냈" to "끝내", "받았" to "받아", "가능하" to "확인해",
    "했" to "해", "냈" to "내", "샀" to "사", "갔" to "가", "봤" to "봐", "썼" to "써",
)
private val FILLERS = setOf(
    "아", "맞다", "아맞다", "맞네", "나", "내가", "나는", "난", "나도", "이따", "이따가", "있다가", "낼", "내일", "오늘",
    "지금", "근데", "그리고", "어", "음", "헐", "아니", "일단", "좀", "그냥", "진짜", "완전", "이제", "먼저", "다시",
    "그거", "이거", "그건", "이건", "저거", "그것", "이것", "아직", "곧", "미리", "빨리", "얼른", "바로", "또", "나중에",
)
private val LIGHT = setOf("", "해", "하", "되", "돼")
private val COMMON_EXACT = setOf("자", "먹어", "씻어", "일어나")
private val COMMON_END = listOf("먹어", "씻어", "일어나")

private class Sig(val index: Int, val prefix: String, val stem: String)

private fun tokenize(s: String): List<String> =
    s.replace(Regex("(할|볼)\\s거(임|야)"), "$1거$2")
        .split(Regex("\\s+"))
        .map { it.trim { c -> c in ".!?~,…ㅋㅎㅠㅜ" } }
        .filter { it.isNotEmpty() }

private fun clean(tokens: List<String>): List<String> =
    tokens.filter { it !in FILLERS }
        .map { if (it.length >= 2 && it.last() in "은는을를") it.dropLast(1) else it }
        .filter { it.isNotEmpty() }

private fun findMust(tokens: List<String>): Sig? {
    for ((i, t) in tokens.withIndex()) {
        val m = MUST_AHEAD.find(t)
        if (m != null) return Sig(i, t.substring(0, m.range.first), "")
        if (t.endsWith("야") && i + 1 < tokens.size && MUST_NEXT.containsMatchIn(tokens[i + 1]))
            return Sig(i, t.dropLast(1), "")
    }
    return null
}

private fun findPostpone(tokens: List<String>): Sig? {
    for ((i, t) in tokens.withIndex()) {
        POSTPONE_TOKEN.find(t)?.let { return Sig(i, it.groupValues[1], POSTPONE_STEM.getValue(it.groupValues[2])) }
        POSTPONE_NOUN.find(t)?.let { return Sig(i, it.groupValues[1], "해") }
        if (t.endsWith("하면") && i + 1 < tokens.size && tokens[i + 1].startsWith("되겠"))
            return Sig(i, t.dropLast(2), "해")
    }
    return null
}

private fun build(prev: List<String>, prefix: String, stem: String): Pair<String, Boolean> {
    var words = prev + listOf(prefix + stem).filter { it.isNotEmpty() }
    var s = words.joinToString(" ") + "야 함"
    while (s.length > TodoExtractor.PHRASE_MAX && words.size > 1) {
        words = words.drop(1)
        s = words.joinToString(" ") + "야 함"
    }
    if (s.length > TodoExtractor.PHRASE_MAX) {
        var start = s.length - TodoExtractor.PHRASE_MAX
        if (s[start].isLowSurrogate()) start++
        s = s.substring(start)
    }
    val verb = words.lastOrNull() ?: ""
    val common = verb in COMMON_EXACT || COMMON_END.any { verb.endsWith(it) } || words.any { it.contains("밤새") }
    return s to common
}

/** 바로 앞 상대 말에서 대상+동사를 뗀다. 없으면 null. */
private fun fromOther(bubbles: List<Bubble>, i: Int): Pair<String, Boolean>? {
    var j = i - 1
    var steps = 0
    while (j >= 0 && bubbles[j].mine && steps < 6) { j--; steps++ }
    if (j < 0 || bubbles[j].mine) return null
    val raw = bubbles[j].text.trim().trim { it in "?？!.~ㅋㅎ " }
    if (raw.isEmpty()) return null
    val m = OTHER_VERB.find(raw)
    if (m == null) {
        val prev = clean(tokenize(raw))
        return if (prev.isEmpty()) null else build(prev, "", "해")
    }
    val head = m.groupValues[1]
    val glued = head.isNotEmpty() && !head.last().isWhitespace()
    val toks = head.trim().split(Regex("\\s+")).filter { it.isNotEmpty() }
    val prev = clean(if (glued && toks.isNotEmpty()) toks.dropLast(1) else toks)
    val prefix = if (glued && toks.isNotEmpty()) toks.last() else ""
    if (prev.isEmpty() && prefix.isEmpty()) return null
    return build(prev, prefix, OTHER_STEM.getValue(m.groupValues[2]))
}

object TodoExtractor {
    const val PHRASE_MAX = 20

    fun scan(bubbles: List<Bubble>): Scan {
        val hits = ArrayList<Hit>()
        var doneAt: Int? = null
        for ((i, b) in bubbles.withIndex()) {
            if (!b.mine) continue
            val t = b.text.trim()
            if (t.isEmpty()) continue
            if (REGRET.containsMatchIn(t) || CANCEL.containsMatchIn(t)) continue
            val body = t.trimEnd { it in ".~…!ㅋㅎㅠㅜ " || it.isSurrogate() || Character.getType(it) == Character.OTHER_SYMBOL.toInt() }
            val tail = body.trimEnd('?', '？').trimEnd { it in ".~…!ㅋㅎㅠㅜ " }
            if (body.endsWith("?") || body.endsWith("？") || QUESTION_TAIL.containsMatchIn(tail)) continue
            val tokens = tokenize(t)
            if (tokens.any { ORDER_TOKEN.matches(it) } || ORDER_TAIL.containsMatchIn(tail)) continue
            if (RESOLUTION.containsMatchIn(t)) continue

            val prev: List<String>
            var sig: Sig? = findMust(tokens) ?: findPostpone(tokens)
            if (sig != null) {
                prev = clean(tokens.subList(0, sig.index))
            } else if (NEG.containsMatchIn(t)) {
                sig = Sig(tokens.size, "", "해")
                prev = clean(tokens.filter { !NEG_TOKEN.matches(it) })
            } else {
                if (COMPLETE.containsMatchIn(t)) {
                    hits.clear()
                    doneAt = i
                }
                continue
            }

            val built = (if (prev.isEmpty() && (sig.prefix + sig.stem) in LIGHT) {
                fromOther(bubbles, i)
            } else {
                build(prev, sig.prefix, sig.stem)
            }) ?: continue

            val next = bubbles.getOrNull(i + 1)
            if (next != null && !next.mine && OTHER_TAKES.containsMatchIn(next.text)) continue
            hits.add(Hit(built.first, i, built.second))
        }
        val d = doneAt
        return Scan(hits, if (d != null && hits.none { it.at > d }) d else null)
    }
}
