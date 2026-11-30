package com.loopseen.app.collect

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class DwellGateTest {
    private val g = DwellGate()
    private fun c(title: String, sec: Double, pkg: String = "yt", author: String? = null, prov: Boolean = false, url: String? = null) =
        Capture(pkg, title, null, author, null, (sec * 1000).toLong(), prov, url)

    @Test fun flicksAreDropped() {
        for (i in 0..5) assertFalse(g.pass(c("쇼츠$i", i * 3.0)))
    }

    @Test fun keptAfterFiveSeconds() {
        assertFalse(g.pass(c("a", 0.0)))
        assertEquals("yt", g.pendingPkg)
        assertEquals(2000L, g.remaining(3000))
        assertFalse(g.pass(c("a", 4.9)))
        assertTrue(g.pass(c("a", 5.0)))
        assertNull(g.pendingPkg)
        assertTrue(g.pass(c("a", 8.0)))
    }

    @Test fun otherItemBetweenRestarts() {
        g.pass(c("a", 0.0)); g.pass(c("b", 3.0))
        assertFalse(g.pass(c("a", 6.0)))
        assertTrue(g.pass(c("a", 11.0)))
    }

    @Test fun longGapRestarts() {
        g.pass(c("a", 0.0))
        assertFalse(g.pass(c("a", 31.0)))
    }

    @Test fun otherAppRestarts() {
        g.pass(c("a", 0.0))
        assertFalse(g.pass(c("a", 6.0, pkg = "ig")))
    }

    @Test fun provisionalThenCaptionContinues() {
        g.pass(c("철수 게시물", 0.0, author = "철수", prov = true))
        assertTrue(g.pass(c("오늘 산책", 6.0, author = "철수")))
    }

    @Test fun sameAuthorRealTitlesAreDifferent() {
        g.pass(c("산책", 0.0, author = "철수"))
        assertFalse(g.pass(c("점심", 6.0, author = "철수")))
    }

    @Test fun truncatedTitleAndSameUrlContinue() {
        g.pass(c("긴 제목이", 0.0))
        assertTrue(g.pass(c("긴 제목이 더 있음", 6.0)))
        val h = DwellGate()
        h.pass(c("x", 0.0, url = "a.com/1"))
        assertTrue(h.pass(c("y", 6.0, url = "a.com/1")))
    }

    @Test fun resetRestarts() {
        g.pass(c("a", 0.0)); g.reset()
        assertNull(g.pendingPkg)
        assertFalse(g.pass(c("a", 6.0)))
    }
}
