package com.loopseen.app.collect

// 켜 둔 앱 화면을 계속 읽는데 저장이 하나도 안 되면 알림 (2026-10-29 유튜브 업데이트로 쇼츠 구조가 바뀌어
// 하루 동안 쇼츠 수집 0건이었는데 아무도 몰랐음). 앱 업데이트로 규칙이 깨졌을 가능성을 알려 주는 용도.
// - 저장 없이 200번 넘게 읽었고(3초 쓰로틀이라 최소 10분) 그 흐름이 10분 이상이면 경보
// - 읽기 사이가 30분 넘게 비면 새로 셈 (하루 1분씩 보는 걸 모아서 울리지 않게)
// - 앱마다 24시간에 한 번만
class StaleWatch(
    private val minReads: Int = 200,
    private val minSpanMs: Long = 10 * 60_000L,
    private val gapMs: Long = 30 * 60_000L,
    private val quietMs: Long = 24 * 60 * 60_000L,
) {
    private class Streak(var start: Long, var last: Long, var reads: Int)

    private val streaks = HashMap<String, Streak>()
    private val lastAlert = HashMap<String, Long>()

    /** 읽을 때마다 호출. 지금 경보를 내야 하면 true (한 번만) */
    fun onRead(pkg: String, ts: Long): Boolean {
        val s = streaks[pkg]?.takeIf { ts - it.last <= gapMs } ?: Streak(ts, ts, 0).also { streaks[pkg] = it }
        s.last = ts
        s.reads++
        if (s.reads < minReads || ts - s.start < minSpanMs) return false
        val prev = lastAlert[pkg]
        if (prev != null && ts - prev < quietMs) return false
        lastAlert[pkg] = ts
        return true
    }

    fun onSaved(pkg: String) {
        streaks.remove(pkg)
    }
}
