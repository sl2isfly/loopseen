package com.loopseen.app.collect

import android.content.Context
import android.util.Log
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.Worker
import androidx.work.WorkerParameters
import java.util.concurrent.TimeUnit

// 서비스가 꺼지면 서비스 스스로는 아무것도 못 하니까 바깥에서 6시간마다 확인 (재부팅 뒤에도 WorkManager가 다시 예약함).
// 같은 알림은 12시간에 한 번만.
class HealthWorker(ctx: Context, params: WorkerParameters) : Worker(ctx, params) {
    companion object {
        private const val NAME = "collect_health"
        private const val KEY_LAST = "health_off_notified_at"
        private const val QUIET_MS = 12 * 60 * 60_000L

        fun schedule(ctx: Context) {
            val req = PeriodicWorkRequestBuilder<HealthWorker>(6, TimeUnit.HOURS).build()
            WorkManager.getInstance(ctx).enqueueUniquePeriodicWork(NAME, ExistingPeriodicWorkPolicy.KEEP, req)
        }

        // 디버그용: 한 번 바로 점검 (12시간 제한도 무시)
        fun runNow(ctx: Context) {
            ctx.getSharedPreferences("loopseen_prefs", Context.MODE_PRIVATE).edit().remove(KEY_LAST).apply()
            WorkManager.getInstance(ctx).enqueue(OneTimeWorkRequestBuilder<HealthWorker>().build())
        }
    }

    override fun doWork(): Result {
        // 보관 기간(6개월) 지난 기록 지우기: 수집이 켜져 있든 꺼져 있든 돎. 못 지워도(키·DB 오류) 점검은 그대로 하고 다음 주기에 다시
        runCatching { Retention.run(applicationContext) }
            .onFailure { Log.e("Loopseen", "retention failed (${it.javaClass.simpleName})") }
        if (Health.serviceEnabled(applicationContext)) return Result.success()
        val prefs = applicationContext.getSharedPreferences("loopseen_prefs", Context.MODE_PRIVATE)
        val now = System.currentTimeMillis()
        if (now - prefs.getLong(KEY_LAST, 0) < QUIET_MS) return Result.success()
        Health.notifyServiceOff(applicationContext)
        prefs.edit().putLong(KEY_LAST, now).apply()
        return Result.success()
    }
}
