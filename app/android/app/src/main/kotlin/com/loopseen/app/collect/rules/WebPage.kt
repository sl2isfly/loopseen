package com.loopseen.app.collect.rules

import com.loopseen.app.collect.Node

// 웹 페이지 접근성 트리에서 제목·첫 문단을 고르는 공통 휴리스틱 (Chrome, 네이버 인앱 브라우저).
internal object WebPage {
    private const val PARAGRAPH_MIN = 40
    private val junkRe = Regex("""기자|입력|수정|저작권|무단|바로가기|건너뛰기|^skip to|^\d{4}[.\-/]""", RegexOption.IGNORE_CASE)
    // 쿠키·동의 안내: 제목도 문단도 아님 (developer.android.com 쿠키 문단, kotlinlang 쿠키 창)
    // 푸터 면책 문구: 문단처럼 길고 "다."로 끝남 (다나와 "(주)커넥트웨이브는 상품판매와 직접적인 관련이 없으며…")
    private val disclaimerRe = Regex("""관련이 없으며|책임은|책임을 지지|면책|disclaimer""", RegexOption.IGNORE_CASE)
    private val cookieRe = Regex("""cookie|쿠키|consent""", RegexOption.IGNORE_CASE)
    // 푸터·연락처 줄 (아시아나: "푸동공항(상하이) : +86-21-6833-9600", "© … All rights reserved.")
    private val footerRe = Regex(
        """©|all rights reserved|copyright|사업자|통신판매|대표이사|고객센터|서버 위치|""" +
            """\+?\d{2,4}[-.\s]\d{3,4}[-.\s]\d{4}|\S+@\S+\.[a-z]{2,}""",
        RegexOption.IGNORE_CASE,
    )
    // 문단: 충분히 길고 문장으로 끝남 (긴 기사 제목이 문단으로 잡히지 않게)
    private val sentenceEndRe = Regex("""(다|요|[.!?])["'”’)\]]*$""")

    // 출처 각주: 위키 정보상자 " 3.1[*Huckstorf, V. (2012). "Cyprinus …"". 길고 마침표로 끝나서 문단처럼 보임 (10-28 실데이터)
    private val citationRe = Regex("""\[\*|\(\d{4}[a-z]?\)\.\s*["“]""")

    private fun isParagraph(t: String) =
        t.length >= PARAGRAPH_MIN && sentenceEndRe.containsMatchIn(t) && !citationRe.containsMatchIn(t) &&
            !cookieRe.containsMatchIn(t) && !footerRe.containsMatchIn(t) && !disclaimerRe.containsMatchIn(t) &&
            !PagePrivacy.looksPersonal(t)

    private fun isTextView(n: Node) = n.cls?.endsWith("TextView") == true

    // inCard: 글자가 다른 링크(카드) 안 — 광고·관련 글 카드. 본문 문단은 링크 안에 거의 안 들어감
    private class Line(val raw: String, val link: Boolean, val inCard: Boolean) {
        val text = raw.trim()
    }

    // 링크는 View/Button의 desc와 그 안 TextView의 text가 같다 → 메뉴·관련기사 링크를 제목 후보에서 뺀다.
    // 글자가 아니라 노드 단위로 판정: 이동 경로 링크 "Coroutines"와 같은 글자의 본문 제목은 살림 (kotlinlang).
    // 링크 안에 span 같은 빈 노드가 낄 수 있어서 가까운 조상 3단계까지 봄
    private fun lines(nodes: List<Node>): List<Line> {
        val out = ArrayList<Line>()
        val ancestors = ArrayList<Node>()
        for (n in nodes) {
            while (ancestors.isNotEmpty() && ancestors.last().depth >= n.depth) ancestors.removeAt(ancestors.lastIndex)
            if (isTextView(n) && n.text != null) {
                val t = n.text.trim()
                val near = ancestors.takeLast(3).filter { it.text == null && it.desc != null }
                out += Line(n.text, near.any { it.desc!!.trim() == t }, near.isNotEmpty())
            }
            ancestors += n
        }
        return out
    }

    // 링크가 문장 중간에 끼면 문장이 TextView 여러 개로 쪼개진다 ("멸치" + "는 여기로 연결됩니다…").
    // 공백이나 조사로 시작하는 조각, 문장으로 끝나는 줄은 제목 후보가 아님.
    // 마침표·쉼표로 시작하는 조각도 (kotlinlang 쿠키 창 ". JetBrains may use ")
    private val fragmentRe = Regex("""^(\s|[.,;:)\]]|[은는이가을를의에와과도로만]\s)""")
    private val sentenceRe = Regex("""(다|요|니다)[.!]["'”’)\]]*$""")

    private fun plainTexts(nodes: List<Node>): List<String> = lines(nodes).filter { !it.link }.map { it.raw }

    // 제목이 아닌 짧은 줄 (10-28 사이트 일괄 점검): "등록·발행일자 : 2011년 7월 19일" 같은 "라벨 : 값" 메타데이터,
    // 날짜("2026년 10월 15일"), 상대 시간("7 months ago", "2일 전"), 숫자뿐인 줄("33.3k")
    // 광고 라벨·앱 설치 배너 ("ADVERTISEMENT", "Install GitHub Mobile for Android")도 같이
    private val metaRe = Regex(
        """^[^:]{1,12}\s:\s|^\d{4}년 \d{1,2}월|^\d+\s*(초|분|시간|일|주|개월|년)\s*전$|""" +
            """^\d+\s+(seconds?|minutes?|hours?|days?|weeks?|months?|years?)\s+ago$|^[\d\s.,:/()%+\-kKmM]+$|""" +
            """^(yesterday|today|last (week|month|year)|어제|오늘|그제|지난주|지난달|작년)$|""" +
            """^\d{1,2} (jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)[a-z]*\.? \d{4}$|""" +
            """^(jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)[a-z]*\.? \d{1,2},? \d{4}$|^last (modified|updated)""" + "|" +
            """^(advertisement|ad|ads|sponsored|광고|스폰서)$|^install .*(app|android|ios)|open in app|앱(으로| 설치| 다운로드)""",
        RegexOption.IGNORE_CASE,
    )
    // 쇼핑몰 상품 페이지의 탭·라벨 (지마켓 "평점"·"배송안내"·"상품번호"가 제목으로 저장됨, 11-09)
    private val shopLabelRe = Regex(
        """^(평점|별점|리뷰|상품평|배송안내|배송정보|배송비|상품번호|상품정보|상품상세|상세정보|문의|상품문의|Q&A|교환/반품|반품/교환|판매자정보|구매하기|바로구매|장바구니|쿠폰받기|스킵 네비게이션|네비게이션 건너뛰기)$""",
        RegexOption.IGNORE_CASE,
    )
    private val wordRe = Regex("""[A-Za-z0-9가-힣]+""")
    // 뉴스의 "입력"·"기사입력"·"수정" 같은 날짜 라벨도 (11-02 검증)
    private val dateLabelRe = Regex("""(일자|일시|날짜|작성일|등록일|수정일|시각|입력|수정|승인|송고|업데이트|작성|date|time|posted|updated)\s*:?$""", RegexOption.IGNORE_CASE)
    // 날짜 위 기자 이름 줄 ("홍길동 기자", "by Jane Doe")은 건너뛰고 그 위를 봄
    private val bylineRe = Regex("""(기자|특파원|에디터|리포터|객원기자)(\s*\S+@\S+)?$|^by\s""", RegexOption.IGNORE_CASE)
    private val postDateRe =Regex("""^\d{4}[.\-/]\s?\d{1,2}[.\-/]\s?\d{1,2}\.?\s+\d{1,2}:\d{2}""")

    // 주소 슬러그 단어 ("…/why-is-conditional-processing-of-a-sorted-array…"). 숫자·짧은 단어는 뺌
    private fun slugWords(path: String?): Set<String> =
        path?.let { p -> wordRe.findAll(p.substringBefore('?')).map { it.value.lowercase() }
            .filter { it.length >= 3 && !it.all(Char::isDigit) }.toSet() } ?: emptySet()
    // 문서 제목이 "제목 : 사이트명" 형태로 한 번 더 나옴 (다나와 "상품명 : 다나와 가격비교")
    // "제목 (뷰)"처럼 다른 판으로 가는 링크도 같은 짝 (developer.android.com)
    private val siteSuffixSeps = listOf(" : ", " - ", " | ", " – ", " — ")
    // 괄호 짝은 짧은 말엔 안 씀: "멸치" + "멸치 (동음이의)" 같은 동음이의 링크 (카톡 위키 멸치과)
    private const val PAREN_ECHO_MIN = 6
    private const val ECHO_SCAN = 80

    private fun isCandidate(t: String) =
        !sentenceRe.containsMatchIn(t) && !junkRe.containsMatchIn(t) && !footerRe.containsMatchIn(t) && !metaRe.containsMatchIn(t) && !cookieRe.containsMatchIn(t) &&
            !PagePrivacy.looksPersonal(t) && !shopLabelRe.containsMatchIn(t)

    /**
     * 첫 문단 앞에 나온 줄(첫 문단이 없으면 전체)이 후보. 푸터·연락처·메타데이터·광고·문장 조각은 뺀다.
     * 0) 주소 슬러그와 단어가 절반 이상(2개 이상) 겹치는 문장 (페이지 어디든). 스택오버플로처럼 제목 위에 홍보 문단이 있어도 잡힘.
     *    띄어쓰기 없는 코드 상수("BIND_ACCESSIBILITY_SERVICE")는 제외
     * 1) 다른 줄이 "이 줄 : 사이트명", "이 줄 (뷰)"면 이 줄 (다나와, developer.android.com). 페이지 앞부분 어디든
     * 2) 페이지에 두 번 이상 나온 줄 중 가장 먼저 나온 것 (상단 바 제목 + 본문 제목: 아시아나 "기내 유실물 조회" ×3,
     *    모바일 위키 "향어"). 앞뒤 줄이 둘 다 반복되면 두 벌 그린 탭·메뉴라서 제외 (velog 홈).
     *    가장 긴 것을 고르면 깃허브 파일 목록의 파일 이름이 잡힘
     * 3) 없으면 가장 긴 줄 (8자 이상)
     */
    fun title(nodes: List<Node>, path: String? = null): String? {
        // 옆 줄 검사는 링크 글자까지 포함한 화면 순서로 (velog 탭은 링크라 후보에선 빠지지만 이웃으로는 보여야 함)
        val lines = lines(nodes)
        val texts = lines.map { it.text }
        // 링크 카드 안 문장은 첫 문단 아님 (디시 글 위 광고 "…완벽한 청소 보장!" 때문에 제목이 후보에서 잘렸음)
        val firstPara = lines.indexOfFirst { !it.inCard && isParagraph(it.text) }
        val headIdx = (if (firstPara >= 0) 0 until firstPara else texts.indices)
            .filter {
                !lines[it].link && !fragmentRe.containsMatchIn(lines[it].raw) &&
                    isCandidate(texts[it]) && texts[it].length in 2..TITLE_MAX
            }
        val head = headIdx.map { texts[it] }

        // 슬러그 규칙은 링크 글자도 후보 (스택오버플로 질문 제목은 자기 자신을 가리키는 링크)
        val slug = slugWords(path)
        if (slug.size >= 2) {
            val need = maxOf(2, (slug.size + 1) / 2)
            texts.filter { it.length in 8..TITLE_MAX && it.contains(' ') && isCandidate(it) }
                .map { t -> t to wordRe.findAll(t).map { it.value.lowercase() }.filter { it in slug }.toSet().size }
                .filter { it.second >= need }
                .maxByOrNull { it.second }?.let { return it.first }
        }
        // 경로 한 마디와 똑같은 줄, 링크 포함 (깃허브 "/flutter/flutter" → 저장소 이름 링크 "flutter")
        val segments = path?.substringBefore('?')?.split('/')?.filter { it.length >= 3 }?.map { it.lowercase() }?.toSet().orEmpty()
        texts.firstOrNull { it.lowercase() in segments && isCandidate(it) }?.let { return it }

        val early = texts.take(ECHO_SCAN)
        early.filter { h ->
            h.length in 2..TITLE_MAX && isCandidate(h) && early.any { t ->
                siteSuffixSeps.any { t.startsWith(h + it) } || (h.length >= PAREN_ECHO_MIN && t.startsWith("$h ("))
            }
        }
            .maxByOrNull { it.length }?.let { return it }

        // 게시판 글: 제목 바로 아래 작성 날짜·시각 줄 ("2026.11.02 10:30", 작성자는 Button이라 줄에 안 들어옴).
        // 아래 관련 글 목록의 "추천"·"이미지"가 반복 줄로 잡히던 디시 글. 목록 행은 시각만("10:44")이라 안 걸림
        val dateAt = texts.indexOfFirst { postDateRe.containsMatchIn(it) }
        // 바로 위가 "등록일자" 같은 라벨이면 표(라벨/값)라서 안 씀 (아시아나 유실물 상세)
        if (dateAt > 0 && !dateLabelRe.containsMatchIn(texts[dateAt - 1])) (dateAt - 1 downTo maxOf(0, dateAt - 3))
            .filter { !bylineRe.containsMatchIn(texts[it]) }.take(2)
            .firstOrNull { it in headIdx && !lines[it].inCard }?.let { return texts[it] }

        val counts = texts.groupingBy { it }.eachCount()
        fun repeated(t: String?) = t != null && (counts[t] ?: 0) >= 2
        // 글자 없는 줄("/", 아이콘 문자)은 건너뛰고 본 이웃 (kotlinlang 이동 경로 "/ Coroutines")
        fun neighbor(i: Int, step: Int): String? {
            var j = i + step
            while (j in texts.indices && (texts[j] == texts[i] || texts[j].none(Char::isLetter))) j += step
            return texts.getOrNull(j)
        }
        headIdx.filter { repeated(texts[it]) && !(repeated(neighbor(it, -1)) && repeated(neighbor(it, 1))) }
            .firstOrNull()?.let { return texts[it] }

        return head.filter { it.length >= 8 }.maxByOrNull { it.length }
    }

    /** 글자가 거의 없으면 아직 그리는 중 (도메인만 저장되는 걸 막음) */
    fun isLoading(nodes: List<Node>) = plainTexts(nodes).none { it.isNotBlank() }

    /** 쿠키·동의 안내가 보이는지 (제목을 못 찾았을 때 도메인만 저장하지 않고 넘김: kotlinlang 쿠키 창) */
    fun hasCookieNotice(nodes: List<Node>) = nodes.any { n -> (n.text ?: n.desc)?.let(cookieRe::containsMatchIn) == true }

    /**
     * 제목이 나온 자리 다음의 첫 문단 (위쪽 홍보 문단 건너뜀: 스택오버플로 "Communities for…").
     * 링크 카드 안 문장은 건너뜀 (다나와·나무위키 파워링크 광고 "…부천대표 하나렌트카 입니다.").
     * 제목 자체는 건너뜀 (네이버: 긴 기사 제목이 본문에 다시 나오면 문단처럼 보임). 제목이 화면에 없으면 처음부터.
     */
    fun firstParagraph(nodes: List<Node>, title: String? = null): String? {
        val lines = lines(nodes)
        val t = title?.trim()
        // 제목 위치는 링크 글자까지 포함해서 찾음 (스택오버플로 제목은 링크)
        val from = lines.indexOfFirst { it.text == t }.coerceAtLeast(0)
        fun pick(list: List<Line>) = list.firstOrNull { !it.link && !it.inCard && isParagraph(it.text) && it.text != t }?.text
        return (pick(lines.drop(from)) ?: pick(lines))
            ?.replaceFirst(leadingPunctRe, "")
            ?.replaceFirst(particleStartRe, "")
            ?.cut(SUMMARY_MAX)
    }

    // 링크 바로 뒤 문단은 조사로 시작한다 ("의 거의 모든 하천에서…" 위키 붕어, "이 미국에서 6년간…" 네이버 기사).
    // 첫 문장에 핵심이 있는 경우가 많아서(기사) 문장은 살리고 앞 조사만 뗀다.
    // 링크 뒤 조각이 문장부호로 시작하기도 함 (") 종을 말한다.", ": Develop with…")
    private val leadingPunctRe = Regex("""^[)\]}:;,.·\s]+""")
    private val particleStartRe = Regex("""^([은는이가을를의에와과도로만나]|에서|으로|에게|까지|부터|처럼|보다)\s+""")
}
