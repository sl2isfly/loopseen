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

    // 이어진 말풍선이라서만 지운 할 일: 가장 최근 열린 행에서 3시간 안만 닫음(전날 한 말은 남김)
    @Test fun closeNearKeepsYesterday() {
        val now = 100 * h
        val ph = listOf("빨래 해야 함", "우유 사야 함")
        val rows = listOf(
            TodoDbLogic.Row(1, now - 20 * h, "new", "빨래 해야 함"),
            TodoDbLogic.Row(2, now, "new", "우유 사야 함"),
            TodoDbLogic.Row(3, now - 1 * h, "seen", "빨래 해야 함"),
            TodoDbLogic.Row(4, now, "new", "과제 내야 함"),
        )
        assertEquals(listOf(2L, 3L), TodoDbLogic.closesNear(rows, ph, now - 24 * h, 3 * h))
        // 전날 것만 남아 있으면 그건 닫음
        assertEquals(listOf(1L), TodoDbLogic.closesNear(rows.take(1), ph, now - 24 * h, 3 * h))
        assertEquals(now - 24 * h, TodoDbLogic.nearFloor(null, now - 24 * h, 3 * h))
    }

    @Test fun refreshOnlyOpen() {
        assertTrue(TodoDbLogic.refreshOnDuplicate("new"))
        assertTrue(TodoDbLogic.refreshOnDuplicate("seen"))
        assertFalse(TodoDbLogic.refreshOnDuplicate("done"))
        assertFalse(TodoDbLogic.refreshOnDuplicate("dismissed"))
        assertFalse(TodoDbLogic.refreshOnDuplicate(null))
    }
}
