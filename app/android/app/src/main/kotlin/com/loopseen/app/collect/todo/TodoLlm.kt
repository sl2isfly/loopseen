package com.loopseen.app.collect.todo

/** 중계 서버(Claude)에 할 일 판정을 물어봄. 앱은 JSON만 넘기고 콜백으로 [(번호, 문구)] 또는 null(실패 → 규칙). */
fun interface TodoJudge {
    fun judge(json: String, cb: (List<Pair<Int, String>>?) -> Unit)
}

/**
 * 할 일 판정에 보낼 말풍선 고르기·가명 처리·요청/응답 JSON. 순수 함수(tool/todo_llm_eval과 같은 규칙).
 * 보내는 것: 새 내 말풍선 중 할 일 신호가 있는 것(후보) + 그 앞뒤 내 말풍선 2개씩
 *           + 그중 짧은 대답(아직·ㅇㅋ 등) 바로 앞 상대 말풍선 하나. 전화·계좌·메일은 <전화1>처럼 가림.
 */
object TodoLlm {
    data class Line(val i: Int, val me: Boolean, val t: String, val rule: String? = null)
    /** lines: 보낼 줄, back: 가린 값 → 원래 값, cand: 답으로 받아들일 번호(새 내 후보 말풍선) */
    data class Req(val lines: List<Line>, val back: Map<String, String>, val cand: Set<Int>)

    private const val MAX_LINES = 30
    private const val MAX_LINE_LEN = 200
    private const val MAX_BYTES = 8000 // 서버 상한 8192

    private val PATS = listOf(
        "전화" to Regex("01[016789]-?\\d{3,4}-?\\d{4}"),
        "계좌" to Regex("\\d{2,6}-\\d{2,6}-\\d{2,8}"),
        "메일" to Regex("[\\w.+-]+@[\\w-]+\\.[\\w.]+"),
    )
    private val SIGNAL = Regex(
        "해야|야[됨돼되대댐뎀징지겠]|할게|할께|할거|할꺼|함$|이따|낼|내일|오늘 ?(안|밤|중)|아직|맞다|까먹|챙기|챙겨|" +
            "예약|보낼|올릴|올려|맞출|낼게|갈게|살게|사갈|해놔|놔야|하면 되"
    )
    private val ACK = Regex("아직|맞다|까먹|ㅇㅋ|ㅇㅇ|응|웅|그래|알겠|넹|네|ㄴㄴ|오키|콜|해야|할게|할께|하께|낼|이따|안 ?했|안함|안 ?물어")

    /** 글들의 전화·계좌·메일을 <전화1>처럼 바꿈(같은 값은 같은 이름). 바꾼 글들, 이름→원래 값 */
    fun pseudo(texts: List<String>): Pair<List<String>, Map<String, String>> {
        val m = LinkedHashMap<String, String>()
        val out = texts.map { t0 ->
            var t = t0
            for ((name, re) in PATS) {
                for (s in re.findAll(t).map { it.value }.distinct().toList()) {
                    val ph = m.getOrPut(s) { "<$name${m.size + 1}>" }
                    t = t.replace(s, ph)
                }
            }
            t
        }
        return out to m.entries.associate { (k, v) -> v to k }
    }

    fun unpseudo(s: String, back: Map<String, String>): String {
        var t = s
        for ((ph, orig) in back) t = t.replace(ph, orig)
        return t
    }

    private fun shortReply(b: List<Bubble>, i: Int): Boolean {
        val t = b[i].text
        return b[i].mine && t.length <= 14 && '\n' !in t && ACK.containsMatchIn(t) && i > 0 && !b[i - 1].mine
    }

    /** 보낼 게 없으면(새 후보 없음) null */
    fun select(bubbles: List<Bubble>, hits: List<Hit>, fresh: Set<Int>): Req? {
        val n = bubbles.size
        val hitAt = LinkedHashMap<Int, String>()
        for (h in hits) hitAt.putIfAbsent(h.at, h.phrase)
        val cand = (0 until n).filter { i ->
            i in fresh && bubbles[i].mine && (i in hitAt || SIGNAL.containsMatchIn(bubbles[i].text))
        }
        if (cand.isEmpty()) return null
        val send = sortedSetOf<Int>()
        for (i in cand) {
            val near = (maxOf(0, i - 6) until minOf(n, i + 7)).filter { bubbles[it].mine }
            val k = near.indexOf(i)
            send += near.subList(maxOf(0, k - 2), minOf(near.size, k + 3))
        }
        val ctx = send.filter { shortReply(bubbles, it) }.map { it - 1 }
        var idx = (send + ctx).toSortedSet().toList()
        if (idx.size > MAX_LINES) idx = idx.takeLast(MAX_LINES)

        // 말풍선 글과 규칙 후보 문구를 한 번에 가림(같은 값은 같은 이름)
        val raw = idx.map { bubbles[it].text.replace(Regex("\\s+"), " ").trim().take(MAX_LINE_LEN) }
        val rules = idx.map { hitAt[it] }
        val (texts, back) = pseudo(raw + rules.map { it ?: "" })
        var lines = idx.mapIndexed { k, i ->
            Line(i, bubbles[i].mine, texts[k], rules[k]?.let { texts[idx.size + k] })
        }
        // 서버 본문 상한: 앞(오래된) 줄부터 버림
        while (lines.size > 1 && requestJson(lines).toByteArray(Charsets.UTF_8).size > MAX_BYTES) lines = lines.drop(1)
        val kept = lines.map { it.i }.toSet()
        val c = cand.filter { it in kept }.toSet()
        if (c.isEmpty() || lines.none { it.me }) return null
        return Req(lines, back, c)
    }

    private fun esc(s: String) = buildString {
        append('"')
        for (ch in s) when {
            ch == '"' -> append("\\\"")
            ch == '\\' -> append("\\\\")
            ch < ' ' -> append("\\u%04x".format(ch.code))
            else -> append(ch)
        }
        append('"')
    }

    fun requestJson(lines: List<Line>): String = lines.joinToString(",", "{\"lines\":[", "]}") { l ->
        "{\"i\":${l.i},\"me\":${l.me},\"t\":${esc(l.t)}" + (l.rule?.let { ",\"rule\":${esc(it)}" } ?: "") + "}"
    }

    /** {"todos":[{"i":3,"phrase":"..."}]} → [(3, "...")]. todos가 null이거나 못 읽으면 null */
    fun parseResponse(body: String): List<Pair<Int, String>>? {
        val o = try { MiniJson(body).parseTop() } catch (_: Exception) { return null } as? Map<*, *> ?: return null
        val todos = o["todos"] as? List<*> ?: return null
        val out = ArrayList<Pair<Int, String>>()
        for (t in todos) {
            val m = t as? Map<*, *> ?: continue
            val i = (m["i"] as? Double)?.takeIf { it == Math.floor(it) && it >= 0 && it < 1000 }?.toInt() ?: continue
            val p = (m["phrase"] as? String)?.trim()?.takeIf { it.isNotEmpty() } ?: continue
            out += i to p
        }
        return out
    }
}

/** 응답 읽기용 아주 작은 JSON 파서(JVM 단위 테스트엔 org.json이 없어서). 숫자는 Double. */
internal class MiniJson(private val s: String) {
    private var p = 0
    fun parseTop(): Any? { val v = value(); ws(); require(p == s.length); return v }
    private fun ws() { while (p < s.length && s[p] in " \t\r\n") p++ }
    private fun value(): Any? {
        ws()
        require(p < s.length)
        return when (val c = s[p]) {
            '{' -> obj()
            '[' -> arr()
            '"' -> str()
            't' -> lit("true", true)
            'f' -> lit("false", false)
            'n' -> lit("null", null)
            else -> if (c == '-' || c in '0'..'9') num() else throw IllegalArgumentException()
        }
    }
    private fun lit(w: String, v: Any?): Any? { require(s.startsWith(w, p)); p += w.length; return v }
    private fun num(): Double {
        val st = p
        while (p < s.length && (s[p] in "+-.eE" || s[p] in '0'..'9')) p++
        return s.substring(st, p).toDouble()
    }
    private fun str(): String {
        p++
        val b = StringBuilder()
        while (true) {
            require(p < s.length)
            val c = s[p++]
            when (c) {
                '"' -> return b.toString()
                '\\' -> {
                    when (val e = s[p++]) {
                        'n' -> b.append('\n'); 't' -> b.append('\t'); 'r' -> b.append('\r')
                        'b' -> b.append('\b'); 'f' -> b.append('\u000c')
                        'u' -> { b.append(s.substring(p, p + 4).toInt(16).toChar()); p += 4 }
                        else -> b.append(e)
                    }
                }
                else -> b.append(c)
            }
        }
    }
    private fun arr(): List<Any?> {
        p++
        val out = ArrayList<Any?>()
        ws()
        if (s[p] == ']') { p++; return out }
        while (true) {
            out += value(); ws()
            when (s[p++]) { ',' -> continue; ']' -> return out; else -> throw IllegalArgumentException() }
        }
    }
    private fun obj(): Map<String, Any?> {
        p++
        val out = LinkedHashMap<String, Any?>()
        ws()
        if (s[p] == '}') { p++; return out }
        while (true) {
            ws(); require(s[p] == '"')
            val k = str(); ws(); require(s[p++] == ':')
            out[k] = value(); ws()
            when (s[p++]) { ',' -> continue; '}' -> return out; else -> throw IllegalArgumentException() }
        }
    }
}
