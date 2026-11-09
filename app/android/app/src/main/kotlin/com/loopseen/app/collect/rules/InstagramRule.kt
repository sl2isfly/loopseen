package com.loopseen.app.collect.rules

import com.loopseen.app.collect.Capture
import com.loopseen.app.collect.Node

// 인스타: 릴스(작성자+캡션), 피드 게시물(작성자+캡션)만. 스토리·DM·댓글·검색·프로필은 저장 안 함.
// 캐러셀 "사진 2/19, 좋아요 …"는 제목에 쓰지 않아서 넘겨도 같은 제목 → 중복 제거됨.
object InstagramRule : AppRule {
    private val adLabels = setOf("광고", "스폰서", "Sponsored")

    // 인스타는 캡션 첫 줄 끝에서 "…"로 잘라 준다(펼치기 전엔 전체가 안 읽힘). 잘린 자리가 단어 중간인지는 알 수 없어서,
    // 마지막 조각이 2글자 이하일 때만 반쪽 단어로 보고 버림: "가족간에 돈을 빌…" → "가족간에 돈을",
    // "일 그만두려는 와이프…"는 그대로 (10-28 실데이터).
    internal fun untruncate(caption: String): String {
        val t = caption.trim()
        if (!t.endsWith("…")) return t
        val body = t.removeSuffix("…")
        if (body.endsWith(" ")) return body.trim()
        val cut = body.lastIndexOf(' ')
        return if (cut > 0 && body.length - cut - 1 <= 2) body.substring(0, cut).trim() else body.trim()
    }

    // 캡션 자리에 뜨는 표시·버튼 문구 (10-28 실데이터 "AI로 번역하기", "AI로 생성한 프로필")
    private val notCaption = setOf("AI 콘텐츠", "AI로 번역하기", "AI로 생성한 프로필", "번역 보기")
    private val spaceRe = Regex("""\s+""")

    // 여러 줄 캡션은 한 줄로, 버튼 문구·글자 없는 캡션("⠀")은 버림
    private fun cleanCaption(raw: String?): String? {
        val t = raw?.replace(spaceRe, " ")?.trim() ?: return null
        if (t in notCaption || t.none(Char::isLetterOrDigit)) return null
        return untruncate(t).takeIf { it.isNotEmpty() }
    }

    // 공동 게시물은 첫 계정만: "liminalsp3ces 외 3명" → "liminalsp3ces", "a님과 b님" → "a" (같은 사람이 두 이름이 되지 않게)
    private fun cleanAuthor(raw: String): String =
        raw.trim().substringBefore(" 외 ").substringBefore("님과").removeSuffix("님").trim()

    // 내 게시물·내 프로필 화면은 이어볼 게 아님 (11-09 실데이터: 인스타 1475행 중 218행이 내 계정 si2isf 캡션·"게시물" 임시 제목).
    // 내 게시물에만 "게시물 홍보하기"(boost_post)·"인사이트 보기"(inline_insights_*)가 붙고,
    // 내 프로필은 프로필 사진 desc가 "회원님의 프로필. …". 남의 게시물·프로필엔 없음 (S25 덤프)
    private fun isOwn(n: Node): Boolean {
        val id = n.shortId
        return id == "boost_post" || id?.startsWith("inline_insights") == true ||
            n.desc?.startsWith("회원님의 프로필") == true
    }

    override fun extract(pkg: String, nodes: List<Node>, ts: Long): Capture? {
        val vis = nodes.filter { it.visible }
        if (vis.any { it.cls?.contains("EditText") == true || it.cls?.contains("AutoCompleteTextView") == true }) return null
        if (vis.any(::isOwn)) return null
        return reel(pkg, vis, ts) ?: feedPost(pkg, vis, ts)
    }

    private fun reel(pkg: String, vis: List<Node>, ts: Long): Capture? {
        val authorIdx = vis.indexOfFirst { it.shortId == "clips_author_username" && it.text != null }
        if (authorIdx < 0) return null
        val author = cleanAuthor(vis[authorIdx].text!!)
        // 작성자 뒤 ~ 좋아요 버튼 앞, id 없는 노드의 desc가 캡션 (음악 "가수 · 곡"은 제외)
        val title = vis.drop(authorIdx + 1)
            .takeWhile { it.shortId != "like_button" }
            .firstNotNullOfOrNull { n ->
                n.desc?.takeIf { n.id == null && n.text == null && !it.contains(" · ") }?.let(::cleanCaption)
            }
        return Capture(pkg, (title ?: "$author 릴스").cut(TITLE_MAX), null, author, null, ts, provisional = title == null)
    }

    // 피드: 캡션(IgTextLayoutView, "작성자 캡션… 더 보기")이 보이면 그걸 씀. 캡션은 사진 아래라 캡션이 보일 땐
    // 그 게시물 헤더가 이미 화면 위로 사라진 경우가 많아서(인스타 453, 10-30) 작성자는 캡션 첫 단어에서 뽑음.
    // 보이는 헤더가 광고면 그 아래 캡션은 건너뜀. 캡션이 하나도 없으면 헤더로 "작성자 게시물"(임시 제목).
    private fun feedPost(pkg: String, vis: List<Node>, ts: Long): Capture? {
        var ad = false
        // 헤더마다 [이름, 광고 여부]. 광고 표시는 이름 뒤에 나와서 헤더가 끝난 뒤에 판단
        val headers = ArrayList<Pair<String?, Boolean>>()
        fun closeHeader() { if (headers.isNotEmpty()) headers[headers.lastIndex] = headers.last().first to ad }
        for ((i, n) in vis.withIndex()) {
            when {
                n.shortId == "row_feed_profile_header" -> { closeHeader(); ad = false; headers += null to false }
                n.shortId == "secondary_label" && n.text?.trim() in adLabels -> ad = true
                n.shortId == "row_feed_photo_profile_name" && headers.isNotEmpty() ->
                    headers[headers.lastIndex] = n.text to false
                n.cls?.endsWith("IgTextLayoutView") == true && n.text != null && !ad -> {
                    val raw = n.text.trim()
                    // 캡션 바로 뒤 버튼이 계정 이름. 캡션이 계정 이름으로 시작하지 않는 경우도 있음 (광고: "복잡한 설계·제조…")
                    val button = vis.getOrNull(i + 1)?.takeIf { it.depth > n.depth && it.text == null }?.desc?.trim()
                    val author = button ?: raw.substringBefore(' ')
                    val body = if (raw.startsWith("$author ")) raw.removePrefix(author) else raw
                    val title = cleanCaption(body.trim().removeSuffix("더 보기")) ?: continue
                    return Capture(pkg, title.cut(TITLE_MAX), null, cleanAuthor(author), null, ts)
                }
            }
        }
        closeHeader()
        val author = headers.firstOrNull { !it.second && it.first != null }?.first
            ?.let(::cleanAuthor)?.takeIf { it.isNotEmpty() } ?: return null
        return Capture(pkg, "$author 게시물".cut(TITLE_MAX), null, author, null, ts, provisional = true)
    }
}
