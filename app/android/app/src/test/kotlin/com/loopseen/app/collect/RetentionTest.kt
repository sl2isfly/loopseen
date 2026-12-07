package com.loopseen.app.collect

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.Calendar

// 6개월 자동 삭제: 방향이 뒤집히면(`>`) 최근 기록이 전부 지워지는데 SQLCipher는 PC에서 못 돌려서 문장과 기준 시각을 따로 묶어 둠
class RetentionTest {
    private fun at(y: Int, m: Int, d: Int, h: Int = 12) =
        Calendar.getInstance().apply { clear(); set(y, m - 1, d, h, 0, 0) }.timeInMillis

    private val now = at(2026, 12, 7)

    @Test fun cutoffIsSixCalendarMonthsBack() {
        assertEquals(at(2026, 6, 7), Retention.cutoff(now))
        // 달 끝: 8월 31일의 6개월 전은 2월 말일 (없는 날짜로 넘어가지 않음)
        assertEquals(at(2026, 2, 28), Retention.cutoff(at(2026, 8, 31)))
    }

    @Test fun recentRowsAreKept() {
        assertFalse(Retention.expired(now, now))
        assertFalse(Retention.expired(at(2026, 11, 23), now)) // 지금 폰에서 가장 오래된 기록
        assertFalse(Retention.expired(at(2026, 10, 28), now)) // 가장 오래된 백업
        assertFalse(Retention.expired(at(2026, 6, 8), now))
        assertFalse(Retention.expired(Retention.cutoff(now), now)) // 딱 6개월째는 아직 남김
    }

    @Test fun onlyRowsOlderThanSixMonthsExpire() {
        assertTrue(Retention.expired(at(2026, 6, 6), now))
        assertTrue(Retention.expired(at(2026, 5, 7), now))
        assertTrue(Retention.expired(Retention.cutoff(now) - 1, now))
    }

    @Test fun everyStatementDeletesOnlyOlderThanCutoff() {
        for (s in Retention.statements) {
            assertTrue(s, s.startsWith("DELETE FROM "))
            // 인자는 cutoff 하나: 물음표도 하나, 그 앞은 반드시 "< "
            assertEquals(s, 1, s.count { it == '?' })
            assertTrue(s, s.endsWith("ts < ?") || s.endsWith("ts < ?)") || s.endsWith("at < ?"))
            // "<>"(todo 벡터 구분) 말고는 '>'가 없어야 함
            assertFalse(s, s.replace("<>", "").contains('>'))
            assertFalse(s, s.contains("<="))
        }
        assertTrue("DELETE FROM captures WHERE ts < ?" in Retention.statements)
        assertTrue("DELETE FROM todos WHERE ts < ?" in Retention.statements)
    }

    @Test fun childRowsGoBeforeTheirParents() {
        val s = Retention.statements
        val captures = s.indexOf("DELETE FROM captures WHERE ts < ?")
        val todos = s.indexOf("DELETE FROM todos WHERE ts < ?")
        // 벡터·상태는 "오래된 기록의 id"로 찾으니 기록을 먼저 지우면 못 찾음
        assertTrue(s.withIndex().filter { "FROM captures WHERE" in it.value && it.index != captures }.all { it.index < captures })
        assertTrue(s.withIndex().filter { "FROM todos WHERE" in it.value && it.index != todos }.all { it.index < todos })
    }
}
