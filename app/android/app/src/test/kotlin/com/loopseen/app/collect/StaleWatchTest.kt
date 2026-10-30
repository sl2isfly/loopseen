package com.loopseen.app.collect

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class StaleWatchTest {
    private val min = 60_000L

    // 3초마다 읽기만 하고 저장이 없는 상황 (10-29 유튜브 업데이트 뒤 쇼츠)
    private fun StaleWatch.readFor(pkg: String, from: Long, minutes: Int): Boolean {
        var alerted = false
        var t = from
        while (t < from + minutes * min) {
            if (onRead(pkg, t)) alerted = true
            t += 3_000
        }
        return alerted
    }

    @Test fun alertsAfterTenMinutesWithoutSave() {
        val w = StaleWatch()
        assertFalse(w.readFor("yt", 0, 9))
        assertTrue(w.readFor("yt", 9 * min, 3))
    }

    @Test fun saveResetsStreak() {
        val w = StaleWatch()
        w.readFor("yt", 0, 8)
        w.onSaved("yt")
        assertFalse(w.readFor("yt", 8 * min, 8))
    }

    // 하루 1분씩 보는 걸 모아서 경보를 내면 안 됨
    @Test fun longGapResetsStreak() {
        val w = StaleWatch()
        var alerted = false
        for (day in 0 until 20) if (w.readFor("yt", day * 24 * 60 * min, 1)) alerted = true
        assertFalse(alerted)
    }

    @Test fun oncePerDayPerApp() {
        val w = StaleWatch()
        assertTrue(w.readFor("yt", 0, 11))
        assertFalse(w.readFor("yt", 11 * min, 30)) // 같은 날 또 경보 안 함
        assertTrue(w.readFor("insta", 0, 11)) // 다른 앱은 따로
        assertTrue(w.readFor("yt", 25 * 60 * min, 11)) // 하루 지나면 다시
    }

    @Test fun alertIsReportedOnce() {
        val w = StaleWatch()
        var count = 0
        var t = 0L
        while (t < 20 * min) { if (w.onRead("yt", t)) count++; t += 3_000 }
        assertEquals(1, count)
    }
}
