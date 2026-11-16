package com.loopseen.app.collect.todo

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class TodoDbTest {
    private val h = 60L * 60 * 1000

    @Test fun dedup24h() {
        val t0 = 1_000_000_000L
        assertFalse(TodoDbLogic.isDuplicate(null, t0))
        assertTrue(TodoDbLogic.isDuplicate(t0, t0 + 1 * h))
        assertFalse(TodoDbLogic.isDuplicate(t0, t0 + 25 * h))
    }

    @Test fun markRecentDoneOnlyLatest() {
        val rows = listOf(
            TodoDbLogic.Row(1, 100, "new"),
            TodoDbLogic.Row(2, 200, "seen"),
            TodoDbLogic.Row(3, 300, "done"),
            TodoDbLogic.Row(4, 50, "new"),
            TodoDbLogic.Row(5, 400, "dismissed"),
        )
        assertEquals(2L, TodoDbLogic.pickRecentOpen(rows, 60))
        assertEquals(2L, TodoDbLogic.pickRecentOpen(rows, 200))
        assertNull(TodoDbLogic.pickRecentOpen(rows, 250))
    }

    @Test fun refreshOnlyOpen() {
        assertTrue(TodoDbLogic.refreshOnDuplicate("new"))
        assertTrue(TodoDbLogic.refreshOnDuplicate("seen"))
        assertFalse(TodoDbLogic.refreshOnDuplicate("done"))
        assertFalse(TodoDbLogic.refreshOnDuplicate("dismissed"))
        assertFalse(TodoDbLogic.refreshOnDuplicate(null))
    }
}
