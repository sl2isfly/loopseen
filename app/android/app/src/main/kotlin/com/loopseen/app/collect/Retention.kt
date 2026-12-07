package com.loopseen.app.collect

import android.content.Context
import android.util.Log
import java.util.Calendar

// 보관 기간 (12-07): 6개월이 지난 기록은 사용자가 안 지워도 자동으로 지움.
// 수집 점검(HealthWorker, 6시간마다)이 돌 때 같이 돎 → 앱을 안 열어도, 수집이 켜져 있어도 지워짐.
// 작업으로 묶는 건 최근 14일뿐(Flutter TaskService.window)이라 그 사이 기록은 기록·검색 화면에만 남아 있다가 여기서 사라짐
object Retention {
    const val MONTHS = 6
    private const val TAG = "Loopseen"

    /** 이 시각보다 앞선(작은) 것이 지울 대상: 달력으로 6개월 전 */
    fun cutoff(now: Long): Long =
        Calendar.getInstance().apply { timeInMillis = now; add(Calendar.MONTH, -MONTHS) }.timeInMillis

    /** ts에 남긴 것이 보관 기간을 넘겼는지 (아래 문장들의 `< ?`와 같은 방향) */
    fun expired(ts: Long, now: Long): Boolean = ts < cutoff(now)

    /**
     * 지우는 문장들. 순서대로 돌리고 인자는 모두 cutoff 하나.
     * 기록(captures)과 그 벡터·이어보기 상태, 말해 놓은 일(todos)과 그 벡터, 제목이 열쇠에 적힌 작업 이름 캐시.
     * 쓴 횟수(usage_log)는 종류와 시각뿐이라 둠. 비교는 전부 `< ?`: 뒤집히면 최근 기록이 다 지워지니 테스트로 묶어 둠
     */
    val statements = listOf(
        "DELETE FROM vectors WHERE task <> 'todo' AND capture_id IN (SELECT id FROM captures WHERE ts < ?)",
        "DELETE FROM task_state WHERE capture_id IN (SELECT id FROM captures WHERE ts < ?)",
        "DELETE FROM captures WHERE ts < ?",
        "DELETE FROM vectors WHERE task = 'todo' AND capture_id IN (SELECT id FROM todos WHERE ts < ?)",
        "DELETE FROM todos WHERE ts < ?",
        "DELETE FROM task_names WHERE at < ?",
    )

    /** 보관 기간이 지난 것을 지움. 지운 기록 수 (할 일은 로그에만) */
    fun run(ctx: Context, now: Long = System.currentTimeMillis()): Int {
        val cut = cutoff(now)
        val helper = CaptureDb(ctx)
        try {
            val db = helper.writableDatabase
            fun count(sql: String, vararg args: String) =
                db.rawQuery(sql, arrayOf(*args)).use { if (it.moveToFirst()) it.getInt(0) else 0 }
            val before = count("SELECT COUNT(*) FROM captures")
            val old = count("SELECT COUNT(*) FROM captures WHERE ts < ?", cut.toString())
            val oldTodos = count("SELECT COUNT(*) FROM todos WHERE ts < ?", cut.toString())
            db.beginTransaction()
            try {
                // vectors·task_state·task_names는 Flutter가 만드는 표라 아직 없을 수 있음 → 그 문장만 넘어감
                for (s in statements) {
                    runCatching { db.execSQL(s, arrayOf<Any>(cut)) }
                        .onFailure { Log.d(TAG, "retention: skipped one statement (${it.javaClass.simpleName})") }
                }
                db.setTransactionSuccessful()
            } finally {
                db.endTransaction()
            }
            val after = count("SELECT COUNT(*) FROM captures")
            // 제목은 안 찍음: 개수만
            Log.d(TAG, "retention: captures $before -> $after (old=$old), todos old=$oldTodos, months=$MONTHS")
            return before - after
        } finally {
            helper.close()
        }
    }

    /**
     * 디버그: 실제 기록은 건드리지 않고 지워지는지 폰에서 보려고, 7개월 전 시각의 빈 표시 행 하나를 넣음.
     * 그 뒤 점검을 돌리면(HealthWorker.runNow) 그 행만 지워져야 함 (로그: captures N+1 -> N (old=1))
     */
    fun insertOldMarker(ctx: Context) {
        val ts = Calendar.getInstance().apply { add(Calendar.MONTH, -(MONTHS + 1)) }.timeInMillis
        val helper = CaptureDb(ctx)
        try {
            val id = helper.insert(Capture("debug.retention", null, null, null, null, ts))
            Log.d(TAG, "retention: marker row id=$id inserted")
        } finally {
            helper.close()
        }
    }
}
