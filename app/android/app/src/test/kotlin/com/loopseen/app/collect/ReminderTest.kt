package com.loopseen.app.collect

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class ReminderTest {
    private val h = 60 * 60_000L
    private val now = 100 * h
    private val chrome = "com.android.chrome"
    private val yt = "com.google.android.youtube"
    private val insta = "com.instagram.android"
    private var id = 1L
    private fun row(pkg: String, title: String, ago: Long, domain: String? = null, summary: String? = null) =
        Reminder.Row(id++, pkg, title, domain, summary, now - ago)

    @Test
    fun picksRevisitedDocOverOneOffAndFeed() {
        val rows = listOf(
            row(chrome, "Fetch data from the internet", 20 * h, "docs.flutter.dev"),
            row(chrome, "Fetch data from the internet", 5 * h, "docs.flutter.dev"),
            row(chrome, "잉어", 3 * h, "ko.wikipedia.org"),
            row(insta, "강아지 산책 릴스 캡션", 2 * h),
        )
        val p = Reminder.pick(rows, now)!!
        assertEquals("Fetch data from the internet", p.title)
        assertEquals(2, p.visits)
    }

    @Test
    fun skipsTitlesTakenOutOfTasksEvenWhenSeenAgain() {
        // 작업에서 뺀 건 옛 행(번호)인데, 같은 제목을 다시 봐서 새 행이 생긴 경우: 제목으로 걸러야 알림에 안 나옴
        val again = row(chrome, "작업에서 뺀 문서", 3 * h, "a.com")
        val other = row(chrome, "그냥 본 문서", 4 * h, "a.com")
        assertEquals("작업에서 뺀 문서", Reminder.pick(listOf(again, other), now)!!.title)
        assertEquals("그냥 본 문서", Reminder.pick(listOf(again, other), now, offTitles = setOf("작업에서 뺀 문서"))!!.title)
        assertNull(Reminder.pick(listOf(again), now, offTitles = setOf("작업에서 뺀 문서")))
    }

    @Test
    fun skipsTooRecentTooOldWeakAndHidden() {
        val recent = row(chrome, "방금 본 문서", 30 * 60_000L, "a.com")
        val old = row(chrome, "이틀 전 문서", 48 * h, "a.com")
        val weak = row(chrome, "velog.io", 3 * h, "velog.io")
        val provisional = row(insta, "someone 게시물", 3 * h)
        val hidden = row(chrome, "치운 문서", 3 * h, "a.com")
        assertNull(Reminder.pick(listOf(recent, old, weak, provisional, hidden), now, hidden = setOf(hidden.id)))
    }

    @Test
    fun videoOnlyWhenPartlyWatched() {
        val barely = row(yt, "열자마자 나간 영상", 3 * h, summary = "14분 6초 중 0분 5초")
        val done = row(yt, "다 본 영상", 3 * h, summary = "10분 0초 중 9분 50초")
        val short = row(yt, "쇼츠", 3 * h, summary = "0분 40초 중 0분 20초")
        assertNull(Reminder.pick(listOf(barely, done, short), now))
        val half = row(yt, "반쯤 본 강의", 4 * h, summary = "1시간 2분 0초 중 20분 0초")
        assertEquals("반쯤 본 강의", Reminder.pick(listOf(barely, done, short, half), now)!!.title)
    }

    @Test
    fun skipsRecentlyNotifiedTitle() {
        val a = row(chrome, "문서 A", 3 * h, "a.com")
        val b = row(chrome, "문서 B", 4 * h, "b.com")
        assertEquals("문서 B", Reminder.pick(listOf(a, b), now, skipTitle = "문서 A")!!.title)
    }

    @Test
    fun parsesProgress() {
        assertEquals(846 to 75, Reminder.progress("14분 6초 중 1분 15초"))
        assertEquals(3720 to 1200, Reminder.progress("1시간 2분 0초 중 20분 0초"))
        assertNull(Reminder.progress("영상 설명"))
    }
}
