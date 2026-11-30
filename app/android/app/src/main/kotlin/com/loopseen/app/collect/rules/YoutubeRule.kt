package com.loopseen.app.collect.rules

import com.loopseen.app.collect.Capture
import com.loopseen.app.collect.Node

// 유튜브: "@채널" 노드를 기준으로 일반 영상은 바로 위, 쇼츠는 바로 아래가 제목.
// 홈·검색(채널 노드 없음), 광고(ad_progress_text), 댓글창은 저장 안 함. 진행시간은 요약에 남긴다.
object YoutubeRule : AppRule {
    private val progressRe = Regex("""(\d+시간 )?(\d+분 )?\d+초 중 (\d+시간 )?(\d+분 )?\d+초""")
    // 쇼츠 화면에서 채널 아래에 "구독자 3.87만명"이 제목처럼 뜨는 경우가 있음 (2026-10-27 실기기)
    private val subscriberCountRe = Regex("""^구독자 .+명$""")
    private val shortsSkip = setOf("구독", "수수료 지급", "AI", "관심 없음", "관심 있음")
    // 영상 화면이 아닌 곳의 표시 (11-30 실데이터, 52행이 영상이 아닌데 저장됐음):
    // 내 페이지·채널 카드의 "채널 보기"·"채널 수정"·"채널 URL", 게시물·목록에서 @핸들 바로 뒤에 붙는 올린 때("2일 전")
    private val notVideo = setOf("채널 보기", "채널 수정", "채널 URL")
    private val agoRe = Regex("""^\d+\s*(초|분|시간|일|주|개월|달|년)\s*전$""")
    // 통계 줄은 제목이 아님: "좋아요 369개. 조회수 1.8만회. 1개월 전 더보기", "동영상 282개", "구독자 3.38만명 • 동영상 282개"
    // 올린 때("2일 전")도 제목이 아님 (11-30 폰 홈에 제목 "2일 전"인 카드가 떴음).
    // 숫자뿐인 줄("3.4천", "1.2만회")도: 공식 아티스트 채널 영상에서 좋아요 수가 제목으로 저장됐음 (11-30 실데이터)
    private val statsRe = Regex("""^(좋아요|동영상|구독자|조회수) [\d.,천만억]+[개명회]|조회수 [\d.,천만억]+회|^[\d.,]+\s*[천만억]?\s*[개명회]?$|^\d+\s*(초|분|시간|일|주|개월|년)\s*전$""")

    // 유튜브는 제목·채널을 text와 desc 둘 다에 같은 값으로 넣은 ViewGroup으로 그린다.
    // 21.43(2026-10-29 업데이트)부터 쇼츠는 text 없이 desc만 있는 View로 그림 (버튼류는 Button·RadioButton이라 안 걸림)
    private fun label(n: Node): String? {
        val d = n.desc?.trim()
        val t = n.text?.trim()
        return when {
            n.cls?.endsWith("ViewGroup") == true && !t.isNullOrEmpty() && t == d -> t
            n.cls?.endsWith(".View") == true && t == null && !d.isNullOrEmpty() -> d
            else -> null
        }
    }

    // 일반 영상의 댓글·설명 패널(engagement_panel_wrapper) 안은 버린다. 닫혀 있을 땐 빈 껍데기라 잃는 게 없고,
    // 열려 있으면 댓글 작성자 @핸들·"좋아요 N개"가 채널·제목으로 잡힘 (2026-10-28 실데이터). 패널이 영상 제목을 가리면 저장 안 함.
    private fun withoutPanel(nodes: List<Node>): List<Node> {
        val out = ArrayList<Node>(nodes.size)
        var panelDepth = -1
        for (n in nodes) {
            if (panelDepth >= 0) { if (n.depth > panelDepth) continue else panelDepth = -1 }
            if (n.shortId == "engagement_panel_wrapper") panelDepth = n.depth
            out += n
        }
        return out
    }

    override fun extract(pkg: String, nodes: List<Node>, ts: Long): Capture? {
        val vis = withoutPanel(nodes).filter { it.visible }
        if (vis.any { it.shortId == "ad_progress_text" || it.shortId == "app_engagement_panel" }) return null
        // 채널 페이지(홈·동영상·재생목록 탭) — 영상 화면이 아님
        if (vis.any { it.shortId == "tabs_bar_text_tab_view" }) return null
        val handleIdx = vis.indexOfFirst { label(it)?.startsWith("@") == true }
        if (handleIdx < 0) return null
        val handle = label(vis[handleIdx])!!
        val progress = vis.firstNotNullOfOrNull { n -> n.desc?.let { progressRe.find(it)?.value } }

        val isWatch = vis.any { it.shortId == "watch_player" }
        val title: String
        if (isWatch) {
            title = (handleIdx - 1 downTo 0).firstNotNullOfOrNull { i -> label(vis[i])?.takeUnless(statsRe::containsMatchIn) } ?: return null
        } else {
            val after = (handleIdx + 1 until vis.size).mapNotNull { label(vis[it]) }
            if (after.any { it in notVideo }) return null
            // 쇼츠는 @핸들 다음이 구독 버튼·제목. 올린 때가 먼저 나오면 게시물·목록의 한 칸이라 영상 화면이 아님
            if (after.firstOrNull { it !in shortsSkip }?.let(agoRe::matches) == true) return null
            title = (handleIdx + 1 until vis.size).firstNotNullOfOrNull { i ->
                label(vis[i])?.takeIf {
                    it.length >= 4 && it !in shortsSkip && !it.contains(" · ") && !it.startsWith("@") &&
                        !subscriberCountRe.matches(it) && !statsRe.containsMatchIn(it)
                }
            } ?: return null
        }
        // 작성자는 쇼츠·일반 영상 모두 @핸들 (표시 이름을 섞으면 같은 채널이 두 이름이 됨: "하늘음표" vs "@SkyTaste")
        // "@hearts2hearts.official 공식 아티스트 채널"처럼 핸들 뒤에 설명이 붙는 채널이 있음 (11-30 실데이터) → 핸들만
        val author = handle.substringBefore(' ')
        return Capture(pkg, clean(title).cut(TITLE_MAX), progress, author, null, ts)
    }

    // 제목 정리: 해시태그(#shorts·#리센느…)와 보이지 않는 글자(u200b) 빼기. "#1"처럼 숫자만은 해시태그로 안 봄. 해시태그만 있는 제목은 # 만 떼고 남김 (11-09 실데이터)
    private val invisibleRe = Regex("[\u200b\u200c\u200d\u2060\ufeff]")
    private val hashtagRe = Regex("""(^|\s)#[^\s#]*[A-Za-z가-힣][^\s#]*""")
    private val edgeSepRe = Regex("""^[\s|·•\-–—]+|[\s|·•\-–—]+$""")
    internal fun clean(raw: String): String {
        val t = raw.replace(invisibleRe, " ")
        val stripped = t.replace(hashtagRe, " ").replace(Regex("""\s+"""), " ").replace(edgeSepRe, "")
        if (stripped.length >= 4) return stripped
        return t.replace("#", " ").replace(Regex("""\s+"""), " ").trim()
    }
}
