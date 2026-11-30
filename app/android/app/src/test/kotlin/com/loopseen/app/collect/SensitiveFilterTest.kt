package com.loopseen.app.collect

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class SensitiveFilterTest {
    @Test
    fun sensitive() {
        val f = SensitiveFilter(setOf("com.kakao.talk"))
        val c = f.apply(Capture("com.kakao.talk", "대화", "내용", "친구", "a.com", 5))
        assertNull(c.title)
        assertNull(c.summary)
        assertNull(c.author)
        assertNull(c.domain)
        assertEquals("com.kakao.talk", c.pkg)
        assertEquals(5L, c.ts)

        val normal = Capture("com.android.chrome", "t", "s", null, "a.com", 5)
        assertEquals(normal, f.apply(normal))

        // 서비스가 인앱 브라우저 화면이라고 확인한 경우만 글자를 남김
        val page = Capture("com.kakao.talk", "기사 제목", "첫 문단", null, "a.com", 5)
        assertEquals(page, f.apply(page, browserScreen = true))
    }

    private var nextId = 1L
    private fun Deduper.feed(c: Capture): Decision = decide(c).also { d ->
        when (d) {
            Decision.Insert -> saved(c, nextId++)
            is Decision.Update -> saved(c, d.id, replaced = d.id)
            is Decision.Progress -> progressed(d.id, c)
            is Decision.Seen -> seen(d.id, c.ts)
            Decision.Skip -> {}
        }
    }

    @Test
    fun dedupe() {
        val d = Deduper()
        assertEquals(Decision.Insert, d.feed(Capture("p", "t", null, null, null, 1)))
        assertEquals(Decision.Skip, d.feed(Capture("p", "t", "다른 요약", null, null, 2)))
        assertEquals(Decision.Insert, d.feed(Capture("p", "t2", null, null, null, 3)))
        assertEquals(Decision.Insert, d.feed(Capture("q", "t2", null, null, null, 4)))
    }

    // 실기기: 인스타 게시물 → 카톡 → 같은 게시물 (13:32:41 / 13:32:58 / 13:33:11)
    @Test
    fun dedupeAcrossOtherApp() {
        val d = Deduper()
        assertEquals(Decision.Insert, d.feed(Capture("insta", "갑작스럽게", null, "a", null, 0)))
        assertEquals(Decision.Insert, d.feed(Capture("talk", null, null, null, null, 17_000)))
        assertEquals(Decision.Seen(1), d.feed(Capture("insta", "갑작스럽게", null, "a", null, 30_000))) // 새 행은 아님
        // 10분 지나면 다시 본 것으로 저장 (재방문 신호)
        assertEquals(Decision.Insert, d.feed(Capture("insta", "갑작스럽게", null, "a", null, 30_000 + 11 * 60_000)))
    }

    // 실기기(10-28 09:06~09:08): 서비스가 다시 뜨면 메모리가 비어 같은 영상이 3번 저장됨 → 시작할 때 DB 최근 행으로 채움
    @Test
    fun dedupeAfterRestart() {
        val before = Capture("yt", "Never Gonna Give You Up", null, "Rick", null, 0)
        val d = Deduper()
        d.saved(before, 485)
        assertEquals(Decision.Seen(485), d.feed(before.copy(ts = 70_000))) // 새 행은 아님
    }

    @Test
    fun sensitiveRepeatsOnlyWhenAppChanged() {
        val d = Deduper()
        assertEquals(Decision.Insert, d.feed(Capture("talk", null, null, null, null, 0)))
        assertEquals(Decision.Skip, d.feed(Capture("talk", null, null, null, null, 1)))
        assertEquals(Decision.Insert, d.feed(Capture("insta", "t", null, "a", null, 2)))
        assertEquals(Decision.Insert, d.feed(Capture("talk", null, null, null, null, 3)))
    }

    // 실기기: "happygram.kr 게시물"(헤더만 보임) 3초 뒤 같은 작성자 캡션
    @Test
    fun provisionalUpgradedByCaption() {
        val d = Deduper()
        assertEquals(Decision.Insert, d.feed(Capture("insta", "happygram.kr 게시물", null, "happygram.kr", null, 0, provisional = true)))
        assertEquals(Decision.Update(1), d.feed(Capture("insta", "갑작스럽게 유튜브 활동", null, "happygram.kr", null, 3_000)))
        // 캡션을 이미 저장했으면 그 뒤 임시 제목은 버림
        assertEquals(Decision.Skip, d.feed(Capture("insta", "happygram.kr 게시물", null, "happygram.kr", null, 6_000, provisional = true)))
        // 다른 작성자의 임시 제목은 저장
        assertEquals(Decision.Insert, d.feed(Capture("insta", "omeok911 게시물", null, "omeok911", null, 9_000, provisional = true)))
        // 1분 넘게 지난 캡션은 덮어쓰지 않고 새 행
        assertEquals(Decision.Insert, d.feed(Capture("insta", "폭발적인 갸루쨩", null, "omeok911", null, 80_000)))
    }

    // 실기기(11-02): 75초 본 영상이 "0분 5초에서 멈춤"으로 남음. 같은 제목은 10분 안이면 건너뛰어서 진행 시간이 안 바뀌었음
    // → 진행 시간만 30초에 한 번 갱신 (행은 그대로, 다른 요약은 그대로 건너뜀)
    @Test
    fun youtubeProgressUpdated() {
        val d = Deduper()
        val v = Capture("yt", "Flutter State Management", "14분 6초 중 0분 5초", "@fireship", null, 0)
        assertEquals(Decision.Insert, d.feed(v))
        assertEquals(Decision.Skip, d.feed(v.copy(summary = "14분 6초 중 0분 20초", ts = 15_000))) // 30초 안 됨
        assertEquals(Decision.Progress(1), d.feed(v.copy(summary = "14분 6초 중 0분 40초", ts = 35_000)))
        assertEquals(Decision.Skip, d.feed(v.copy(summary = "14분 6초 중 0분 50초", ts = 45_000))) // 마지막 갱신에서 30초 안 됨
        assertEquals(Decision.Progress(1), d.feed(v.copy(summary = "14분 6초 중 1분 15초", ts = 70_000)))
        assertEquals(Decision.Seen(1), d.feed(v.copy(summary = "14분 6초 중 1분 15초", ts = 110_000))) // 같은 진행 시간: 본 시각만
        // 진행 시간 형식이 아닌 요약 변화(크롬 첫 문단 등)는 그대로 건너뜀
        val page = Capture("chrome", "잉어", "잉어는…", null, "ko.wikipedia.org", 0)
        assertEquals(Decision.Insert, d.feed(page))
        assertEquals(Decision.Seen(2), d.feed(page.copy(summary = "다른 문단", ts = 60_000)))
    }
}
