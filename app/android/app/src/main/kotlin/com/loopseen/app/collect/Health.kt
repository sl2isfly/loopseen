package com.loopseen.app.collect

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.provider.Settings
import android.util.Log
import androidx.core.app.NotificationCompat
import com.loopseen.app.MainActivity

// 수집이 멈춘 걸 사용자에게 알림. 2026-10-29에 서비스가 꺼진 채 이틀, 쇼츠는 하루 동안 0건이었는데 아무도 몰랐음.
object Health {
    private const val TAG = "Loopseen"
    private const val CHANNEL = "collect_health"
    private const val ID_SERVICE_OFF = 1
    private const val ID_STALE_BASE = 100
    // Flutter supported_apps.dart와 같은 이름
    private val names = mapOf(
        "com.android.chrome" to "Chrome",
        "com.nhn.android.search" to "네이버",
        "com.google.android.youtube" to "유튜브",
        "com.instagram.android" to "인스타그램",
        Apps.KAKAO to "카카오톡",
    )

    fun appLabel(pkg: String) = names[pkg] ?: pkg

    fun serviceEnabled(ctx: Context): Boolean {
        val list = Settings.Secure.getString(ctx.contentResolver, Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES) ?: return false
        return list.split(':').any { it.startsWith("${ctx.packageName}/") && it.endsWith("CollectorService") }
    }

    fun notifyServiceOff(ctx: Context) {
        val open = PendingIntent.getActivity(
            ctx, 0, Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
            PendingIntent.FLAG_IMMUTABLE,
        )
        post(ctx, ID_SERVICE_OFF, "룹시 수집이 꺼져 있어요",
            "재부팅이나 절전 때문에 꺼졌을 수 있어요. 눌러서 접근성 > 설치된 앱 > 룹시 수집을 켜 주세요.", open)
    }

    fun notifyStale(ctx: Context, pkg: String) {
        // 안드로이드 11+는 다른 앱 이름을 조회하려면 <queries> 선언이 필요해서 패키지명이 그대로 나옴 → 지원 앱은 직접 매핑
        val label = names[pkg] ?: pkg
        val open = PendingIntent.getActivity(
            ctx, 0, Intent(ctx, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
            PendingIntent.FLAG_IMMUTABLE,
        )
        post(ctx, ID_STALE_BASE + (pkg.hashCode() and 0xff), "$label 기록이 안 남고 있어요",
            "$label 화면을 계속 봤는데 저장된 게 없어요. 앱 업데이트로 화면이 바뀌었을 수 있어요.", open)
    }

    private fun post(ctx: Context, id: Int, title: String, text: String, tap: PendingIntent) {
        val nm = ctx.getSystemService(NotificationManager::class.java)
        nm.createNotificationChannel(NotificationChannel(CHANNEL, "수집 상태", NotificationManager.IMPORTANCE_DEFAULT))
        if (!nm.areNotificationsEnabled()) {
            Log.w(TAG, "notifications off, skipped: $title")
            return
        }
        val n = NotificationCompat.Builder(ctx, CHANNEL)
            .setSmallIcon(android.R.drawable.stat_notify_error)
            .setContentTitle(title)
            .setContentText(text)
            .setStyle(NotificationCompat.BigTextStyle().bigText(text))
            .setContentIntent(tap)
            .setAutoCancel(true)
            .build()
        nm.notify(id, n)
        Log.d(TAG, "health notified: $title")
    }
}
