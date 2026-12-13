package com.loopseen.app.collect

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.util.Log
import androidx.core.app.NotificationCompat
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.Worker
import androidx.work.WorkerParameters
import com.loopseen.app.MainActivity
import java.util.Calendar
import java.util.concurrent.TimeUnit

// 하루 한 번 "보다 만 것" 알림 (11-02 검증: 앱이 하다 만 일을 알려 주는 통로가 없어서, 사용자가 룹시를 기억해 열어야만 했음).
// 묶기·임베딩은 Flutter에 있어서 백그라운드에선 못 돌림 → 여기선 단순 규칙으로 하나만 고르고, 누르면 앱 홈(전체 판단)으로 감.
object Reminder {
    private const val TAG = "Loopseen"
    private const val CHANNEL = "reminder"
    private const val ID = 300
    private const val KEY_LAST_TITLE = "reminder_last_title"
    private const val KEY_LAST_AT = "reminder_last_at"
    private const val REPEAT_MS = 7 * 24 * 60 * 60_000L // 같은 제목은 일주일에 한 번만
    private const val HOUR_OF_DAY = 20

    data class Row(val id: Long, val pkg: String, val title: String, val domain: String?, val summary: String?, val ts: Long)
    data class Pick(val title: String, val pkg: String, val last: Long, val visits: Int)

    private val intentApps = setOf("com.android.chrome", "com.nhn.android.search", Apps.KAKAO)
    private const val YOUTUBE = "com.google.android.youtube"
    private val progressRe = Regex("""^(?:(\d+)시간 )?(?:(\d+)분 )?(\d+)초 중 (?:(\d+)시간 )?(?:(\d+)분 )?(\d+)초""")

    /** "14분 6초 중 1분 15초" → (846, 75) 초 */
    internal fun progress(s: String?): Pair<Int, Int>? {
        val m = s?.let { progressRe.find(it) } ?: return null
        fun g(i: Int) = m.groupValues[i].toIntOrNull() ?: 0
        return (g(1) * 3600 + g(2) * 60 + g(3)) to (g(4) * 3600 + g(5) * 60 + g(6))
    }

    // 찾아 들어간 것만: 웹 문서, 2분 넘고 5~90% 본 영상. 쇼츠·인스타 피드·임시 제목·도메인만인 제목은 뺌
    private fun eligible(r: Row): Boolean {
        if (r.title.endsWith(" 게시물") || r.title.endsWith(" 릴스")) return false
        if (r.domain != null && (r.title == r.domain || r.title.startsWith("${r.domain}/"))) return false
        if (r.pkg in intentApps) return true
        if (r.pkg != YOUTUBE) return false
        val (len, at) = progress(r.summary) ?: return false
        return len >= 120 && at >= len * 0.05 && at < len * 0.9
    }

    /**
     * 지난 36시간~1시간 전에 본 것 중, 여러 번 본 것 → 최근 것 순으로 하나. [hidden]: 치움·나중에, [skipTitle]: 최근에 알린 제목.
     * [offTitles]: 작업에서 뺀 제목. 행 번호가 아니라 제목으로 거름 — 같은 제목을 다시 보면 새 행이 생기는데 그 행엔 표시가 없어서,
     * 번호로 거르면 뺀 것이 알림에 다시 나옴(홈은 제목 단위로 빼서 안 보이는데 알림만 뜨는 꼴)
     */
    fun pick(
        rows: List<Row>, now: Long, hidden: Set<Long> = emptySet(), skipTitle: String? = null,
        offTitles: Set<String> = emptySet(),
    ): Pick? {
        val from = now - 36 * 60 * 60_000L
        val until = now - 60 * 60_000L
        return rows.asSequence()
            .filter { it.ts in from..until && it.id !in hidden && it.title != skipTitle && it.title !in offTitles && eligible(it) }
            .groupBy { it.title }
            .map { (title, rs) -> Pick(title, rs.last().pkg, rs.maxOf { it.ts }, rs.size) }
            .sortedWith(compareByDescending<Pick> { it.visits }.thenByDescending { it.last })
            .firstOrNull()
    }

    fun schedule(ctx: Context) {
        val now = Calendar.getInstance()
        val next = (now.clone() as Calendar).apply {
            set(Calendar.HOUR_OF_DAY, HOUR_OF_DAY); set(Calendar.MINUTE, 0); set(Calendar.SECOND, 0)
            if (!after(now)) add(Calendar.DAY_OF_MONTH, 1)
        }
        val req = PeriodicWorkRequestBuilder<ReminderWorker>(24, TimeUnit.HOURS)
            .setInitialDelay(next.timeInMillis - now.timeInMillis, TimeUnit.MILLISECONDS)
            .build()
        WorkManager.getInstance(ctx).enqueueUniquePeriodicWork("reminder", ExistingPeriodicWorkPolicy.KEEP, req)
    }

    // 디버그용: 지금 바로 (일주일 중복 제한 무시)
    fun runNow(ctx: Context) {
        ctx.getSharedPreferences("loopseen_prefs", Context.MODE_PRIVATE).edit().remove(KEY_LAST_TITLE).apply()
        WorkManager.getInstance(ctx).enqueue(OneTimeWorkRequestBuilder<ReminderWorker>().build())
    }

    fun run(ctx: Context) {
        if (!Prefs.remindDaily(ctx)) return
        val prefs = ctx.getSharedPreferences("loopseen_prefs", Context.MODE_PRIVATE)
        val now = System.currentTimeMillis()
        val lastAt = prefs.getLong(KEY_LAST_AT, 0)
        val skip = prefs.getString(KEY_LAST_TITLE, null)?.takeIf { now - lastAt < REPEAT_MS }
        val db = CaptureDb(ctx)
        val p = try {
            pick(db.reminderRows(now - 36 * 60 * 60_000L), now, db.hiddenIds(now), skip, db.detachedTitles())
        } finally {
            db.close()
        }
        if (p == null) {
            Log.d(TAG, "reminder: nothing to show")
            return
        }
        notify(ctx, p, now)
        prefs.edit().putString(KEY_LAST_TITLE, p.title).putLong(KEY_LAST_AT, now).apply()
    }

    private fun notify(ctx: Context, p: Pick, now: Long) {
        val nm = ctx.getSystemService(NotificationManager::class.java)
        nm.createNotificationChannel(NotificationChannel(CHANNEL, "하다 만 일", NotificationManager.IMPORTANCE_DEFAULT))
        if (!nm.areNotificationsEnabled()) {
            Log.w(TAG, "notifications off, reminder skipped")
            return
        }
        val tap = PendingIntent.getActivity(
            ctx, 1, Intent(ctx, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
            PendingIntent.FLAG_IMMUTABLE,
        )
        val day = if (sameDay(p.last, now)) "오늘" else "어제"
        val app = Health.appLabel(p.pkg)
        val text = "‘${p.title.take(60)}’ · $app"
        val n = NotificationCompat.Builder(ctx, CHANNEL)
            .setSmallIcon(android.R.drawable.ic_menu_recent_history)
            .setContentTitle("$day 보다 만 거, 이어볼까요?")
            .setContentText(text)
            .setStyle(NotificationCompat.BigTextStyle().bigText(text))
            .setContentIntent(tap)
            .setAutoCancel(true)
            .build()
        nm.notify(ID, n)
        Log.d(TAG, "reminder notified pkg=${p.pkg}") // 제목은 로그에 안 남김
    }

    private fun sameDay(a: Long, b: Long): Boolean {
        val ca = Calendar.getInstance().apply { timeInMillis = a }
        val cb = Calendar.getInstance().apply { timeInMillis = b }
        return ca.get(Calendar.YEAR) == cb.get(Calendar.YEAR) && ca.get(Calendar.DAY_OF_YEAR) == cb.get(Calendar.DAY_OF_YEAR)
    }
}

class ReminderWorker(ctx: Context, params: WorkerParameters) : Worker(ctx, params) {
    override fun doWork(): Result {
        return try {
            Reminder.run(applicationContext)
            Result.success()
        } catch (e: Exception) {
            Log.w("Loopseen", "reminder failed", e)
            Result.success() // 다음 날 다시
        }
    }
}
