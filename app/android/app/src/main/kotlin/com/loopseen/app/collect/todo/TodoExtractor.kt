package com.loopseen.app.collect.todo

import java.text.Normalizer

interface TodoModel { fun classify(text: String): FloatArray }

/** 화면에 보이는 말풍선 하나. mine = 내가 보낸 것(오른쪽). */
data class Bubble(val mine: Boolean, val text: String)

/**
 * at = 신호가 든 말풍선 인덱스(보통 내 말풍선). common = 자/먹/씻 같은 흔한 말(빼지 않고 잡되 표시만).
 * asked = 상대가 "~ 제출 부탁드립니다"처럼 부탁한 일(at이 상대 말풍선). 문구만 남기고 상대 말 원문은 안 남김.
 */
data class Hit(val phrase: String, val at: Int, val common: Boolean, val asked: Boolean = false)

/**
 * 완료 신호 하나(at = 내 말풍선 인덱스). 낱말은 메모리에서만 쓰고 저장·로그 안 함(toString에도 안 나옴).
 * bare = 완료 말에 제 낱말이 없음("샀어"·"다 했으").
 */
class DoneSig internal constructor(val at: Int, private val ctx: List<String>, private val own: List<String>) {
    val bare: Boolean get() = own.isEmpty()
    /** 완료 말·바로 앞 상대 말과 낱말이 겹치나(clearDone과 같은 판정, 한 글자 낱말은 문구의 낱말과 통째로 같을 때만). */
    fun mentions(phrase: String): Boolean = mentionsIn(phrase, ctx) || own.any { it.length == 1 && it in phrase.split(" ") }
    /** 화면 밖으로 넘어간 저장 문구를 닫아도 되나: 낱말이 겹치거나 맨 "샀어"류. */
    fun closes(phrase: String): Boolean = bare || mentions(phrase)
    override fun toString() = "DoneSig(at=$at, bare=$bare)"
}

/**
 * doneAt = 마지막 완료 신호가 든 내 말풍선 인덱스(그 뒤에 새 hit이 없을 때만, 아니면 null).
 * cleared/clearedAt = 완료 말이 지운 hit 문구와 그 완료 말 인덱스(hits와 같은 문구 → 저장된 todos.phrase와 같음).
 * clearedByRun = 낱말 겹침 없이 "이어진 내 말풍선"이라서만 지운 것(true). 날짜가 다른 말풍선이 이어져 보일 수 있어 닫을 때 더 좁게 봄.
 * taken/takenAt = 상대가 가져가서 빠진 내 할 일 문구와 그 상대 말 인덱스. dones = 완료 신호 전부.
 */
data class Scan(
    val hits: List<Hit>, val doneAt: Int?, val why: String = "",
    val cleared: List<String> = emptyList(), val clearedAt: List<Int> = emptyList(),
    val clearedByRun: List<Boolean> = emptyList(),
    val taken: List<String> = emptyList(), val takenAt: List<Int> = emptyList(),
    val dones: List<DoneSig> = emptyList(),
)

// ---- 튜닝용 목록 (신호·빼기 단어) ----
private val REGRET = Regex("했어야|할\\s?걸|할\\s?껄")
private val CANCEL = Regex("안\\s?해도|안\\s?하셔도|취소")
private val QUESTION_TAIL = Regex("(하나|되지|하지|할까|할래|되나|인가|던가)$")
private val RESOLUTION = Regex("(살|다이어트|운동|공부).{0,6}(야지|시작)")
private val ORDER_TOKEN = Regex("^(너|네가|니가|너가|넌|너는|너도)$")
private val ORDER_TAIL = Regex("(줘|주라|줄래)$")
private val OTHER_TAKES = Regex("(내가|제가)[^?]*게")
private val NEG = Regex("(안|못)\\s?했|(안|못)\\s?[가-힣]{0,2}(췄|갔|봤|샀|썼|냈|왔)|아직|까먹|깜빡|잊었|잊어버렸")
private val NEG_TOKEN = Regex("^(아직|안\\S*|못했\\S*|했(어|다|음|네)\\S*|까먹\\S*|깜빡\\S*|잊\\S*)$")
private val NOT_TODO = Regex("(?<![가-힣])아님(?![가-힣])|힘낼|까먹을\\s?뻔|뻔했|(나|들어)(갈|올)게")
/** 상대 "내가 ~게"가 내 일을 가져가는 게 아니라 도와주기·알려주기일 때. */
private val NOT_TAKE = Regex("알려|도와|못하면|안하면")
/** "사와야 돼"·"가져와야 함": 보통 상대한테 시키는 말. 상대가 바로 "알았어"면 상대 일(11-23 사용자 결정) */
private val BRING_MUST = Regex("와\\s?야\\s?(하|해|되|돼|대|됨|댐|댬|됌|함)")
private val SELF_SUBJECT = Regex("^(나|난|내가|제가|저)\\s")
private val ACK = Regex("^(알았|알겠|ㅇㅋ|ㅇㅇ|오키|오케|ok|웅|응|넹|넵|네|그래|그럴게|콜)", RegexOption.IGNORE_CASE)

/** 다음 말풍선이 상대 말이고 내 일을 가져갔는지 */
private fun takenBy(t: String, next: Bubble?): Boolean {
    if (next == null || next.mine) return false
    if (OTHER_TAKES.containsMatchIn(next.text) && !NOT_TAKE.containsMatchIn(next.text)) return true
    return BRING_MUST.containsMatchIn(t) && !SELF_SUBJECT.containsMatchIn(t) && ACK.containsMatchIn(next.text.trim())
}
// 완료: 끝난 말의 줄기 + 짧은 끝말(표준어 아니어도: 샀슨·했당·샀어용·샀으). 이어지는 말(했는데·했으면·했대·했던)은 아님
private val DONE_STEM = Regex("(했|냈|올렸|샀|사왔|다녀왔|갔다왔|받았|먹었|끝났|끝냈)(.*)$")
private val DONE_BAD_END = Regex("^(는|으(?=.)|던|을|지|고|더|니|냐|나|기|거|대|데|다는|다고|다며|다면|다가|어서|어도|어야)")
private val DONE_WORD = Regex("보냄|완료|없어!!")
private val MUST_AHEAD = Regex("야(?=(하|해|되|돼|대|됨|댐|댬|됌|함|겠|겟|한[다대]))")
private val MUST_NEXT = Regex("^(하는\\S*|한다\\S*|하네\\S*|하니까\\S*|해|해요|해서\\S*|돼|돼요|돼서\\S*|됨|되는\\S*|된다\\S*|되지\\S*|되니까\\S*|대|함|겠\\S*|댐|댬|됌|겟\\S*|돼(여|용|염|욤)|해(여|용|염|욤))$")
private val POSTPONE_TOKEN = Regex("^(.*?)(사갈|보낼|올릴|챙길|놓을|넣을|만들|찾을|받을|할|낼|갈|볼|올|쓸|살)(게요|게|거임|께)$")
private val POSTPONE_NOUN = Regex("^(.*?(제출|신청|확인|연락|정리|예약|결제|반납|작성|발송|등록))함$")
private val POSTPONE_STEM = mapOf(
    "사갈" to "사가", "보낼" to "보내", "올릴" to "올려", "챙길" to "챙겨", "놓을" to "놔", "넣을" to "넣어",
    "할" to "해", "낼" to "내", "갈" to "가", "볼" to "봐", "올" to "와",
    "만들" to "만들어", "찾을" to "찾아", "받을" to "받아", "쓸" to "써", "살" to "사",
)
/** "신분증 챙기기"처럼 동사 이름꼴로 끝내는 다짐. */
private val POSTPONE_GI = mapOf(
    "챙기기" to "챙겨", "가져가기" to "가져가", "보내기" to "보내", "사오기" to "사와", "제출하기" to "제출해", "확인하기" to "확인해",
)
private val OTHER_VERB = Regex("^(.*?)(보냈|올렸|끝냈|받았|가능하|했|냈|샀|갔|봤|썼)(어요|나요|어|음|니|나|냐|대|지|는지|ㅁ)?$")
private val OTHER_STEM = mapOf(
    "보냈" to "보내", "올렸" to "올려", "끝냈" to "끝내", "받았" to "받아", "가능하" to "확인해",
    "했" to "해", "냈" to "내", "샀" to "사", "갔" to "가", "봤" to "봐", "썼" to "써",
)
// ---- 상대가 부탁한 일 (12-02): "금요일까지 과제 제출 부탁드립니다" → 내 할 일 "금요일까지 과제 제출해야 함" ----
// "제출"만으로 잡으면 "제출했어"·"제출 언제야"까지 걸려서, 할 일 이름 + 부탁하는 꼴이 같이 있을 때만.
// "잘 부탁드립니다"(인사)·"양해/참고/이해 부탁드립니다"는 할 일 이름이 아니라 안 걸림.
private const val ASK_NOUNS =
    "제출|회신|답장|답변|참석|참여|작성|입금|송금|납부|신청|등록|투표|검토|수정|준비|예약|결제|반납|업로드|첨부|공유|전달|발송|연락|서명|취합|정리|보고|확인"
private const val ASK_ADV = "(?:(?:꼭|좀|다시|한\\s?번|빠르게|미리)\\s*)*"
/** 할 일 이름과 부탁 사이에 끼는 마감 말: "신청 이번 주 금요일까지 부탁드려요" */
private const val ASK_WHEN = "(?:(?:이번|다음|오늘|내일|모레|주|달|\\S+요일|\\S+까지|\\S+안에|\\S+내로|\\S+중으로)\\s*)*"
/** 부탁하는 말만: "부탁했어"·"부탁받았어"처럼 남 얘기를 전하는 꼴은 아님 */
private const val ASK_BUTAK =
    "부탁(?:드립니다|드립니당|드려요|드려용|드릴게요|드리겠습니다|드려도|드림|합니다|합니당|해요|해용|해|함)?(?![가-힣])"
private const val ASK_TAIL = "(?:$ASK_BUTAK|(?:바랍니다|바라요|바랍니당|바래요)(?![가-힣]))" // "바랍니다라고 써 있더라"(전하는 말)는 아님
/** 할 일 이름 + 동사 꼴: "제출해 주시기 바랍니다"·"납부하길 바라요"·"신청을 완료하시기 바랍니다" */
private const val ASK_LINK = "(?:(?:을|를)?\\s?완료)?(?:해\\s?주시[기길]|해\\s?주[기길]|하시[기길]|하[기길])"
// "투표해 주세요"·"입금하셔야 합니다"·"확인하세요"처럼 부탁·바랍니다 없이 시키는 꼴은 뺌 (12-02 보류 평가: 이 꼴에서 할 일 15개 중 3개를 잡고
// 오탐 9개 중 7개가 나옴 — "제출하셔야 하는 건 아니에요", "이 영상 확인하세요 진짜 웃겨요", 이름 부른 "도윤이는 … 입금하세요").
private val ASK = Regex(
    "($ASK_NOUNS)(?:(?:을|를|도|은|는)?\\s*$ASK_WHEN$ASK_ADV$ASK_TAIL|\\s?$ASK_LINK\\s*$ASK_ADV$ASK_TAIL)",
)
private val ASK_BUTAK_TOKEN = Regex("^$ASK_BUTAK")
/** 대상이 있어야만 할 일로 보는 약한 이름: "확인 부탁드립니다"만으론 뭘 하라는지 모름("일정 확인 부탁드립니다"는 잡음). */
private val ASK_WEAK = setOf("확인", "공유", "전달", "정리", "준비", "수정", "검토", "보고", "연락", "참여")
/** 여럿에게 뿌리는 홍보 말("많은 참석 부탁드립니다"·"지금 바로 신청하세요")은 내 할 일이 아님. */
private val ASK_PROMO = Regex("많은|널리|주변에|지인|지금\\s?바로|선착순|이벤트|할인|무료")
/** 특정 사람을 불러서 하는 부탁("민수님 제출 부탁드립니다"·"@민수 …")은 누구 일인지 몰라서 뺌. "교수님께 제출"은 받는 사람이라 안 뺌. */
private val ASK_NAMED = Regex("^.+(님|씨)(이|은|는|도)?$")
private val ASK_NOT_NAME = setOf("날씨", "글씨", "솜씨", "말씨", "마음씨", "손님")
private fun isCall(tk: String): Boolean =
    tk.startsWith("@") || tk == "님" || tk == "씨" || (ASK_NAMED.matches(tk) && tk !in ASK_NOT_NAME) // "지훈 님"처럼 띄어 쓴 것도
private val ASK_DROP = setOf("안녕하세요", "혹시", "꼭", "반드시", "모두", "다들", "각자", "여러분", "이번", "다음", "주", "달", "번", "그럼", "그리고", "또한", "아울러")
/** 한 말풍선에 마침표 없이 이어 쓴 앞 문장의 끝: "자료 보내드렸습니다 확인 부탁드립니다"에서 대상은 그 뒤부터만 봄. */
private val ASK_CLAUSE_END = Regex("(니다|어요|아요|해요|세요|네요|군요|예요|에요|했어|했음|됐어|됐음|지만|는데|니까|므로|라서)$")
/** 전화·계좌·메일·주소 같은 값은 문구에 옮기지 않음(상대 말에서 온 낱말이라 더 조심). */
private val ASK_SECRET = Regex("\\d{4,}|\\d+-\\d+|@|https?:|www\\.|\\.(com|net|kr|co)")
/** "보내주시길 부탁드립니다"·"읽어오기 부탁해요": 부탁 바로 앞의 동사 이름꼴 */
private val ASK_GIVE = Regex("^(.+)주(시길|시기|길|기)$")
private val ASK_GIVE_ALONE = setOf("주시길", "주시기", "주길", "주기")
private val ASK_GI = Regex("^.*(오|가|하|내|쓰|읽|적|올리|보내|챙기|찍)기$")
private val ASK_ADV_TOKENS = setOf("꼭", "좀", "다시", "한번", "미리", "빠르게")

/** 부탁 앞의 대상·마감 낱말: 앞 문장은 떼고, 가까운 셋까지만("이번 주 금요일까지 과제" → "금요일까지 과제"). 누굴 부른 말이면 null. */
private fun askedObject(tokens: List<String>): List<String>? {
    val cut = tokens.indexOfLast { ASK_CLAUSE_END.containsMatchIn(it) }
    val toks = tokens.drop(cut + 1)
    if (toks.any { isCall(it) }) return null
    return clean(toks).takeLast(3).filter { it !in ASK_DROP && it.length > 1 && !ASK_SECRET.containsMatchIn(it) }
}

/** 상대 말풍선에서 부탁한 일의 문구. 없으면 null. */
private fun askedPhrase(text: String): Pair<String, Boolean>? {
    // 마침표·느낌표 뒤에 빈칸이 있을 때만 문장을 나눔("12.5까지"는 안 나눔)
    val sents = text.split(Regex("(?<=[.!?？])\\s+|\\n+")).filter { it.isNotBlank() }
    for ((n, sent) in sents.withIndex()) {
        if (CANCEL.containsMatchIn(sent) || ASK_PROMO.containsMatchIn(sent)) continue
        // "민수님! 보고서 제출 부탁드립니다": 앞 문장이 이름만 부른 것이면 그 사람한테 한 말
        if (sents.take(n).any { s -> tokenize(s).let { it.size == 1 && isCall(it[0]) } }) continue
        val m = ASK.find(sent)
        if (m != null) {
            val noun = m.groupValues[1]
            val head = sent.substring(0, m.range.first)
            val glued = head.isNotEmpty() && !head.last().isWhitespace()
            val toks = tokenize(head)
            val prefix = if (glued && toks.isNotEmpty()) toks.last() else ""
            if (ASK_SECRET.containsMatchIn(prefix)) continue
            val prev = askedObject(if (glued && toks.isNotEmpty()) toks.dropLast(1) else toks) ?: continue
            if (noun in ASK_WEAK && prev.isEmpty() && prefix.isEmpty()) continue
            return build(prev, prefix + noun, "해")
        }
        // 할 일 이름 없이 동사로 부탁한 것: "스캔본 보내주시길 부탁드립니다" → "스캔본 보내주기"
        val toks = tokenize(sent)
        val k = toks.indexOfFirst { ASK_BUTAK_TOKEN.containsMatchIn(it) }
        if (k < 1) continue
        var j = k - 1
        while (j > 0 && toks[j] in ASK_ADV_TOKENS) j--
        val v = toks[j]
        val g = ASK_GIVE.find(v)
        val verb = when {
            g != null -> g.groupValues[1] + "주기"
            v in ASK_GIVE_ALONE && j > 0 -> { j--; toks[j] + " 주기" }
            ASK_GI.matches(v) -> v
            else -> null
        } ?: continue
        val prev = askedObject(toks.subList(0, j)) ?: continue
        if (prev.isEmpty()) continue // "알려주기 부탁"만으론 뭘 하라는지 모름
        return fit(prev + verb) to false
    }
    return null
}

/** 할 일 문구의 동사 낱말: "과제 제출해야 함" → "제출해야". 내 대답이 부탁받은 일과 같은 일인지 볼 때. */
private fun taskWord(phrase: String): String = phrase.removeSuffix(" 함").substringAfterLast(' ')

/** 내 완료 말에서 무슨 일인지 말하는 낱말: "방금 제출했습니다" → [제출], "네 확인했습니다" → [확인], "넵 했습니다" → []. */
private fun doneWords(text: String): List<String> {
    val out = ArrayList<String>()
    for (tk in clean(doneTokens(text))) {
        val at = DONE_STEM.find(tk)?.range?.first ?: DONE_WORD.find(tk)?.range?.first
        if (at != null && isDoneToken(tk)) { if (at >= 2) out += tk.substring(0, at) }
        else if (tk !in DONE_ADVERB) out += tk // 한 글자 낱말("빵")도 넣음: 빼면 "빵 먹었어"가 낱말 없는 완료 말이 됨
    }
    return out
}

private val FILLERS = setOf(
    "아", "맞다", "아맞다", "맞네", "나", "내가", "나는", "난", "나도", "이따", "이따가", "있다가", "낼", "내일", "오늘",
    "지금", "근데", "그리고", "어", "음", "헐", "아니", "일단", "좀", "그냥", "진짜", "완전", "이제", "먼저", "다시",
    "그거", "이거", "그건", "이건", "저거", "그것", "이것", "아직", "곧", "미리", "빨리", "얼른", "바로", "또", "나중에",
    "헉", "와", "오", "웅", "응", "넹", "네", "넵", "넴", "옙", "예", "네네", "ㅇㅇ", "ㅇㅋ", "ㅇ", "말고", "몰라", "오케이", "알겠쪄", "알겠어", "알았어", "그럼", "대박", "맞아", "안에", "아니야",
)
/** 때를 가리키는 말. 이게 있어야 "~해야지"·"~함"을 할 일로 본다(없으면 그냥 다짐·사실 말). */
private val TIME_WORDS = setOf(
    "이따", "이따가", "있다가", "낼", "내일", "오늘", "모레", "나중에", "저녁에", "밤에", "아침에", "점심에", "주말에", "이번주에",
)
private val LIGHT = setOf("", "해", "하", "되", "돼")
private val COMMON_EXACT = setOf("자", "먹어", "씻어", "일어나")
private val COMMON_END = listOf("먹어", "씻어", "일어나")

private class Sig(val index: Int, val prefix: String, val stem: String, val ji: Boolean = false)

// ── 자모 근사: 오타마다 규칙을 넣는 대신 "야 + 끝말"을 자모 단위로 느슨하게 봄 ──
// 한글 음절 → [초성, 중성, 종성]
private fun syl(c: Char): IntArray? {
    val x = c.code - 0xAC00
    if (x !in 0 until 11172) return null
    return intArrayOf(x / 588, x % 588 / 28, x % 28)
}
private const val CHO_O = 11
private const val JUNG_YA = 2
private val JUNG_TYPO = setOf(0, 6, 12)                    // ㅏ ㅕ ㅛ: 자판에서 ㅑ 옆
// 야 앞 음절 = 동사 아/어 꼴의 끝(ㅏ ㅐ ㅓ ㅔ ㅕ ㅘ ㅙ ㅝ, 받침 없음). "기여해"·"주요하다"·"좋아해"·"참여해"는 여기서 걸러짐
private val JUNG_STEM = setOf(0, 1, 4, 5, 6, 9, 10, 14)
private val ENDS = "하해되돼대됨댐함겠".map { syl(it)!! }
private val TYPO_ENDS = setOf('하', '해', '되', '돼', '됨', '댐', '댬', '함')
private val END_JONG = setOf(0, 16, 20)                    // 받침 없음·ㅁ·ㅆ만 (행·단 같은 낱말 막음)

/** t[k]가 야 자리인지: 0 = 야, 1 = 아·여·요 오타, null = 아님 */
private fun yaKind(t: String, k: Int): Int? {
    if (k < 1) return null
    val s = syl(t[k]) ?: return null
    if (s[0] != CHO_O || s[2] != 0) return null
    if (s[1] == JUNG_YA) return 0
    if (s[1] !in JUNG_TYPO) return null
    val p = syl(t[k - 1]) ?: return null
    return if (p[2] == 0 && p[1] in JUNG_STEM) 1 else null
}

/** 야 뒤 끝말. 야 오타면 끝말은 정확히, 진짜 야면 하·해·됨·댐… 에서 자모 하나 차이(뎀·됌)까지 */
private fun endOk(c: Char, kind: Int, loose: Boolean): Boolean {
    if (kind == 1) return c in TYPO_ENDS
    val s = syl(c) ?: return false
    if (ENDS.any { it.contentEquals(s) }) return true
    if (!loose || s[2] !in END_JONG) return false
    return ENDS.any { it[0] == s[0] && (if (it[1] != s[1]) 1 else 0) + (if (it[2] != s[2]) 1 else 0) == 1 }
}

private fun findFuzzy(tokens: List<String>): Sig? {
    for ((i, t) in tokens.withIndex()) for (k in 1 until t.length) {
        val kind = yaKind(t, k) ?: continue
        val hit = if (k + 1 < t.length) {
            t.length - (k + 2) <= 2 && endOk(t[k + 1], kind, loose = true)
        } else {
            val n = tokens.getOrNull(i + 1) ?: ""
            (n.length == 1 || (n.length == 2 && n[1] in "요여용염욤")) &&
                endOk(n[0], kind, loose = syl(n[0])?.get(2) != 0)
        }
        if (hit) return Sig(i, t.substring(0, k), "")
    }
    return null
}

private fun tokenize(s: String): List<String> =
    s.replace(Regex("(할|볼)\\s거(임|야)"), "$1거$2")
        .split(Regex("\\s+"))
        .map { it.trim { c -> c in ".!?~,…ㅋㅎㅠㅜ" } }
        .filter { it.isNotEmpty() }

private fun doneTokens(t: String): List<String> = tokenize(t.replace(Regex("(사|갔다)\\s+왔"), "$1왔"))

private fun isDoneToken(tk: String): Boolean {
    if (DONE_WORD.containsMatchIn(tk)) return true
    val m = DONE_STEM.find(tk) ?: return false
    val end = m.groupValues[2].takeWhile { it in '가'..'힣' }
    return end.length <= 4 && !DONE_BAD_END.containsMatchIn(end)
}

private fun isDone(t: String): Boolean = DONE_WORD.containsMatchIn(t) || doneTokens(t).any { isDoneToken(it) }

/** 완료 말에 붙어도 "무슨 일"을 말하지 않는 낱말("다 했어"·"방금 샀어"). */
private val DONE_ADVERB = setOf("다", "방금", "벌써", "드디어", "겨우", "결국", "아까", "무사히", "잘", "이미")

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
    findFuzzy(tokens)?.let { return it }
    if (tokens.any { it in TIME_WORDS }) {
        for ((i, t) in tokens.withIndex()) {
            if (t.length >= 3 && (t.endsWith("야지") || t.endsWith("야징"))) return Sig(i, t.dropLast(2), "", ji = true)
        }
    }
    return null
}

private fun findPostpone(tokens: List<String>): Sig? {
    for ((i, t) in tokens.withIndex()) {
        POSTPONE_TOKEN.find(t)?.let { return Sig(i, it.groupValues[1], POSTPONE_STEM.getValue(it.groupValues[2])) }
        POSTPONE_NOUN.find(t)?.let { return Sig(i, it.groupValues[1], "해") }
        val nextOk = i + 1 < tokens.size && tokens[i + 1].startsWith("되겠")
        if (t.endsWith("하면") && nextOk && !t.startsWith("그렇게") && !t.startsWith("이렇게"))
            return Sig(i, t.dropLast(2), "해")
        if (t == "가면" && nextOk) return Sig(i, "가", "")
        if (i == tokens.lastIndex && i > 0) {
            if (t == "맞춤") return Sig(i, "맞춰", "")
            POSTPONE_GI[t]?.let { return Sig(i, it, "") }
            if (t == "함" && (tokens[i - 1].endsWith("부터") || tokens.subList(0, i).any { it in TIME_WORDS }))
                return Sig(i, "", "해")
        }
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

/**
 * "우유" / "사여댐"처럼 대상만 따로 보낸 경우: 바로 앞 말풍선이 내 것이고 짧은 명사(1~2낱말, 8글자 이하,
 * 채움말·문장 끝 아님)면 그 낱말들. 아니면 null.
 */
private fun nounBefore(bubbles: List<Bubble>, i: Int): List<String>? {
    val p = bubbles.getOrNull(i - 1)?.takeIf { it.mine } ?: return null
    val toks = tokenize(p.text)
    if (toks.isEmpty() || toks.size > 2 || clean(toks).size != toks.size) return null
    if (toks.joinToString("").length > 8) return null
    if (toks.any { tk -> tk.any { !(it in '가'..'힣' || it.isLetterOrDigit()) } }) return null
    if (toks.last().last() in "다요어아지네음함됨임야게까데죠자니냐래") return null
    return toks
}

/** 바로 앞 상대 말이 "~했어?" 꼴 물음인가(그래서 내 "ㄴㄴ"가 '아직 안 함'이라는 뜻). */
private fun askedDone(bubbles: List<Bubble>, i: Int): Boolean {
    val o = bubbles.getOrNull(i - 1)?.takeIf { !it.mine }?.text?.trim() ?: return false
    return (o.endsWith("?") || o.endsWith("？")) && OTHER_VERB.containsMatchIn(o.trimEnd('?', '？', ' '))
}

/** 바로 앞 상대 말에서 대상+동사를 뗀다. 없으면 null. */
private fun fromOther(bubbles: List<Bubble>, i: Int): Pair<String, Boolean>? {
    var j = i - 1
    var steps = 0
    while (j >= 0 && bubbles[j].mine && steps < 6) { j--; steps++ }
    if (j < 0 || bubbles[j].mine) return null
    val whole = bubbles[j].text.trim()
    // 상대 말이 여러 문장이면 마지막 물음 문장(없으면 첫 문장)에서 대상을 뗀다.
    val sentences = whole.split(Regex("(?<=[?？!])\\s+")).filter { it.isNotBlank() }
    val pick = sentences.lastOrNull { it.trimEnd().let { s -> s.endsWith("?") || s.endsWith("？") } } ?: sentences.firstOrNull() ?: whole
    // "5분이면 됨" 같은 의견·"밥은" 같은 토막 조사는 맡을 일의 대상이 아님.
    val pt = pick.trim().trimEnd { it in ".~ㅋㅎㅠㅜ?？! " }
    if (pt.isEmpty() || pt.endsWith("됨") || pt.last() in "은는") return null
    val raw = pick.trim().trim { it in "?？!.~ㅋㅎ " }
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

/**
 * 완료 신호(i번째 말풍선)가 지우는 hit: 그 사이에 상대 말이 없이 이어진 내 말풍선들의 hit, 또는 완료 말·바로 앞 상대 말과 낱말이 겹치는 hit.
 * (다른 일 얘기인 "그건 다 했음"이 앞의 할 일을 전부 지우지 않게.)
 */
private fun clearDone(hits: MutableList<Hit>, bubbles: List<Bubble>, i: Int): List<Pair<String, Boolean>> {
    val (runStart, ctx) = doneContext(bubbles, i)
    val mine = doneWords(bubbles[i].text)
    val gone = hits.filter { h ->
        if (h.asked && !bubbles[h.at].mine) {
            // 부탁받은 일(아직 내가 답하지 않은 것): 바로 앞 상대 말의 낱말은 늘 문구와 겹치므로 안 봄.
            // "네 확인했습니다"가 일을 끝낸 게 되지 않게, 내 완료 말에 그 일의 낱말이 있거나("제출했습니다")
            // 낱말 없는 완료 말("넵 했습니다")이 부탁 바로 뒤일 때만 지움
            mine.any { w -> if (w.length == 1) w in h.phrase.split(" ") else h.phrase.contains(w) } ||
                (mine.isEmpty() && h.at == runStart - 1)
        } else h.at >= runStart || mentionsIn(h.phrase, ctx)
    }
    hits.removeAll(gone)
    return gone.map { it.phrase to !mentionsIn(it.phrase, ctx) }
}

/** 완료 말(i)이 이어진 내 말풍선들의 시작과, 완료 말·그 앞 상대 말의 낱말(두 글자 이상). */
private fun doneContext(bubbles: List<Bubble>, i: Int): Pair<Int, List<String>> {
    var runStart = i
    while (runStart > 0 && bubbles[runStart - 1].mine) runStart--
    val before = bubbles.getOrNull(runStart - 1)?.takeIf { !it.mine }?.text ?: ""
    return runStart to clean(tokenize(bubbles[i].text + " " + before)).filter { it.length >= 2 }
}

private fun mentionsIn(phrase: String, ctx: List<String>): Boolean = ctx.any { w -> w != "해야" && phrase.contains(w) }

private fun doneSig(bubbles: List<Bubble>, i: Int): DoneSig {
    // 완료 동사에 붙은 일 이름도 제 낱말로("제출했습니다" → 제출, "확인했습니다" → 확인):
    // 없으면 "네 확인했습니다"가 맨 완료 말로 쳐져 화면 밖의 다른 할 일을 닫았음 (12-02)
    val own = doneWords(bubbles[i].text)
    return DoneSig(i, doneContext(bubbles, i).second + own.filter { it.length >= 2 }, own)
}

/** 모델이 본 말로 만드는 할 일 문구: 낱말을 앞에서부터 덜어 PHRASE_MAX 안으로(build와 같은 방식). */
private fun fit(words: List<String>): String {
    var w = words
    var s = w.joinToString(" ")
    while (s.length > TodoExtractor.PHRASE_MAX && w.size > 1) {
        w = w.drop(1)
        s = w.joinToString(" ")
    }
    if (s.length > TodoExtractor.PHRASE_MAX) {
        var start = s.length - TodoExtractor.PHRASE_MAX
        if (s[start].isLowSurrogate()) start++
        s = s.substring(start)
    }
    return s
}

/** 모델이 다 했다고 본 말의 완료 신호: 마지막 낱말을 완료 낱말로 보고 나머지에서 제 낱말을 뗀다. */
private fun modelDoneSig(bubbles: List<Bubble>, i: Int): DoneSig {
    val own = clean(doneTokens(bubbles[i].text)).dropLast(1).filter { it !in DONE_ADVERB }
    return DoneSig(i, doneContext(bubbles, i).second, own)
}

private fun hangulCount(s: String) = s.count { it in '가'..'힣' }

object TodoExtractor {
    const val PHRASE_MAX = 20

    /** null이면 규칙만. 한 번에 한 말풍선씩만 부름. */
    @Volatile var classifier: TodoModel? = null
    const val ADD_ON = true
    /** 어려운 "아님" 문장을 넣어 다시 학습한 뒤(11-16) 취소는 0.50~0.99 어디서나 페르소나 잡은 수를 깎아서 끔. */
    const val CANCEL_ON = false
    const val ADD_TODO: Float = 0.80f
    const val ADD_DONE: Float = 0.60f
    const val CANCEL_NONE: Float = 0.99f

    /** 화면 글자 정리: NFC로 합치고 보이지 않는 서식 글자(폭 없는 공백 등)는 뺀다. */
    fun norm(s: String): String =
        Normalizer.normalize(s, Normalizer.Form.NFC).filter { Character.getType(it) != Character.FORMAT.toInt() }

    /** 디버그용(글자 없음): 길이, NFC였는지, 한글·ASCII·공백 밖 글자 수. */
    fun shape(s: String): String {
        val odd = s.count { !(it in '가'..'힣' || it in 'ㄱ'..'ㅣ' || it.code < 128 || it.isWhitespace()) }
        return "len=${s.length} nfc=${if (Normalizer.isNormalized(s, Normalizer.Form.NFC)) 1 else 0} odd=$odd"
    }

    fun scan(input: List<Bubble>): Scan {
        val bubbles = input.map { it.copy(text = norm(it.text)) }
        val hits = ArrayList<Hit>()
        var doneAt: Int? = null
        val cleared = ArrayList<String>(); val clearedAt = ArrayList<Int>(); val clearedByRun = ArrayList<Boolean>()
        val taken = ArrayList<String>(); val takenAt = ArrayList<Int>()
        val dones = ArrayList<DoneSig>()
        val why = StringBuilder()
        // 내 말풍선(i)에서 나온 문구가 상대가 부탁한 일과 같은 일이면("네 제출할게요"·"아직 안 했어요"), 새로 넣지 않고
        // 그 일을 내 대답 자리로 옮김: 같은 일이 두 번 안 잡히고, 부탁이 화면에 원래 있던 것이어도 내 대답이 새 말풍선이면 저장됨
        fun answersAsked(phrase: String, i: Int, viaOther: Boolean): Boolean {
            val other = (i - 1 downTo 0).firstOrNull { !bubbles[it].mine }
            val bare = !phrase.removeSuffix(" 함").contains(' ')
            val k = hits.indexOfLast { h ->
                h.asked && (taskWord(h.phrase) == taskWord(phrase) || (h.at == other && (viaOther || bare)))
            }
            if (k < 0) return false
            hits[k] = hits[k].copy(at = i)
            return true
        }
        for ((i, b) in bubbles.withIndex()) {
            var viaOther = false
            if (!b.mine) {
                // 상대가 부탁한 일. 원문에서 대상·마감·할 일 이름만 떼어 문구로
                askedPhrase(b.text)?.let { (phrase, common) ->
                    if (hits.none { it.phrase == phrase }) { hits.add(Hit(phrase, i, common, asked = true)); why.append("${i}A ") }
                }
                continue
            }
            val t = b.text.trim()
            if (t.isEmpty()) { why.append("${i}_ "); continue }
            if (REGRET.containsMatchIn(t) || CANCEL.containsMatchIn(t)) { why.append("${i}R "); continue }
            val body = t.trimEnd { it in ".~…!ㅋㅎㅠㅜ " || it.isSurrogate() || Character.getType(it) == Character.OTHER_SYMBOL.toInt() }
            val tail = body.trimEnd('?', '？').trimEnd { it in ".~…!ㅋㅎㅠㅜ " }
            if (body.endsWith("?") || body.endsWith("？") || QUESTION_TAIL.containsMatchIn(tail)) { why.append("${i}Q "); continue }
            val tokens = tokenize(t)
            if (tokens.any { ORDER_TOKEN.matches(it) } || ORDER_TAIL.containsMatchIn(tail)) { why.append("${i}O "); continue }
            if (RESOLUTION.containsMatchIn(t) || NOT_TODO.containsMatchIn(t)) { why.append("${i}N "); continue }

            val prev: List<String>
            var negPath = false
            var sig: Sig? = findMust(tokens) ?: findPostpone(tokens)
            if (sig != null) {
                prev = clean(tokens.subList(0, sig.index))
            } else if (NEG.containsMatchIn(t) || (tokens == listOf("ㄴㄴ") && askedDone(bubbles, i))) {
                negPath = true
                sig = Sig(tokens.size, "", "해")
                val rest = ArrayList<String>()
                var skip = false
                for (tk in tokens) {
                    if (skip) { skip = false; continue }
                    if (tk == "안" || tk == "못") { skip = true; continue }
                    if (!NEG_TOKEN.matches(tk) && tk != "ㄴㄴ") rest.add(tk)
                }
                if (Regex("어제|그제|지난").containsMatchIn(t)) { why.append("${i}P "); continue } // 지난 일 얘기("어제는 게임하다가 까먹은거고")
                if (t.contains("?") || t.contains("？")) { why.append("${i}Q "); continue } // "그래? 나 못 봤는데"처럼 되묻는 말
                prev = clean(rest)
                if (prev.size > 3) { why.append("${i}L "); continue } // 긴 말은 대답이 아니라 이야기(예: "~있다는걸 까먹음")
            } else {
                if (isDone(t)) {
                    for ((p, r) in clearDone(hits, bubbles, i)) { cleared += p; clearedAt += i; clearedByRun += r }
                    dones += doneSig(bubbles, i)
                    doneAt = i
                    why.append("${i}D ")
                    continue
                }
                val model = classifier
                val p = if (model != null && ADD_ON && hangulCount(t) >= 2) model.classify(t) else null
                if (p == null || p.size < 3) { why.append("${i}- "); continue }
                val mx = p.max()
                if (p[0] >= ADD_TODO && p[0] == mx) {
                    val words = clean(tokenize(t))
                    var common = false
                    val phrase: String? = if (words.isEmpty()) {
                        fromOther(bubbles, i)?.also { common = it.second; viaOther = true }?.first
                    } else {
                        val last = words.last()
                        val pv = words.dropLast(1)
                        // 모델은 이 말을 봤으니 문구도 이 말에서만. 상대 말(fromOther)은 야가 진짜 서술 자리일 때만.
                        // 야가 서술 자리(끝)일 때만 "~야 + 가벼운 동사"로 봄("야근"·"야식"은 아님)
                        val ya = last.lastIndexOf("야")
                        if (last.endsWith("야") || MUST_AHEAD.containsMatchIn(last) || (ya >= 1 && last.length - ya <= 3)) {
                            val stem = last.substring(0, ya)
                            if (pv.isEmpty() && stem in LIGHT) fromOther(bubbles, i)?.also { common = it.second; viaOther = true }?.first
                            else build(pv, stem, "").also { common = it.second }.first
                        } else fit(words)
                    }
                    if (phrase == null) { why.append("${i}E "); continue }
                    if (takenBy(t, bubbles.getOrNull(i + 1))) {
                        taken += phrase; takenAt += i + 1
                        why.append("${i}T "); continue
                    }
                    if (answersAsked(phrase, i, viaOther)) { why.append("${i}U "); continue }
                    hits.add(Hit(phrase, i, common))
                    why.append("${i}M ")
                } else if (p[1] >= ADD_DONE && p[1] == mx) {
                    for ((ph, r) in clearDone(hits, bubbles, i)) { cleared += ph; clearedAt += i; clearedByRun += r }
                    dones += modelDoneSig(bubbles, i)
                    doneAt = i
                    why.append("${i}m ")
                } else why.append("${i}- ")
                continue
            }

            val onlyTime = sig.ji && prev.all { it in TIME_WORDS }
            val noun = if (!negPath && prev.isEmpty() && (sig.prefix + sig.stem).length <= 2) nounBefore(bubbles, i) else null
            val built = (if (noun != null) {
                build(noun, sig.prefix, sig.stem)
            } else if ((prev.isEmpty() || onlyTime) && (sig.prefix + sig.stem) in LIGHT) {
                viaOther = true
                fromOther(bubbles, i)
            } else {
                build(prev, sig.prefix, sig.stem)
            }) ?: run { why.append("${i}E "); null } ?: continue

            val cm = classifier
            if (CANCEL_ON && cm != null && !negPath && !built.second && hangulCount(t) >= 2) {
                val cp = cm.classify(t)
                if (cp.size >= 3 && cp[2] >= CANCEL_NONE) { why.append("${i}X "); continue }
            }

            if (takenBy(t, bubbles.getOrNull(i + 1))) {
                taken += built.first; takenAt += i + 1
                why.append("${i}T "); continue
            }
            if (answersAsked(built.first, i, viaOther)) { why.append("${i}U "); continue }
            hits.add(Hit(built.first, i, built.second))
            why.append("${i}H ")
        }
        val d = doneAt
        return Scan(
            hits, if (d != null && hits.none { it.at > d }) d else null, why.toString().trim(),
            cleared, clearedAt, clearedByRun, taken, takenAt, dones,
        )
    }
}
