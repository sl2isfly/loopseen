package com.loopseen.app.collect.rules

import com.loopseen.app.collect.Capture
import com.loopseen.app.collect.Node

// 카톡: 채팅에서 링크를 눌러 연 인앱 브라우저(InAppBrowserActivity)만. 채팅·친구·오픈채팅 화면은
// CollectorService가 아예 읽지 않는다(주소창 ID가 있을 때만 여기까지 옴). 여기서도 주소창이 없으면 버린다.
// 주소창에는 도메인만 보여서 경로·공유 토큰은 애초에 없음.
object KakaoBrowserRule : AppRule {
    private const val ADDRESS_BAR = "webview_navi_address_bar"
    const val ADDRESS_BAR_ID = "com.kakao.talk:id/$ADDRESS_BAR"
    private val hostRe = Regex("""^([a-z0-9-]+\.)+[a-z]{2,}$""")

    override fun extract(pkg: String, nodes: List<Node>, ts: Long): Capture? {
        val bar = nodes.firstOrNull { it.shortId == ADDRESS_BAR } ?: return null
        val host = bar.text?.trim()?.takeIf { hostRe.matches(it) } ?: return null // 입력 중인 검색어 등
        if (host.contains("google.") || host.contains("search.")) return null // 검색 결과 페이지
        when (val kind = PagePrivacy.kind(host)) {
            PagePrivacy.Kind.AUTH -> return null
            PagePrivacy.Kind.NORMAL -> {}
            else -> return Capture(pkg, PagePrivacy.orderTitle(kind, host, ts), null, null, host, ts)
        }
        val page = nodes.filter { it.id?.startsWith("$pkg:id/") != true } // 카톡 툴바 제외
        val title = WebPage.title(page) ?: host
        if (title != host) PagePrivacy.remember(host, title.cut(TITLE_MAX), ts)
        return Capture(pkg, title.cut(TITLE_MAX), WebPage.firstParagraph(page, title), null, host, ts)
    }
}
