package com.loopseen.app.collect.rules

import com.loopseen.app.collect.Capture
import com.loopseen.app.collect.Node
import java.net.URLDecoder

// Chrome: 주소창(url_bar)에서 도메인, 위키는 경로에서 제목, 나머지는 웹 페이지 휴리스틱.
// 검색 결과 페이지는 검색어(입력 글자)가 들어 있어서 저장하지 않는다.
object ChromeRule : AppRule {
    private const val TOOLBAR_PREFIX = "com.android.chrome:id/"
    private val urlRe = Regex("""^([a-z0-9-]+\.)+[a-z]{2,}(/.*)?$""")
    private val sectionRe = Regex("""^/[A-Za-z][A-Za-z\-]{0,23}/?$""")
    // 게시판 목록 ("/board/programming"; 글은 "/board/programming/2942241"): 화면 속 글 제목·"공지"·"추천"이 잡힘 → 섹션처럼
    private val boardListRe = Regex("""^/(board|bbs|lists?|category|tags?|forums?|gallery)/[\w\-]*[A-Za-z][\w\-]*/?$""")
    private val wikiPathRe =Regex("""^/(?:w|wiki)/([^?#]+)""")

    // 아래로 스크롤하면 주소창이 숨고 WebView만 남는다(S25 실측). 링크로 페이지가 바뀌면 크롬이 주소창을 다시 보여주므로
    // 마지막으로 본 주소를 이어서 쓴다. 10분 넘으면 버림.
    private const val LAST_URL_MS = 10 * 60_000L
    @Volatile private var lastUrl: Pair<String, Long>? = null
    // 링크로 페이지가 바뀌면 본문이 먼저 그려지고 주소창이 늦게 바뀐다(S25 실측: 나무위키 본문이 idomin.com으로 저장).
    // 주소는 같은데 글자가 거의 다 바뀌었으면 이번 읽기는 건너뜀 → 3초 뒤 다시 읽을 때 새 주소로 저장됨
    private const val SAME_PAGE_MIN = 0.3
    @Volatile private var lastPage: Pair<String, Set<String>>? = null

    internal fun forget() { lastUrl = null; lastPage = null; PagePrivacy.forget() }

    private fun looksStale(url: String, page: List<Node>): Boolean {
        val words = page.mapNotNullTo(HashSet()) { n -> n.text?.trim()?.takeIf { it.isNotEmpty() } }
        val prev = lastPage
        lastPage = url to words
        if (prev == null || prev.first != url || prev.second.isEmpty() || words.isEmpty()) return false
        val overlap = prev.second.count { it in words }.toDouble() / minOf(prev.second.size, words.size)
        return overlap < SAME_PAGE_MIN
    }

    override fun extract(pkg: String, nodes: List<Node>, ts: Long): Capture? {
        val bar = nodes.firstOrNull { it.shortId == "url_bar" }?.text?.trim()
        val fullUrl = when {
            bar != null -> bar.also { if (urlRe.matches(it)) lastUrl = it to ts }
            nodes.any { it.cls?.endsWith("WebView") == true } ->
                lastUrl?.takeIf { ts - it.second <= LAST_URL_MS }?.first ?: return null
            else -> return null
        }
        if (!urlRe.matches(fullUrl)) return null // 주소창에 입력 중인 글자 등
        // "#소제목"은 같은 페이지 안 위치 (kotlinlang은 스크롤하면 주소 뒤에 붙임) → 버림
        val url = fullUrl.substringBefore('#')
        val host = url.substringBefore('/')
        val path = url.removePrefix(host)
        if (isSearch(host, path)) return null
        // 로그인·인증은 버림, 주문·결제는 화면 글자 대신 "주문 중: 직전에 본 상품" (이름·배송지 누출, 11-09)
        when (val kind = PagePrivacy.kind(host, path)) {
            PagePrivacy.Kind.AUTH -> return null
            PagePrivacy.Kind.NORMAL -> {}
            else -> return Capture(pkg, PagePrivacy.orderTitle(kind, host, ts), null, null, host, ts)
        }

        val page = nodes.filter { it.id?.startsWith(TOOLBAR_PREFIX) != true }
        if (WebPage.isLoading(page)) return null
        if (looksStale(url, page)) return null
        // 저장하는 주소는 경로까지만: ?뒤(검색어·로그인·공유 토큰)는 버림
        val stored = pageUrl(url)
        // 사이트 첫 화면(경로 없음)은 피드·목록이라 화면 속 글 하나를 제목으로 고르면 틀림 (velog 홈) → 도메인만
        if (path.isEmpty() || path == "/") return Capture(pkg, host, null, null, host, ts, url = stored)
        // 섹션 페이지(경로 한 단어, 숫자·쿼리 없음: "/tech", "/technology")도 기사 목록 → "도메인/섹션"
        if (sectionRe.matches(path) || isBoardList(path)) return Capture(pkg, host + path.substringBefore('?').trimEnd('/'), null, null, host, ts, url = stored)
        val title = wikiTitle(path) ?: WebPage.title(page, path)
            ?: if (WebPage.hasCookieNotice(page)) return null else host
        if (title != host) PagePrivacy.remember(host, title.cut(TITLE_MAX), ts)
        return Capture(pkg, title.cut(TITLE_MAX), WebPage.firstParagraph(page, title), null, host, ts, url = stored)
    }

    // 쿼리(?page=2)는 떼고 판정. 마지막 마디에 하이픈이 2개 넘으면 기사 주소("/gallery/2026-best-photos")라 목록 아님 (11-02 검증)
    internal fun isBoardList(path: String): Boolean {
        val p = path.substringBefore('?').substringBefore('#')
        if (!boardListRe.matches(p)) return false
        return p.trimEnd('/').substringAfterLast('/').count { it == '-' } < 2
    }

    internal fun pageUrl(url: String): String = url.substringBefore('#').substringBefore('?').trimEnd('/')

    // 검색 결과 페이지. 전엔 주소에 "search"만 들어가도 버려서 "/research/…" 문서가 통째로 안 남았음 (11-29).
    // 경로 마디가 search(·search.naver·search.php)이거나 ?뒤에 검색어 값이 있을 때만
    private val searchSegRe = Regex("""(^|/)search(\.[a-z]+)?(/|$)""")
    private val searchQueryRe = Regex("""[?&](q|query|search_query|keyword|kwd|wd)=""")
    // 구글은 검색·메일·문서(개인 내용)라 통째로 빼되, 공개 문서 사이트만 남김
    private val googleDocs = setOf("developers.google.com", "cloud.google.com", "support.google.com", "firebase.google.com")
    internal fun isSearch(host: String, path: String): Boolean {
        if (host.contains("google.") && host !in googleDocs) return true
        val p = path.substringBefore('#')
        return searchSegRe.containsMatchIn(p.substringBefore('?').lowercase()) || searchQueryRe.containsMatchIn(p)
    }

    private fun wikiTitle(path: String): String? =
        wikiPathRe.find(path)?.groupValues?.get(1)?.let { URLDecoder.decode(it, "UTF-8").replace('_', ' ') }
}
