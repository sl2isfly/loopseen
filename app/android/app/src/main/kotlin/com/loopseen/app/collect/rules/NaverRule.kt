package com.loopseen.app.collect.rules

import com.loopseen.app.collect.Capture
import com.loopseen.app.collect.Node

// 네이버 앱: 인앱 브라우저의 WebView 노드 글자가 페이지 제목. 홈 피드(WebView 제목 없음)와 검색 결과는 저장 안 함.
object NaverRule : AppRule {
    private val authTitleRe = Regex("""로그인|본인\s?인증|본인확인|비밀번호|휴대폰 인증|sign in|log in""", RegexOption.IGNORE_CASE)
    private val orderTitleRe = Regex("""주문|결제|장바구니|배송지|구매하기|checkout""", RegexOption.IGNORE_CASE)

    override fun extract(pkg: String, nodes: List<Node>, ts: Long): Capture? {
        val webIdx = nodes.indexOfFirst { it.cls?.endsWith("WebView") == true && (it.text?.trim()?.length ?: 0) >= 4 }
        if (webIdx < 0) return null
        val title = nodes[webIdx].text!!.trim()
        if (title.contains("네이버 검색") || title == "NAVER") return null
        // 주소가 안 읽혀서 문서 제목으로 판정: 로그인·인증은 버림, 주문·결제는 요약 없이 제목만
        if (authTitleRe.containsMatchIn(title) || PagePrivacy.looksPersonal(title)) return null
        if (orderTitleRe.containsMatchIn(title)) return Capture(pkg, title.cut(TITLE_MAX), null, null, null, ts)
        val page = nodes.subList(webIdx + 1, nodes.size)
        return Capture(pkg, title.cut(TITLE_MAX), WebPage.firstParagraph(page, title), null, null, ts)
    }
}
