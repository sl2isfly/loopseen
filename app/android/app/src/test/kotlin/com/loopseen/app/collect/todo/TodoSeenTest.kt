package com.loopseen.app.collect.todo

import org.junit.Test
import org.junit.Assert.assertEquals

class TodoSeenTest {
    private fun b(vararg t: String) = t.map { Bubble(false, it) }

    @Test fun firstScreenSkipped() {
        assertEquals(emptySet<Int>(), TodoSeen().fresh(b("a", "b")))
    }

    @Test fun newBelowCounted() {
        val s = TodoSeen()
        s.fresh(b("a", "b"))
        assertEquals(setOf(2), s.fresh(b("a", "b", "c")))
    }

    @Test fun sameScreenTwiceOnce() {
        val s = TodoSeen()
        s.fresh(b("a", "b"))
        s.fresh(b("a", "b", "c"))
        assertEquals(emptySet<Int>(), s.fresh(b("a", "b", "c")))
    }

    @Test fun scrollUpIgnored() {
        val s = TodoSeen()
        s.fresh(b("a", "b"))
        assertEquals(emptySet<Int>(), s.fresh(b("old", "a", "b")))
    }

    // 리셋 없이 다른 방으로 가도 겹치는 말풍선이 없으면 새것으로 안 침
    @Test fun otherRoomWithoutResetSkipped() {
        val s = TodoSeen()
        s.fresh(b("a", "b"))
        assertEquals(emptySet<Int>(), s.fresh(b("x", "y")))
        assertEquals(setOf(2), s.fresh(b("x", "y", "z")))
    }
}
