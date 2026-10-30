package com.loopseen.app.collect.rules

import com.loopseen.app.collect.Capture
import com.loopseen.app.collect.Node

// 네이버 앱: 인앱 브라우저의 WebView 노드 글자가 페이지 제목. 홈 피드(WebView 제목 없음)와 검색 결과는 저장 안 함.
object NaverRule : AppRule {
    override fun extract(pkg: String, nodes: List<Node>, ts: Long): Capture? {
        val webIdx = nodes.indexOfFirst { it.cls?.endsWith("WebView") == true && (it.text?.trim()?.length ?: 0) >= 4 }
        if (webIdx < 0) return null
        val title = nodes[webIdx].text!!.trim()
        if (title.contains("네이버 검색") || title == "NAVER") return null
        val page = nodes.subList(webIdx + 1, nodes.size)
        return Capture(pkg, title.cut(TITLE_MAX), WebPage.firstParagraph(page, title), null, null, ts)
    }
}
