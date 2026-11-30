package com.loopseen.app.collect.rules

import com.loopseen.app.collect.Capture
import com.loopseen.app.collect.Node
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

// 2026-10-27 S25 실제 덤프 기준. 앱 업데이트로 화면 구조가 바뀌면 덤프를 다시 떠서 갱신할 것.
class RulesTest {
    private val chrome = "com.android.chrome"
    private val naver = "com.nhn.android.search"
    private val yt = "com.google.android.youtube"
    private val insta = "com.instagram.android"

    private fun run(name: String, pkg: String, hide: Set<String> = emptySet()): Capture? =
        Rules.extract(pkg, Dumps.load(name, pkg, hide), 1L)

    // --- Chrome
    @Test fun chromeArticle() {
        val c = run("chrome_article", chrome)!!
        assertEquals("양산시 중앙동민 화합한마당 행사", c.title)
        assertEquals("idomin.com", c.domain)
        assertTrue(c.summary!!.startsWith("양산시 중앙동행정복지센터는"))
    }

    @Test fun chromeWiki() {
        val c = run("chrome_wiki", chrome)!!
        assertEquals("향어", c.title)
        assertEquals("namu.wiki", c.domain)
    }

    // 아시아나 유실물 상세: 전화번호 줄("푸동공항(상하이) : +86-…")이 제목으로 잡히던 문제 (2026-10-28 실데이터)
    @Test fun chromeAsiana() {
        val c = run("chrome_asiana", chrome)!!
        assertEquals("기내 유실물 조회", c.title)
        assertEquals("m.flyasiana.com", c.domain)
    }

    // 본문이 아직 안 그려지고 푸터만 보이면 저작권·사업자 줄 대신 도메인
    @Test fun chromeFooterOnly() {
        fun tv(t: String) = Node(t, null, null, "android.widget.TextView", 6)
        val nodes = listOf(
            Node("m.flyasiana.com/C/KR/KO/main", null, "$chrome:id/url_bar", "android.widget.EditText", 8),
            tv("사업자등록번호 : 104-81-17480"),
            tv("서버 위치 : 서울 강서구 오쇠동 아시아나IDT(주) 전산센터"),
            tv("© ASIANA AIRLINES. All rights reserved."),
        )
        assertEquals("m.flyasiana.com", Rules.extract(chrome, nodes, 1L)!!.title)
    }

    // "열기"용 주소: 경로까지만 저장, ?뒤(토큰·추적)와 #위치는 버림. 위키 문서는 그대로
    @Test fun chromeUrlStoredWithoutQuery() {
        fun tv(t: String) = Node(t, null, null, "android.widget.TextView", 6)
        fun bar(u: String) = Node(u, null, "$chrome:id/url_bar", "android.widget.EditText", 8)
        ChromeRule.forget()
        val c = Rules.extract(chrome, listOf(bar("m.flyasiana.com/C/KR/KO/main?token=abc&utm_source=x#top"), tv("© ASIANA AIRLINES.")), 1L)!!
        assertEquals("m.flyasiana.com/C/KR/KO/main", c.url)
        assertEquals("m.flyasiana.com", c.domain)
        assertEquals("m.flyasiana.com", ChromeRule.pageUrl("m.flyasiana.com/"))
        assertEquals("namu.wiki/w/향어", run("chrome_wiki", chrome)!!.url)
    }

    // 민감 앱 화면이면 주소도 버림
    @Test fun sensitiveDropsUrl() {
        val c = Capture("com.kakao.talk", "t", null, null, "a.com", 1L, url = "a.com/x")
        assertNull(com.loopseen.app.collect.SensitiveFilter(com.loopseen.app.collect.Apps.sensitive).apply(c).url)
    }

    // 아래로 스크롤하면 주소창(url_bar)이 숨고 WebView만 남음 (S25 실측) → 방금 본 주소로 이어서 읽음
    @Test fun chromeToolbarHidden() {
        fun tv(t: String) = Node(t, null, null, "android.widget.TextView", 6)
        val web = Node(null, null, null, "android.webkit.WebView", 5)
        val bar = Node("m.flyasiana.com/C/KR/KO/travel/cabin/lost-lookup/detail", null, "$chrome:id/url_bar", "android.widget.EditText", 8)
        val body = listOf(web, tv("기내 유실물 조회"), tv("기내 유실물 조회"), tv("습득좌석"))
        ChromeRule.forget()
        assertNull(Rules.extract(chrome, body, 0L)) // 주소를 본 적 없으면 저장 안 함
        assertEquals("m.flyasiana.com", Rules.extract(chrome, body + bar, 1_000L)!!.domain)
        val hidden = Rules.extract(chrome, body, 60_000L)!!
        assertEquals("m.flyasiana.com", hidden.domain)
        assertEquals("기내 유실물 조회", hidden.title)
        assertNull(Rules.extract(chrome, listOf(tv("탭 3개")), 61_000L)) // WebView 없는 화면(탭 목록 등)
        assertNull(Rules.extract(chrome, body, 1_000L + 11 * 60_000L)) // 10분 지나면 버림
    }

    // 모바일 위키 잉어: 첫 문장은 링크로 조각나서 문단이 아니고, 정보상자의 출처 각주가 요약으로 잡히던 문제 (10-28 실데이터)
    @Test fun chromeWikiCitationNotSummary() {
        fun tv(t: String) = Node(t, null, null, "android.widget.TextView", 6)
        val nodes = listOf(
            Node("ko.wikipedia.org/wiki/잉어", null, "$chrome:id/url_bar", "android.widget.EditText", 8),
            tv("잉어"), tv("IUCN 적색 목록"),
            tv(" 3.1[*Huckstorf, V. (2012). \"Cyprinus rubrofuscus\". IUCN Red List of Threatened Species. Version 2013.2.]"),
            tv("잉어"), tv("(鯉魚, "), tv("학명"), tv(")는 "), tv("잉어과"), tv("에 속하는 민물고기이다."),
            tv(" 길이는 일정하지 않으나 대략 0.5m 정도이다. 몸은 유선형으로 길고 두께가 얇고 폭이 넓다."),
        )
        val c = Rules.extract(chrome, nodes, 1L)!!
        assertEquals("잉어", c.title)
        assertTrue(c.summary!!, c.summary!!.startsWith("길이는 일정하지 않으나"))
        // 붕어: 문단이 링크 뒤 조사로 시작 → 앞 조사만 뗌
        val crucian = listOf(
            Node("ko.wikipedia.org/wiki/붕어", null, "$chrome:id/url_bar", "android.widget.EditText", 8),
            tv("붕어"), tv("한국"),
            tv("의 거의 모든 하천에서 볼 수 있다. 몸은 폭이 넓고 옆으로 납작하며, 커다란 비늘이 기와처럼 배열되어 있다."),
        )
        assertTrue(Rules.extract(chrome, crucian, 3L)!!.summary!!.startsWith("거의 모든 하천에서 볼 수 있다."))
        // 메기: "바위" 링크 뒤 "나 돌 틈에…"
        val catfish = listOf(
            Node("ko.wikipedia.org/wiki/메기", null, "$chrome:id/url_bar", "android.widget.EditText", 8),
            tv("메기"), tv("바위"),
            tv("나 돌 틈에 있지만, 밤에는 먹이를 찾아 활발하게 움직인다. 전체적으로 어두운 갈색에서 검은색 사이를 띄고 있다."),
        )
        assertTrue(Rules.extract(chrome, catfish, 4L)!!.summary!!.startsWith("돌 틈에 있지만"))
        // 나무위키 메기: 링크 뒤 ") 종을 말한다." → 문장부호 뗌
        val namuCatfish = listOf(
            Node("namu.wiki/w/메기", null, "$chrome:id/url_bar", "android.widget.EditText", 8),
            tv("메기"), tv("메기목"),
            tv(") 종을 말한다. 주로 강이나 호수 등의 바닥 근처에서 서식하지만, 일부 종은 바다에서 서식한다."),
        )
        assertTrue(Rules.extract(chrome, namuCatfish, 5L)!!.summary!!.startsWith("종을 말한다."))
        // 각주만 있으면 요약 없음
        assertNull(Rules.extract(chrome, nodes.take(4), 2L)!!.summary)
    }

    // --- 2026-10-28 사이트 종류별 일괄 점검에서 틀린 것들
    // 페이지가 아직 안 그려졌을 때(본문 글자 없음) 도메인만 저장하지 않음
    @Test fun chromeLoadingSkipped() = assertNull(run("chrome_loading", chrome))

    // 404 페이지: 푸터 "등록·발행일자 : 2011년 7월 19일" 같은 메타데이터 대신 안내 문구
    @Test fun chromeHani404() = assertEquals("페이지를 찾을 수 없습니다", run("chrome_hani404", chrome)!!.title)

    // 상품 페이지: "상품명 : 다나와 가격비교"와 "상품명"이 같이 있으면 상품명 (버튼 "가격비교 중지" ×2 아님)
    // 요약은 파워링크 광고 카드("국가대표1등타이어 … 광고 … 한국타이어 수입타이어 전문점…") 안 문장이 아님
    @Test fun chromeDanawa() {
        val c = run("chrome_danawa", chrome)!!
        assertEquals("금호타이어 크루젠 HP91 255/55R18 (지정점유료장착)", c.title)
        assertTrue(c.summary == null || !c.summary!!.contains("한국타이어 수입타이어 전문점"))
        // 푸터 면책 문구도 아님 (실기기: "(주)커넥트웨이브는 상품판매와 직접적인 관련이 없으며…")
        val disclaimer = Node("(주)커넥트웨이브는 상품판매와 직접적인 관련이 없으며, 모든 상거래의 책임은 구매자와 판매자에게 있습니다.",
            null, null, "android.widget.TextView", 6)
        val withFooter = Dumps.load("chrome_danawa", chrome).let { it.dropLast(1) + disclaimer + it.last() }
        val s = Rules.extract(chrome, withFooter, 2L)!!.summary
        assertTrue(s == null || !s.contains("커넥트웨이브"))
    }

    // 링크 카드(광고·관련 글) 안 문장은 요약이 아님 (나무위키 파워링크 "…부천대표 하나렌트카 입니다.", 10-28 실데이터)
    @Test fun chromeAdCardNotSummary() {
        fun tv(t: String, d: Int = 6) = Node(t, null, null, "android.widget.TextView", d)
        val nodes = listOf(
            Node("namu.wiki/w/향어", null, "$chrome:id/url_bar", "android.widget.EditText", 8),
            tv("향어"),
            Node(null, "하나렌트카 광고 https://example.com 고객만족과 안전제일의 20년", null, "android.view.View", 5),
            tv("하나렌트카"), tv("광고"), tv("https://example.com"),
            tv("고객만족과 안전제일의 20년, 정직과 신용, 부천대표 하나렌트카 입니다."),
            tv("이스라엘잉어라고도 불리며, 먹성이 좋아 살이 쉽게 찌는 이스라엘 토종 잉어와 교배해서 만든 품종이다.", 5),
        )
        assertTrue(Rules.extract(chrome, nodes, 1L)!!.summary!!.startsWith("이스라엘잉어라고도"))
    }

    // 깃허브 저장소: 별 개수 "33.3k"(80자 잘린 덤프)나 앱 설치 배너·파일 이름(전체 글자 덤프)이 아니라 저장소 이름
    @Test fun chromeGithub() {
        assertEquals("flutter", run("chrome_github_banner", chrome)!!.title)
    }

    // 질문 제목이 "?"로 끝나 문단처럼 보이고 위에 홍보 문단이 있음 → 주소 슬러그와 단어가 겹치는 줄
    @Test fun chromeStackoverflow() = assertEquals(
        "Why is conditional processing of a sorted array faster than of an unsorted array?",
        run("chrome_stackoverflow", chrome)!!.title,
    )

    // 문서 페이지: 쿠키 안내·AI 번역 안내 문단이 제목 위에 있고, 슬러그 단어(accessibility, service)가
    // 코드 상수 "BIND_ACCESSIBILITY_SERVICE"와 겹침 → "제목"과 "제목 (뷰)" 짝으로 잡음
    @Test fun chromeAndroidDev() = assertEquals("접근성 서비스 만들기", run("chrome_android_dev", chrome)!!.title)

    // 문서 제목이 이동 경로와 본문에 두 번("/ Coroutines", "Coroutines"). 영문 날짜 "01 September 2026"가 아니라 제목
    @Test fun chromeKotlinDocs() {
        assertEquals("Coroutines", run("chrome_kotlin_docs", chrome)!!.title)
        // 스크롤하면 주소 뒤에 "#소제목"이 붙음 → 소제목 "Coroutine context and behavior"가 아니라 그대로 문서 제목
        ChromeRule.forget()
        val scrolled = Dumps.load("chrome_kotlin_docs", chrome).map {
            if (it.shortId == "url_bar") it.copy(text = it.text + "#coroutine-context-and-behavior") else it
        }
        assertEquals("Coroutines", Rules.extract(chrome, scrolled, 1L)!!.title)
    }

    // 페이지가 바뀌었는데 주소창이 아직 이전 주소 (S25 실측: 나무위키 본문이 idomin.com으로 저장됨)
    // → 주소는 같은데 글자가 거의 다 바뀌면 이번엔 건너뜀. 같은 페이지 스크롤은 그대로 저장
    @Test fun chromeStaleUrlSkipped() {
        fun tv(t: String) = Node(t, null, null, "android.widget.TextView", 6)
        fun page(url: String, vararg lines: String) =
            listOf(Node(url, null, "$chrome:id/url_bar", "android.widget.EditText", 8)) + lines.map(::tv)
        ChromeRule.forget()
        val article = page("idomin.com/news/articleView.html?idxno=1", "양산시 중앙동민 화합한마당 행사", "속보", "많이 본 뉴스", "정치", "경제")
        assertEquals("idomin.com", Rules.extract(chrome, article, 0L)!!.domain)
        // 같은 페이지를 조금 내린 화면(글자 대부분 같음)은 저장
        assertEquals("idomin.com", Rules.extract(chrome, article + tv("다음 기사"), 3_000L)!!.domain)
        // 주소는 그대로인데 글자가 다른 페이지 → 건너뜀
        val namu = page("idomin.com/news/articleView.html?idxno=1", "향어", "분류", "향어", "최근 수정 시각", "역사")
        assertNull(Rules.extract(chrome, namu, 6_000L))
        // 주소창이 따라오면 저장
        assertEquals("namu.wiki", Rules.extract(chrome, page("namu.wiki/w/향어", "향어", "분류", "향어", "최근 수정 시각", "역사"), 9_000L)!!.domain)
    }

    // 쿠키 동의 창이 화면을 다 덮으면 저장 안 함 (닫으면 본문이 다시 읽힘)
    @Test fun chromeCookieModalSkipped() = assertNull(run("chrome_cookie_modal", chrome))

    // 섹션(기사 목록) 페이지: 첫 기사 제목·"ADVERTISEMENT"가 아니라 도메인/섹션
    @Test fun chromeSectionPages() {
        assertEquals("theverge.com/tech", run("chrome_verge_section", chrome)!!.title)
        assertEquals("bbc.com/technology", run("chrome_bbc_section", chrome)!!.title)
    }

    // 피드형 홈: 두 벌 그려진 탭("트렌딩·추천·…·이번 주")이나 날짜가 아니라 도메인
    @Test fun chromeVelogHome() = assertEquals("velog.io", run("chrome_velog_home", chrome)!!.title)

    @Test fun chromeSearchSkipped() = assertNull(run("chrome_search", chrome))

    // 11-30 실데이터: 공식 아티스트 채널 영상에서 좋아요 수("3.4천")가 제목, "@핸들 공식 아티스트 채널"이 작성자로 저장됨
    @Test
    fun youtubeCountIsNotTitleAndHandleOnly() {
        fun vg(t: String) = Node(t, t, null, "android.view.ViewGroup", 2)
        val nodes = listOf(
            Node(null, null, "com.google.android.youtube:id/watch_player", "android.view.View", 1),
            vg("둘셋 수능 특집 영상"), vg("2일 전"), vg("3.4천"), vg("@h2h.official 공식 아티스트 채널"),
        )
        val c = Rules.extract(yt, nodes, 0)!!
        assertEquals("둘셋 수능 특집 영상", c.title)
        assertEquals("@h2h.official", c.author)
    }

    // 11-30 실데이터: 게시물 목록의 "@핸들 · 2일 전", 내 페이지의 "채널 보기"가 영상 제목으로 저장됐음 (영상이 아님)
    @Test
    fun youtubePostListAndMyPageAreNotVideos() {
        fun vg(t: String) = Node(t, t, null, "android.view.ViewGroup", 2)
        assertNull(Rules.extract(yt, listOf(vg("@somechannel"), vg("2일 전"), vg("이번 주 영상은 쉬어갑니다 다음 주에 만나요")), 0))
        assertNull(Rules.extract(yt, listOf(vg("@mychannel"), vg("채널 보기"), vg("기록"), vg("나중에 볼 동영상")), 0))
        // 쇼츠(@핸들 다음이 구독·제목)는 그대로 저장
        val c = Rules.extract(yt, listOf(vg("@somechannel"), vg("구독"), vg("고양이가 문 여는 법")), 0)!!
        assertEquals("고양이가 문 여는 법", c.title)
    }

    // 11-29: 주소에 "search"만 들어가도 버려서 /research 문서가 안 남았음
    @Test
    fun chromeSearchOnlyRealSearchPages() {
        assertTrue(ChromeRule.isSearch("www.google.com", "/search?q=x"))
        assertTrue(ChromeRule.isSearch("m.search.naver.com", "/search.naver?query=x"))
        assertTrue(ChromeRule.isSearch("example.com", "/shop/search/"))
        assertTrue(ChromeRule.isSearch("www.youtube.com", "/results?search_query=x"))
        assertTrue(ChromeRule.isSearch("mail.google.com", "/mail/u/0"))
        assertFalse(ChromeRule.isSearch("www.anthropic.com", "/research/some-paper"))
        assertFalse(ChromeRule.isSearch("blog.example.com", "/job-search-tips"))
        assertFalse(ChromeRule.isSearch("developers.google.com", "/machine-learning/guides"))
    }

    // 11-02 검증: 작성 날짜 규칙이 뉴스의 "홍길동 기자"·"입력" 줄을 제목으로 고를 수 있었음
    @Test fun chromeNewsBylineNotTitle() {
        fun tv(t: String) = Node(t, null, null, "android.widget.TextView", 6)
        fun bar(u: String) = Node(u, null, "$chrome:id/url_bar", "android.widget.EditText", 8)
        ChromeRule.forget()
        val byline = listOf(bar("news.example.com/article/12345"), tv("양산시 중앙동민 화합한마당 행사 열려"), tv("홍길동 기자"), tv("2026.11.02 10:30"), tv("본문이 이어집니다"))
        assertEquals("양산시 중앙동민 화합한마당 행사 열려", Rules.extract(chrome, byline, 1L)!!.title)
        ChromeRule.forget()
        val label = listOf(bar("news.example.com/article/12346"), tv("부산 불꽃축제 내일 열린다"), tv("입력"), tv("2026.11.02 10:30"), tv("본문"))
        assertEquals("부산 불꽃축제 내일 열린다", Rules.extract(chrome, label, 1L)!!.title)
    }

    // 게시판 목록은 쿼리(?page=2)가 붙어도 목록, 하이픈 많은 기사 주소("/gallery/2026-best-photos")는 목록 아님
    @Test fun chromeBoardListPaths() {
        assertTrue(ChromeRule.isBoardList("/board/programming?page=2"))
        assertTrue(ChromeRule.isBoardList("/board/programming"))
        assertTrue(!ChromeRule.isBoardList("/board/programming/2942241"))
        assertTrue(!ChromeRule.isBoardList("/gallery/2026-best-photos"))
        assertTrue(!ChromeRule.isBoardList("/lists/best-laptops-for-students"))
    }

    // 디시 (11-02 S25): 목록은 "공지"·"추천"(게시판 글자 반복), 글은 위 광고 문장을 첫 문단으로 봐서 "갤러리 & 통합검색"이 제목이었음
    @Test fun chromeDcinside() {
        assertEquals("m.dcinside.com/board/programming", run("chrome_dc_list", chrome)!!.title)
        assertEquals("ai 이거 진짜 신기한점", run("chrome_dc_post", chrome)!!.title)
    }

    // --- 네이버
    @Test fun naverArticle() {
        val c = run("naver_article", naver)!!
        assertEquals("\"가사도우미 안쓴게 자랑?\"..손태영, 악플에 직접 댓글 '정면 돌파' [SC이슈]", c.title)
        assertTrue(c.summary!!.startsWith("미국에서 6년간 가사도우미 없이"))
    }

    // 긴 기사 제목이 본문에 한 번 더 나오면 요약으로 잡히던 문제 (10-28 실데이터: 요약 = 제목)
    @Test fun naverSummaryNotTitle() {
        val t = "\"다른 주부들도 다 해\"…손태영, '이모님 없이 6년 육아'에 악플 세례→위로 댓글엔 '좋아요'"
        val nodes = listOf(
            Node(t, null, null, "android.webkit.WebView", 5),
            Node(t, null, null, "android.widget.TextView", 8),
            Node("배우 손태영이 혼자 육아하는 일상을 공개한 뒤 일부 네티즌의 부정적 반응을 받았다.", null, null, "android.widget.TextView", 8),
        )
        val c = Rules.extract(naver, nodes, 1L)!!
        assertEquals(t, c.title)
        assertTrue(c.summary!!.startsWith("배우 손태영이"))
    }

    @Test fun naverHomeSkipped() {
        assertNull(run("naver_home", naver))
        assertNull(run("naver_home_news", naver))
    }

    // --- 유튜브
    @Test fun youtubeWatch() {
        val c = run("youtube_watch", yt)!!
        assertEquals("통나무 강아지 | 견종백과 노리치 테리어편", c.title)
        // 작성자는 쇼츠와 같게 @핸들로 통일 (표시 이름 "강형욱의 보듬TV"를 쓰면 같은 채널이 두 이름으로 저장됨:
        // 10-28 실데이터 "하늘음표" vs "@SkyTaste") → 같은 채널 묶기 신호가 깨짐
        assertEquals("@Bodeumofficial", c.author)
        assertEquals("8분 41초 중 0분 1초", c.summary)
    }

    @Test fun youtubeShorts() {
        val c = run("youtube_shorts", yt)!!
        assertEquals("커피 없이 2개 이상 못 먹는 쿠키", c.title)
        assertEquals("@수상한상점88", c.author)

        val c2 = run("youtube_shorts2", yt)!!
        assertEquals("아이폰 듀오를 '저격한' 삼성의 새로운 광고", c2.title)
        assertEquals("@평양-냉면", c2.author)

        // 유튜브 21.43(10-29 업데이트): 제목·채널이 text 없이 desc만 있는 View로 바뀜 → 그 뒤로 쇼츠가 하나도 안 모였음
        val c3 = run("youtube_shorts_v21", yt)!!
        assertEquals("\" 페이커도 빵 터졌다는 그 시절 장면? \"", c3.title)
        assertEquals("@LCK_library", c3.author)
        assertEquals("0분 8초 중 0분 2초", c3.summary)
    }

    @Test fun youtubeSkipped() {
        assertNull(run("youtube_home", yt))
        assertNull(run("youtube_ad", yt))
        assertNull(run("youtube_shorts_ad", yt))
        assertNull(run("youtube_comments", yt))
        // 채널 페이지: "동영상 282개", "구독자 3.38만명 • 동영상 282개"가 제목으로 저장되던 문제 (10-28·30 실데이터)
        assertNull(run("youtube_channel_videos", yt))
        assertNull(run("youtube_channel", yt))
        // 일반 영상 댓글창: 댓글 작성자 @핸들·"좋아요 N개"·안내 문구가 제목/작성자로 잡히던 문제 (2026-10-28 실데이터)
        assertNull(run("youtube_watch_comments", yt))
    }

    // 재생 화면에서 제목 줄이 안 읽히고 통계 줄만 있을 때 "좋아요 369개. 조회수 1.8만회. 1개월 전 더보기"가 제목이 되던 문제
    @Test fun youtubeStatsNotTitle() {
        fun label(t: String) = Node(t, t, null, "android.view.ViewGroup", 12)
        val player = Node(null, "동영상 플레이어", "$yt:id/watch_player", "android.widget.FrameLayout", 4)
        val statsOnly = listOf(player, label("좋아요 369개. 조회수 1.8만회. 1개월 전 더보기"), label("@SkyTaste"))
        assertNull(Rules.extract(yt, statsOnly, 1L))
        val withTitle = listOf(player, label("Avicii - For A Better Day 한글가사"), label("좋아요 369개. 조회수 1.8만회. 1개월 전 더보기"), label("@SkyTaste"))
        val c = Rules.extract(yt, withTitle, 1L)!!
        assertEquals("Avicii - For A Better Day 한글가사", c.title)
        assertEquals("@SkyTaste", c.author)
    }

    // --- 인스타
    @Test fun instaReel() {
        // 같은 덤프에 홈 피드(list)와 릴스가 같이 있음 → 홈 피드를 안 보이게 하면 릴스
        val c = run("insta_home_reel", insta, hide = setOf("list"))!!
        assertEquals("mini.seogo", c.author)
        assertEquals("단가표는 똑같은데, 실제 요금은 도구마다", c.title)
    }

    @Test fun instaFeedPost() {
        val c = run("insta_feed", insta, hide = setOf("clips_viewer_view_pager"))!!
        assertEquals("sksk1sksk0", c.author)
        assertEquals("일 그만두려는 와이프", c.title)
    }

    // 인스타가 캡션 첫 줄을 단어 중간에서 "…"로 자른 채 준다 (10-28 실데이터: "가족간에 돈을 빌") → 반쪽 단어는 버림
    @Test fun instaTruncatedCaption() {
        fun reel(caption: String) = listOf(
            Node("yangachoi_official", "yangachoi_official", "$insta:id/clips_author_username", "android.widget.Button", 10),
            Node(null, caption, null, "android.view.ViewGroup", 12),
            Node(null, "좋아요", "$insta:id/like_button", "android.widget.ImageView", 10),
        )
        assertEquals("가족간에 돈을", Rules.extract(insta, reel("가족간에 돈을 빌…"), 1L)!!.title)
        assertEquals("Thousands of years", Rules.extract(insta, reel("Thousands of years fr…"), 1L)!!.title)
        // 공백 뒤 "…"면 단어가 온전하니 그대로, 안 잘린 캡션도 그대로
        assertEquals("고맙다 정말", Rules.extract(insta, reel("고맙다 정말 …"), 1L)!!.title)
        assertEquals("고맙다", Rules.extract(insta, reel("고맙다"), 1L)!!.title)
        // 줄 끝이 단어 끝일 수도 있음 → 3글자 이상 조각은 남김
        assertEquals("일 그만두려는 와이프", Rules.extract(insta, reel("일 그만두려는 와이프…"), 1L)!!.title)
        // 한 단어뿐이면 자를 데가 없으니 그대로
        assertEquals("디시인사이드좀비고", Rules.extract(insta, reel("디시인사이드좀비고…"), 1L)!!.title)
    }

    // 인스타 453(10-29): 캡션이 사진 아래라 캡션이 보일 땐 그 게시물 헤더가 화면 위로 사라짐.
    // 헤더 기준으로만 찾으면 캡션을 버리고 "작성자 게시물"만 남음 (10-30 피드 6개 전부) → 캡션 첫 단어가 작성자
    @Test fun instaCaptionWithoutHeader() {
        val c = run("insta_feed_v453", insta)!!
        assertEquals("에코시티 34평 7-8억 시대💀☠️", c.title)
        assertEquals("jeonbuk._.e", c.author)
        assertEquals(false, c.provisional)

        // 캡션이 계정 이름으로 시작하지 않을 때(10-30 실기기 광고: 작성자가 "복잡한"으로 저장됨) → 캡션 바로 뒤 버튼이 계정
        fun cap(text: String, button: String) = listOf(
            Node(text, null, null, "android.widget.IgTextLayoutView", 12),
            Node(null, button, null, "android.widget.Button", 14),
        )
        val ad = Rules.extract(insta, cap("복잡한 설계·제조 과제에는 검증된 솔루션이 필요합니다.", "autodesk"), 1L)!!
        assertEquals("autodesk", ad.author)
        assertEquals("복잡한 설계·제조 과제에는 검증된 솔루션이 필요합니다.", ad.title)
    }

    // 공동 게시물 작성자는 첫 계정만 ("liminalsp3ces 외 3명", "anonymous_ikm님과 anonymous_ikmsang님" — 10-28 실데이터)
    // 캡션 자리에 뜨는 버튼 문구("AI로 번역하기", "AI로 생성한 프로필")와 빈 글자("⠀")는 제목이 아님
    @Test fun instaAuthorAndJunkCaptions() {
        fun reel(author: String, caption: String) = listOf(
            Node(author, author, "$insta:id/clips_author_username", "android.widget.Button", 10),
            Node(null, caption, null, "android.view.ViewGroup", 12),
            Node(null, "좋아요", "$insta:id/like_button", "android.widget.ImageView", 10),
        )
        assertEquals("liminalsp3ces", Rules.extract(insta, reel("liminalsp3ces 외 3명", "리미널 스쿨"), 1L)!!.author)
        assertEquals("anonymous_ikm", Rules.extract(insta, reel("anonymous_ikm님과 anonymous_ikmsang님", "짜짠"), 1L)!!.author)
        for (junk in listOf("AI로 번역하기", "AI로 생성한 프로필", "⠀")) {
            val c = Rules.extract(insta, reel("pickit_.official", junk), 1L)!!
            assertEquals("pickit_.official 릴스", c.title)
            assertTrue(c.provisional)
        }
        // 여러 줄 캡션은 한 줄로
        assertEquals("경상도의 옛 이름 경상도의 이름이",
            Rules.extract(insta, reel("jinjuen__", "경상도의 옛 이름\n\n경상도의 이름이"), 1L)!!.title)
    }

    @Test fun instaCommentsSkipped() = assertNull(run("insta_comments", insta))

    // 내 게시물(홍보하기·인사이트 버튼)과 내 프로필("회원님의 프로필")은 저장 안 함 (11-09 실데이터 218행)
    @Test fun instaOwnAccountSkipped() {
        val caption = Node("si2isf 07:20 — rolled out a new path", null, null, "android.widget.IgTextLayoutView", 12)
        assertEquals("07:20 — rolled out a new path", Rules.extract(insta, listOf(caption), 1L)!!.title)
        val boost = Node("게시물 홍보하기", null, "$insta:id/boost_post", "android.widget.TextView", 12)
        assertNull(Rules.extract(insta, listOf(caption, boost), 1L))
        val insights = Node("1천 · 인사이트 보기", null, "$insta:id/inline_insights_text", "android.widget.TextView", 12)
        assertNull(Rules.extract(insta, listOf(insights, caption), 1L))
        val profile = Node(null, "회원님의 프로필. 조회한 스토리", "$insta:id/row_profile_header_imageview", "android.widget.ImageView", 8)
        assertNull(Rules.extract(insta, listOf(profile, caption), 1L))
    }

    // --- 카톡 인앱 브라우저
    private val kakao = "com.kakao.talk"

    @Test fun kakaoBrowser() {
        val c = run("kakao_browser", kakao)!!
        assertEquals("Oldest GUI application that still runs on Windows 11", c.title)
        assertEquals("blog.enlyth.com", c.domain)
        assertTrue(c.summary!!.startsWith("For a while I’ve been wondering"))
    }

    // 모바일 위키백과: 문장 조각("는 여기로 연결됩니다…")이 아니라 반복되는 짧은 문서명
    @Test fun kakaoWiki() {
        val c = run("kakao_wiki", kakao)!!
        assertEquals("멸치과", c.title)
        assertEquals("ko.wikipedia.org", c.domain)

        // 제목 바로 뒤에 요약 문단이 오는 문서
        val c2 = run("kakao_wiki2", kakao)!!
        assertEquals("향어", c2.title)
        assertTrue(c2.summary!!.startsWith("향어(香魚"))
    }

    // 주소창이 없으면(채팅 화면 등) 아무것도 안 만든다
    @Test fun kakaoNonBrowserSkipped() {
        val chat = listOf(
            Node("오늘 3시에 보자", null, null, "android.widget.TextView", 3),
            Node("친구이름", null, "$kakao:id/profile_name", "android.widget.TextView", 3),
        )
        assertNull(Rules.extract(kakao, chat, 1L))
    }

    // 주소창에 입력 중인 검색어는 도메인 모양이 아니라서 버림
    @Test fun kakaoTypingSkipped() {
        val typing = listOf(Node("향어 맛집", null, "$kakao:id/webview_navi_address_bar", "android.widget.EditText", 5))
        assertNull(Rules.extract(kakao, typing, 1L))
    }

    // 주문·결제 페이지는 화면 글자(받는 사람·배송지) 대신 "주문 중: 직전에 본 상품", 인증 페이지는 버림 (11-09 지마켓·토스)
    @Test fun checkoutKeepsProductOnly() {
        fun tv(t: String) = Node(t, null, null, "android.widget.TextView", 6)
        fun bar(u: String) = Node(u, null, "$chrome:id/url_bar", "android.widget.EditText", 8)
        ChromeRule.forget()
        val item = Rules.extract(chrome, listOf(bar("item.gmarket.co.kr/Item?goodscode=1"), tv("평점"),
            tv("갤럭시버즈4프로 오른쪽 이어폰 화이트"), tv("상품번호"), tv("배송안내")), 1_000L)!!
        assertEquals("갤럭시버즈4프로 오른쪽 이어폰 화이트", item.title)
        val pay = Rules.extract(chrome, listOf(bar("checkout.gmarket.co.kr/ko/pc/checkout"), tv("주문결제"),
            tv("박병욱"), tv("서울특별시 성동구 성수이로26길 13 (성수동2가)"), tv("010-1234-5678")), 60_000L)!!
        assertEquals("주문 중: 갤럭시버즈4프로 오른쪽 이어폰 화이트", pay.title)
        assertNull(pay.summary); assertNull(pay.url)
        val done = Rules.extract(chrome, listOf(bar("checkout.gmarket.co.kr/ko/pc/order-complete"), tv("박병욱")), 120_000L)!!
        assertEquals("주문 완료: 갤럭시버즈4프로 오른쪽 이어폰 화이트", done.title)
        assertNull(Rules.extract(chrome, listOf(bar("auth.cert.toss.im/oauth/start"), tv("토스로 인증하기")), 130_000L))
        assertNull(Rules.extract(chrome, listOf(bar("i-auth.gmarket.co.kr/authenticate"), tv("서울특별시 성동구 성수이로26길 13")), 140_000L))
        // 30분 넘게 지나면 상품 이름 없이
        val late = Rules.extract(chrome, listOf(bar("checkout.gmarket.co.kr/ko/pc/checkout"), tv("주문결제")), 60 * 60_000L)!!
        assertEquals("주문 중", late.title)
    }

    @Test fun pagePrivacyKinds() {
        assertEquals(PagePrivacy.Kind.NORMAL, PagePrivacy.kind("en.wikipedia.org", "/wiki/Order_(biology)"))
        assertEquals(PagePrivacy.Kind.NORMAL, PagePrivacy.kind("www.bbc.com", "/news/apple-pay-launch-in-korea-today"))
        assertEquals(PagePrivacy.Kind.AUTH, PagePrivacy.kind("nid.naver.com", "/nidlogin.login"))
        assertEquals(PagePrivacy.Kind.CHECKOUT, PagePrivacy.kind("pay.naver.com", "/o/home"))
        assertEquals(PagePrivacy.Kind.CHECKOUT, PagePrivacy.kind("www.coupang.com", "/vp/cart"))
        assertEquals("gmarket.co.kr", PagePrivacy.site("checkout.gmarket.co.kr"))
        assertTrue(PagePrivacy.looksPersonal("경기도 성남시 분당구 판교역로 235"))
        assertTrue(PagePrivacy.looksPersonal("연락처 010 1234 5678"))
        assertFalse(PagePrivacy.looksPersonal("서울 맛집 10곳"))
    }

    // 주소·전화번호 같은 줄은 일반 페이지에서도 제목·요약 후보가 아님
    @Test fun addressLineNotTitle() {
        fun tv(t: String) = Node(t, null, null, "android.widget.TextView", 6)
        fun bar(u: String) = Node(u, null, "$chrome:id/url_bar", "android.widget.EditText", 8)
        ChromeRule.forget()
        val c = Rules.extract(chrome, listOf(bar("example.com/shop/info"), tv("서울특별시 성동구 성수이로26길 13 (성수동2가)"), tv("성수 카페 영업시간 안내")), 1L)!!
        assertEquals("성수 카페 영업시간 안내", c.title)
    }

    @Test fun kakaoCheckout() {
        val page = listOf(Node("pay.kakao.com", null, "$kakao:id/webview_navi_address_bar", "android.widget.EditText", 5),
            Node("박병욱", null, null, "android.widget.TextView", 8))
        assertEquals("주문 중", Rules.extract(kakao, page, 1L)!!.title)
    }

    // 유튜브 제목의 해시태그·​ 정리 (11-09 실데이터)
    @Test fun youtubeTitleClean() {
        assertEquals("전자레인지는 불도 없이 어떻게 데울까?", YoutubeRule.clean("전자레인지는 불도 없이 어떻게 데울까? #shorts​"))
        assertEquals("또 한번 역대급 연출 뽑은 피디니무", YoutubeRule.clean("또 한번 역대급 연출 뽑은 피디니무 #원이​ #미나미​  #리센느​ #rescene​"))
        assertEquals("씨유, 장점과 단점 그대로 | 입지맵 우수 브랜드", YoutubeRule.clean("씨유, 장점과 단점 그대로 | 입지맵 우수 브랜드 #Shorts​"))
        assertEquals("\"고추장 사 먹으면 바보\"", YoutubeRule.clean("​\"고추장 사 먹으면 바보\"  #수제고추장​ #고추장​"))
        assertEquals("Top #1 song", YoutubeRule.clean("Top #1 song"))
        assertEquals("리센느 rescene", YoutubeRule.clean("#리센느 #rescene"))
    }
}
