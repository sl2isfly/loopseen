package com.loopseen.app.collect

/**
 * 5초 넘게 본 화면만 저장하게 거름(11-25: 1초 넘긴 쇼츠가 기록·검색을 채움).
 * 같은 항목이 이어서 보이는 동안의 시간만 재고, 다른 항목이 끼거나 [maxGapMs] 넘게 안 보이면 새로 잼.
 */
class DwellGate(private val minMs: Long = 5_000L, private val maxGapMs: Long = 30_000L) {
    private var cur: Capture? = null
    private var since = 0L
    private var last = 0L
    private var passed = false

    /** 아직 시간을 못 채운 항목의 앱 (없으면 null) */
    val pendingPkg: String? get() = if (passed) null else cur?.pkg

    /** [now]부터 시간을 채울 때까지 남은 ms */
    fun remaining(now: Long): Long = (minMs - (now - since)).coerceAtLeast(0)

    fun pass(c: Capture): Boolean {
        val p = cur
        if (p == null || c.ts - last > maxGapMs || c.ts < last || !same(p, c)) {
            since = c.ts
            passed = false
        }
        cur = c
        last = c.ts
        if (c.ts - since >= minMs) passed = true
        return passed
    }

    fun reset() {
        cur = null
        passed = false
    }

    private fun same(a: Capture, b: Capture): Boolean {
        if (a.pkg != b.pkg) return false
        val x = a.title ?: return false
        val y = b.title ?: return false
        if (x == y || x.startsWith(y) || y.startsWith(x)) return true // 잘린 캡션·제목
        if (a.url != null && a.url == b.url) return true
        // 임시 제목("X 게시물") → 같은 작성자의 진짜 캡션
        return a.author != null && a.author == b.author && (a.provisional || b.provisional)
    }
}
