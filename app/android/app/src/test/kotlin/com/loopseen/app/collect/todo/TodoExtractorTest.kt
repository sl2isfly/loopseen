package com.loopseen.app.collect.todo

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test

class TodoExtractorTest {
    @Before fun resetModel() { TodoExtractor.classifier = null }

    private fun a(t: String) = Bubble(true, t)
    private fun b(t: String) = Bubble(false, t)
    private fun phrases(vararg bs: Bubble) = TodoExtractor.scan(bs.toList()).hits.map { it.phrase }

    @Test
    fun objectInMine() {
        assertEquals(listOf("도서관 책 반납해야 함"), phrases(a("아 맞다 나 도서관 책 반납해야 되는데")))
    }

    @Test
    fun objectFromOther() {
        val p = phrases(b("장학금 서류 냈어?"), a("아 맞다"), a("까먹었다"))
        assertEquals(1, p.size)
        assertTrue(p[0].contains("장학금 서류"))
        assertTrue(p[0].endsWith("함"))
    }

    @Test
    fun shortReplyTakesOther() {
        val p = phrases(b("카페 예약은 했어?"), a("아직.."))
        assertEquals(1, p.size)
        assertTrue(p[0].contains("카페 예약"))
    }

    @Test
    fun postpone() {
        val p = phrases(a("파일은 내가 이따 보낼게"))
        assertEquals(1, p.size)
        assertTrue(p[0].contains("파일"))
    }

    @Test
    fun questionDropped() {
        assertTrue(phrases(a("이거 언제까지 내야되지"), a("반품신청 먼저 앱에서 해야되는거지?")).isEmpty())
    }

    @Test
    fun cancelDropped() {
        assertTrue(phrases(a("그거 안 해도 된대 작년에 이미 냈다고")).isEmpty())
    }

    @Test
    fun regretDropped() {
        assertTrue(phrases(a("지난주에 했어야 했는데"), a("미리 확인할 걸")).isEmpty())
    }

    @Test
    fun orderToOtherDropped() {
        assertTrue(phrases(a("너 그거 오늘 해야 돼"), a("일요일까지 너 파트 올려줘")).isEmpty())
    }

    @Test
    fun otherTakesIt() {
        assertTrue(phrases(a("아 맞다 케이크도 있어야되는데"), b("그건 내가 사갈게")).isEmpty())
    }

    @Test
    fun resolutionDropped() {
        assertTrue(phrases(a("살빼야지 ㅋㅋ"), a("오늘부터 운동 시작할 거야")).isEmpty())
    }

    @Test
    fun otherSignalIgnored() {
        assertTrue(phrases(b("낼까지 하나 더 해야됨")).isEmpty())
    }

    @Test
    fun retractSameScreen() {
        assertTrue(phrases(a("시간표 확인해야대"), a("지금 볼게"), a("없어!! 토요일 비었다")).isEmpty())
    }

    @Test
    fun flipLastWins() {
        val p = phrases(b("영화 예매했어?"), a("그거 했어!!"), a("어.. 아직 안 했어"))
        assertEquals(1, p.size)
        assertTrue(p[0].contains("영화 예매"))
    }

    @Test
    fun doneAtReported() {
        val s = TodoExtractor.scan(listOf(a("지금 카톡 보냄")))
        assertTrue(s.hits.isEmpty())
        assertEquals(0, s.doneAt)
    }

    @Test
    fun doneAtNullWhenNewHitFollows() {
        val s = TodoExtractor.scan(listOf(a("그거 했어!!"), a("과제 해야 되는데")))
        assertEquals(1, s.hits.size)
        assertNull(s.doneAt)
    }

    @Test
    fun commonCaught() {
        val s = TodoExtractor.scan(listOf(a("이따 자야겠다")))
        assertEquals(1, s.hits.size)
        assertTrue(s.hits[0].common)
    }

    @Test
    fun cutTo20() {
        val p = phrases(a("아 맞다 내일까지 제출해야 하는 보고서 양식이랑 참고문헌 목록 그리고 발표자료 정리해야 되는데"))
        assertEquals(1, p.size)
        assertTrue(p[0].length <= TodoExtractor.PHRASE_MAX)
    }

    @Test
    fun emptyOtherNoObject() {
        assertTrue(phrases(b(""), a("해야하는데")).isEmpty())
    }

    @Test
    fun vocativeNotMust() {
        assertTrue(phrases(a("민수야 대박")).isEmpty())
        assertTrue(phrases(a("친구야 되게 피곤하다")).isEmpty())
        assertEquals(1, phrases(a("내일까지 내야 돼")).size)
        assertEquals(1, phrases(a("가야하는데")).size)
    }

    @Test
    fun questionBeforeLaughDropped() {
        assertTrue(phrases(a("이거 해야돼? ㅋㅋ")).isEmpty())
    }

    @Test
    fun doneOnlyClearsRelatedHits() {
        // 다른 일 얘기인 "그건 다 했음"이 앞의 장학금 할 일을 지우지 않는다
        val p = phrases(b("장학금 서류 냈어?"), a("아 맞다"), a("까먹었다"), b("근데 수강신청은 했음?"), a("그건 다 했음"))
        assertEquals(1, p.size)
        assertTrue(p[0].contains("장학금"))
    }

    @Test
    fun timeWordWithBareHam() {
        val p = phrases(b("너가 만들어서 초대해"), a("넹 이따 함"))
        assertEquals(1, p.size)
        assertTrue(p[0].contains("만들어서"))
        assertTrue(phrases(a("그건 함")).isEmpty())
    }

    @Test
    fun gamyeonDoegetda() {
        assertEquals(1, phrases(a("그럼 수업끝나고 가면 되겠다")).size)
        assertTrue(phrases(a("아 그렇게하면 되겠다")).isEmpty())
    }

    @Test
    fun yajiNeedsTimeWord() {
        assertEquals(1, phrases(a("아 이따 올려야지")).size)
        assertTrue(phrases(a("내가 맡은 건 다 해야지")).isEmpty())
    }

    @Test
    fun negAnswerLimits() {
        assertTrue(phrases(a("아...다음학기는 아직 아님 ㅋㅋ")).isEmpty())
        assertTrue(phrases(a("그날 사촌 결혼식 있다는걸 까먹음ㅠㅠ")).isEmpty())
        assertTrue(phrases(a("까먹을 뻔")).isEmpty())
        assertTrue(phrases(b("밥은"), a("아직")).isEmpty())
    }

    @Test
    fun helpingIsNotTakingOver() {
        assertEquals(1, phrases(a("알겠어 이번주 안에 낼게"), b("이번주 안에 못하면 내가 알려줄게")).size)
    }

    @Test
    fun favorAndLeavingAreNotTasks() {
        assertTrue(phrases(a("사진 많이 찍어줄게")).isEmpty())
        assertTrue(phrases(a("웅 씻고 나갈게")).isEmpty())
        assertEquals(1, phrases(a("파일은 내가 이따 보낼게")).size)
    }

    // S25 실측(11-11): 반납해야 → 상대 ㅇㅋ → "책 반납했어" 가 완료로 안 잡혔음
    @Test
    fun doneAfterOtherReply() {
        val s = TodoExtractor.scan(listOf(a("도서관 책 반납해야 되는데"), b("ㅇㅋ"), a("책 반납했어")))
        assertEquals(2, s.doneAt)
    }

    @Test
    fun doneAlone() {
        assertEquals(0, TodoExtractor.scan(listOf(a("책 반납했어"))).doneAt)
    }

    // S25 폰 확인(11-11): "사야 해/돼요"꼴과 "샀어"를 못 잡았음
    @Test
    fun mustHaeForms() {
        for (t in listOf("우유 사야 돼", "우유 사야 해", "우유 사야해", "우유 사야 돼요", "우유 사야 해요", "우유 사야 되니까"))
            assertEquals(t, 1, TodoExtractor.scan(listOf(a("ㅋㅋ"), a(t))).hits.size)
    }

    @Test
    fun hitAtNewest() {
        val s = TodoExtractor.scan(listOf(a("ㅋㅋ"), a("응"), a("우유 사야 돼")))
        assertEquals(listOf(2), s.hits.map { it.at })
    }

    @Test
    fun boughtIsDone() {
        assertEquals(1, TodoExtractor.scan(listOf(a("우유 사야 돼"), a("우유 샀어"))).doneAt)
        assertEquals(1, TodoExtractor.scan(listOf(a("은행 가야 돼"), a("은행 다녀왔어"))).doneAt)
        assertEquals(null, TodoExtractor.scan(listOf(a("우유 사야 돼"), a("우유 아직 안 샀어"))).doneAt)
    }

    // S25 폰 확인(11-11): "나 샀슨"을 완료로 못 잡았음 → 표준어 아닌 끝말도 받기
    @Test
    fun colloquialDone() {
        for (t in listOf("나 샀슨", "샀삼", "다 했당", "보냈슨", "다 했숨", "했음돠", "우유 샀어용", "사 왔엉", "샀어😊", "쫀득말캉저지방우유로 샀으", "다 했으"))
            assertEquals(t, 1, TodoExtractor.scan(listOf(a("우유 사야 돼"), a(t))).doneAt)
        for (t in listOf("했으면 좋겠다", "걔가 했대", "샀는데 별로", "했다고 하더라", "먹었던 거", "샀으니까 됐지", "했으나 망함"))
            assertNull(t, TodoExtractor.scan(listOf(a("우유 사야 돼"), a(t))).doneAt)
    }

    // 폰 글자가 NFD(자모 분리)거나 보이지 않는 글자가 끼어 있어도 같게
    @Test
    fun normalizedDone() {
        val nfd = java.text.Normalizer.normalize("나 샀슨", java.text.Normalizer.Form.NFD)
        for (t in listOf(nfd, "나 샀​슨", "⁨나 샀슨⁩"))
            assertEquals(1, TodoExtractor.scan(listOf(a("우유 사야 돼"), a(t))).doneAt)
    }

    @Test
    fun colloquialMust() {
        for (t in listOf("우유 사야됨", "우유 사야댐", "우유 사야됌", "우유 사야겟다", "우유 사야 돼여", "우유 사야 해용", "우유 사야 댐"))
            assertEquals(t, 1, TodoExtractor.scan(listOf(a("ㅋㅋ"), a(t))).hits.size)
    }

    // 11-18 폰: "해여해"(해야 해 오타)를 못 받았음
    @Test
    fun haeyeoTypo() {
        for (t in listOf("숙제 진짜 해여해", "숙제 해여돼", "숙제 해여됨", "과제해여함", "빨래도 해아댐", "우유 사여댐", "우유 사아 돼", "우유 사요댐", "우유 사요댬", "우유 사야댬", "숙제 해요 함"))
            assertEquals(t, 1, phrases(a(t)).size)
        for (t in listOf("행사 참여해줘", "여하튼 해여", "해여 뭐", "나 그거 좋아해", "걔 너 싫어해", "이거 사요", "그거 해요"))
            assertEquals(t, 0, phrases(a(t)).size)
    }

    // 11-20: 오타마다 규칙 넣던 것 → 자모 근사(야 자리 ㅏㅕㅛ, 끝말 자모 하나 차이)
    @Test
    fun jamoFuzzy() {
        for (t in listOf("영화 봐야뎀", "숙제 해야 뎀", "택배 가여댐", "약 먹어여됨", "엄마 도와여 함", "이거 줘요 돼"))
            assertEquals(t, 1, phrases(a(t)).size)
        assertEquals(listOf("영화 봐야 함"), phrases(a("영화 봐야뎀")))
        for (t in listOf("오늘 야구 봄", "그거야 다 했지", "피아노 함", "주세요 하고 나왔어", "야채 샀음",
            "팀플에 기여해", "그게 주요하다", "이화여대 감", "해외여행 감", "권한 부여됨", "나 그거 필요해"))
            assertEquals(t, 0, phrases(a(t)).size)
    }

    @Test
    fun haeyeoNoSpaceLong() {
        val p = phrases(a("vr해야할까말까하다가하는척진짜해여해"))
        assertEquals(1, p.size)
        assertTrue(p[0], p[0].length <= TodoExtractor.PHRASE_MAX)
    }

    // 11-18: "우유" / "사여댐"을 따로 보내면 "사야 함"만 남았음 → 바로 앞 내 짧은 명사를 붙임
    @Test
    fun nounBubbleBefore() {
        assertEquals(listOf("우유 사야 함"), phrases(a("우유"), a("사여댐")))
        assertEquals(listOf("우유 사야 함"), phrases(a("우유"), a("사요댐")))
        assertEquals(listOf("우유 사야 함"), phrases(a("우유"), a("사요댬")))
        assertEquals(listOf("우유 사야 함"), phrases(a("우유"), a("사야됨")))
        assertEquals(listOf("숙제 해야 함"), phrases(a("숙제"), a("해야 돼")))
        // 상대 말·채움말·문장·사이에 상대 말이 끼면 안 붙임
        assertEquals(listOf("사야 함"), phrases(b("우유"), a("사야됨")))
        assertEquals(listOf("사야 함"), phrases(a("ㅋㅋㅋ"), a("사야됨")))
        assertEquals(listOf("사야 함"), phrases(a("알겠어"), a("사야됨")))
        assertEquals(listOf("사야 함"), phrases(a("오늘 비 온대"), a("사야됨")))
        assertEquals(listOf("사야 함"), phrases(a("우유"), b("ㅇㅇ"), a("사야됨")))
        // 앞 말풍선에 이미 대상이 있으면 그대로
        assertEquals(listOf("빵 사야 함"), phrases(a("우유"), a("빵 사야됨")))
    }

    // 최종 리뷰 I1: 완료 말이 지운 hit의 문구를 hits와 같은 문구로 알려줌
    @Test
    fun clearedPhrases() {
        val uyu = phrases(a("우유 사야 돼")).single()
        val s = TodoExtractor.scan(listOf(a("과제 내야 돼"), b("ㅇㅋ"), a("우유 사야 돼"), a("우유 샀어")))
        assertEquals(listOf(uyu), s.cleared)
        assertEquals(listOf(3), s.clearedAt)
        assertEquals(listOf("과제 내야 함"), s.hits.map { it.phrase })
    }

    // 최종 리뷰 I2: 상대가 가져간 내 할 일 문구를 알려줌(내 말이 오래된 것이어도)
    @Test
    fun takenPhrases() {
        val tissue = phrases(a("휴지 사가야 돼")).single()
        val s = TodoExtractor.scan(listOf(a("휴지 사가야 돼"), b("내가 사갈게")))
        assertTrue(s.hits.isEmpty())
        assertEquals(listOf(tissue), s.taken)
        assertEquals(listOf(1), s.takenAt)
        // 도와주기는 가져감 아님
        assertTrue(TodoExtractor.scan(listOf(a("휴지 사가야 돼"), b("내가 알려줄게"))).taken.isEmpty())
    }

    // "배추 구매 필요"·"~부탁"처럼 필요·부탁만 말하고 상대가 "알았어"면 상대 일 → 내 할 일 아님(11-23)
    @Test
    fun needAckedByOtherIsNotMine() {
        assertTrue(phrases(a("배추 구매 필요"), b("알았어")).isEmpty())
        assertTrue(phrases(a("배추 필요함"), b("알겠어")).isEmpty())
        assertTrue(phrases(a("배추 구매 부탁"), b("알았어 ㅋㅋ")).isEmpty())
        assertTrue(phrases(a("배추 좀 사와"), b("ㅇㅋ")).isEmpty())
    }

    // "~사와야 돼"에 상대가 "알았어"면 상대한테 시킨 일 → 내 할 일 아님, 상대 가져감으로(11-23 사용자 결정)
    @Test
    fun bringRequestAckedIsTaken() {
        val s = TodoExtractor.scan(listOf(a("우유 사와야 돼"), b("알았어")))
        assertTrue(s.hits.isEmpty())
        assertEquals(1, s.taken.size)
        assertTrue(phrases(a("집 올 때 휴지 사와야 됨"), b("ㅇㅋ")).isEmpty())
        assertTrue(phrases(a("택배 가져와야 해"), b("응 알겠어")).isEmpty())
        // 대답이 없거나 대답이 아니면 그대로 내 할 일
        assertEquals(1, phrases(a("우유 사와야 돼")).size)
        assertEquals(1, phrases(a("우유 사와야 돼"), b("왜?")).size)
        // 내가 한다고 밝힌 말이면 그대로 내 할 일
        assertEquals(1, phrases(a("나 우유 사와야 돼"), b("알았어")).size)
        // "사야 돼"는 내 일 그대로
        assertEquals(1, phrases(a("우유 사야 돼"), b("알았어")).size)
    }

    // 화면 밖으로 넘어간 할 일: 완료 말 낱말이 겹치거나, 낱말 없는 맨 "샀어"류일 때만
    @Test
    fun doneSigCloses() {
        val uyu = phrases(a("우유 사야 돼")).single()
        fun sig(vararg bs: Bubble) = TodoExtractor.scan(bs.toList()).dones.single()
        assertTrue(sig(a("샀으")).closes(uyu))
        assertTrue(sig(a("우유 샀어")).closes(uyu))
        assertTrue(sig(b("우유 샀어?"), a("응 샀어")).closes(uyu))
        assertTrue(!sig(a("과제 냈어")).closes(uyu))
        assertTrue(!sig(a("빵 먹었어")).closes(uyu))
    }
}
