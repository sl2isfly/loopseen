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

    // 문구로 닫기: 그 문구들 중 since 이후 열린(new|seen) 행만
    @Test fun closeByPhrasesWhere() {
        val (where, args) = TodoDbLogic.closeWhere(listOf("우유 사야 함", "휴지 사가야 함"), 500)
        assertEquals("phrase IN (?,?) AND ts >= ? AND state IN ('new','seen')", where)
        assertEquals(listOf("우유 사야 함", "휴지 사가야 함", "500"), args.toList())
        val rows = listOf(
            TodoDbLogic.Row(1, 600, "new", "우유 사야 함"),
            TodoDbLogic.Row(2, 600, "seen", "휴지 사가야 함"),
            TodoDbLogic.Row(3, 600, "new", "과제 내야 함"),
            TodoDbLogic.Row(4, 400, "new", "우유 사야 함"),
            TodoDbLogic.Row(5, 600, "done", "우유 사야 함"),
        )
        assertEquals(listOf(1L, 2L), rows.filter { TodoDbLogic.closes(it, listOf("우유 사야 함", "휴지 사가야 함"), 500) }.map { it.id })
        assertTrue(TodoDbLogic.validCloseState("done"))
        assertTrue(TodoDbLogic.validCloseState("dismissed"))
        assertFalse(TodoDbLogic.validCloseState("new"))
    }

    @Test fun refreshOnlyOpen() {
        assertTrue(TodoDbLogic.refreshOnDuplicate("new"))
        assertTrue(TodoDbLogic.refreshOnDuplicate("seen"))
        assertFalse(TodoDbLogic.refreshOnDuplicate("done"))
        assertFalse(TodoDbLogic.refreshOnDuplicate("dismissed"))
        assertFalse(TodoDbLogic.refreshOnDuplicate(null))
    }
}
