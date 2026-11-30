package com.loopseen.app

import android.Manifest
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import com.loopseen.app.collect.CaptureDb
import com.loopseen.app.collect.DbKey
import com.loopseen.app.collect.CollectorService
import com.loopseen.app.collect.Health
import com.loopseen.app.collect.HealthWorker
import com.loopseen.app.collect.Prefs
import com.loopseen.app.collect.Reminder
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val main = Handler(Looper.getMainLooper())

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        HealthWorker.schedule(this)
        Reminder.schedule(this)
        // 알림 권한은 첫 실행 안내(5단계)에서 이유를 보여 준 뒤 요청 (전엔 여기서 설명 없이 바로 떴음)
        debugHooks(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        debugHooks(intent)
    }

    // 디버그 빌드에서만: adb로 점검을 바로 돌려 알림 확인 (6시간 주기 작업은 강제 실행해도 일정 전엔 안 돎)
    //   adb shell am start -n com.loopseen.app/.MainActivity --ez health_check_now true
    //   adb shell am start -n com.loopseen.app/.MainActivity --es stale_test com.google.android.youtube
    // 암호화된 기록을 PC에서 튜닝·평가하려고 평문 사본을 앱 전용 폴더(cache)에 만듦. 가져간 뒤 바로 지울 것
    //   adb shell am start -n com.loopseen.app/.MainActivity --ez export_db true
    //   adb exec-out run-as com.loopseen.app cat cache/export.db > export.db
    //   adb shell run-as com.loopseen.app rm cache/export.db
    private fun debugHooks(intent: Intent?) {
        if (intent == null || applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE == 0) return
        if (intent.getBooleanExtra("health_check_now", false)) HealthWorker.runNow(this)
        intent.getStringExtra("stale_test")?.let { Health.notifyStale(this, it) }
        //   adb shell am start -n com.loopseen.app/.MainActivity --ez remind_now true
        if (intent.getBooleanExtra("remind_now", false)) Reminder.runNow(this)
        if (intent.getBooleanExtra("export_db", false)) {
            Thread { runCatching { DbKey.exportPlain(this, java.io.File(cacheDir, "export.db")) } }.start()
        }
        // 개인정보가 새어 들어간 행 지우기 (그 벡터·나중에/치움 상태도)
        //   adb shell am start -n com.loopseen.app/.MainActivity --es delete_ids 5450,5451
        intent.getStringExtra("delete_ids")?.let { s ->
            val ids = s.split(',').mapNotNull { it.trim().toLongOrNull() }
            Thread { runCatching { DbKey.deleteRows(this, ids) }.onFailure { android.util.Log.e("DbKey", "deleteRows", it) } }.start()
        }
        // 할 일 한 행을 N시간 전에 말한 열린 할 일로 (전날 할 일이 안 닫히는지 폰 확인용)
        //   adb shell am start -n com.loopseen.app/.MainActivity --es todo_backdate 14:4
        intent.getStringExtra("todo_backdate")?.let { s ->
            val (id, h) = s.split(':').map { it.trim().toLongOrNull() }.let { it.getOrNull(0) to it.getOrNull(1) }
            if (id != null && h != null) Thread {
                runCatching { DbKey.backdateTodo(this, id, h) }.onFailure { android.util.Log.e("DbKey", "backdateTodo", it) }
            }.start()
        }
        // 시연 준비: id N 이상 기록을 M분 앞당김
        //   adb shell am start -n com.loopseen.app/.MainActivity --es shift_captures 14876:30
        intent.getStringExtra("shift_captures")?.let { s ->
            val (id, m) = s.split(':').map { it.trim().toLongOrNull() }.let { it.getOrNull(0) to it.getOrNull(1) }
            if (id != null && m != null) Thread {
                runCatching { DbKey.shiftCaptures(this, id, m) }.onFailure { android.util.Log.e("DbKey", "shiftCaptures", it) }
            }.start()
        }
        // 작업 이름 캐시만 비움 (이름 서버 확인용). 앱을 다시 열면 이름을 새로 받음
        //   adb shell am start -n com.loopseen.app/.MainActivity --ez clear_names true
        if (intent.getBooleanExtra("clear_names", false)) {
            Thread { runCatching { DbKey.clearNames(this) }.onFailure { android.util.Log.e("DbKey", "clearNames", it) } }.start()
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger

        MethodChannel(messenger, "loopseen/control").setMethodCallHandler { call, result ->
            when (call.method) {
                "getEnabledApps" -> result.success(Prefs.enabledApps(this).toList())
                "setEnabledApps" -> {
                    Prefs.setEnabledApps(this, call.argument<List<String>>("apps").orEmpty().toSet())
                    result.success(null)
                }
                "isServiceEnabled" -> result.success(Health.serviceEnabled(this))
                "appIcon" -> result.success(appIcon(call.argument<String>("pkg") ?: "", call.argument<Int>("size") ?: 144))
                "getSensitiveTimes" -> result.success(Prefs.sensitiveTimes(this))
                "getKakaoTodo" -> result.success(Prefs.kakaoTodo(this))
                "getIgTodo" -> result.success(Prefs.igTodo(this))
                "getTodoWho" -> result.success(Prefs.todoWho(this))
                "setTodoWho" -> {
                    Prefs.setTodoWho(this, call.argument<Boolean>("on") ?: false)
                    result.success(null)
                }
                "getTodoLlm" -> result.success(Prefs.todoLlm(this))
                "setTodoLlm" -> {
                    Prefs.setTodoLlm(this, call.argument<Boolean>("on") ?: false,
                        call.argument<String>("url") ?: "", call.argument<String>("token") ?: "")
                    result.success(null)
                }
                "setKakaoTodo" -> {
                    Prefs.setKakaoTodo(this, call.argument<Boolean>("on") ?: false)
                    result.success(null)
                }
                "setIgTodo" -> {
                    Prefs.setIgTodo(this, call.argument<Boolean>("on") ?: false)
                    result.success(null)
                }
                "getRemindDaily" -> result.success(Prefs.remindDaily(this))
                "setRemindDaily" -> {
                    Prefs.setRemindDaily(this, call.argument<Boolean>("on") ?: true)
                    result.success(null)
                }
                "setSensitiveTimes" -> {
                    Prefs.setSensitiveTimes(this, call.argument<Boolean>("on") ?: true)
                    result.success(null)
                }
                "openAppInfo" -> {
                    startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, android.net.Uri.fromParts("package", packageName, null)))
                    result.success(null)
                }
                "notificationsAllowed" -> result.success(androidx.core.app.NotificationManagerCompat.from(this).areNotificationsEnabled())
                "requestNotifications" -> {
                    if (Build.VERSION.SDK_INT >= 33 &&
                        checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
                    ) requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 1)
                    result.success(null)
                }
                "openAccessibilitySettings" -> {
                    startActivity(Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS))
                    result.success(null)
                }
                "dbPath" -> result.success(getDatabasePath(CaptureDb.NAME).absolutePath)
                // 처음 부를 때 평문 DB를 암호화로 옮기므로 메인 스레드 밖에서
                "dbKey" -> Thread {
                    val r = runCatching { DbKey.get(this) }
                    runOnUiThread { r.fold({ result.success(it) }, { result.error("dbKey", it.message, null) }) }
                }.start()
                // 디버그 빌드에서만: files/force_dark 가 있으면 다크로 (폰 설정을 안 바꾸고 다크 화면 확인)
                "forceDark" -> result.success(
                    applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE != 0 && java.io.File(filesDir, "force_dark").exists()
                )
                "openSource" -> result.success(
                    SourceOpener.open(
                        this,
                        call.argument<String>("pkg")!!,
                        call.argument<String>("title")!!,
                        call.argument<String>("author"),
                        call.argument<String>("domain"),
                        call.argument<String>("url"),
                    )
                )
                else -> result.notImplemented()
            }
        }

        EventChannel(messenger, "loopseen/events").setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, sink: EventChannel.EventSink) {
                CollectorService.onInsert = { id -> main.post { sink.success(id) } }
            }

            override fun onCancel(arguments: Any?) {
                CollectorService.onInsert = null
            }
        })
    }

    // 폰에 깔린 그 앱의 아이콘 (홈·기록 줄 앞 칸). 없는 앱이면 null → 화면은 종류 그림으로 대신함
    private fun appIcon(pkg: String, size: Int): ByteArray? = try {
        val px = size.coerceIn(48, 256)
        val d = packageManager.getApplicationIcon(pkg)
        val bmp = android.graphics.Bitmap.createBitmap(px, px, android.graphics.Bitmap.Config.ARGB_8888)
        d.setBounds(0, 0, px, px)
        d.draw(android.graphics.Canvas(bmp))
        java.io.ByteArrayOutputStream().use {
            bmp.compress(android.graphics.Bitmap.CompressFormat.PNG, 100, it)
            it.toByteArray()
        }
    } catch (e: Exception) {
        null
    }
}
