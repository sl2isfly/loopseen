package com.loopseen.app.collect

import android.content.Context

// 수집할 앱 목록. 서비스는 Flutter 없이도 읽어야 해서 SharedPreferences에 둔다. 기본은 빈 집합(전부 꺼짐).
object Prefs {
    private const val FILE = "loopseen_prefs"
    private const val KEY = "enabled_apps"
    private const val SENSITIVE_TIMES = "sensitive_times"
    private const val KAKAO_TODO = "kakao_todo"
    private const val IG_TODO = "ig_todo"
    private const val TODO_WHO = "todo_who"

    fun enabledApps(ctx: Context): Set<String> =
        ctx.getSharedPreferences(FILE, Context.MODE_PRIVATE).getStringSet(KEY, emptySet())!!.toSet()

    fun setEnabledApps(ctx: Context, apps: Set<String>) {
        ctx.getSharedPreferences(FILE, Context.MODE_PRIVATE).edit().putStringSet(KEY, apps).apply()
    }

    // 민감 앱(카톡 대화·금융·인증)은 글자 없이 "언제 썼는지"만 남김. 기본 켬(작업 흐름이 끊긴 자리를 알 수 있게), 끄면 아예 안 남김
    fun sensitiveTimes(ctx: Context): Boolean =
        ctx.getSharedPreferences(FILE, Context.MODE_PRIVATE).getBoolean(SENSITIVE_TIMES, true)

    fun setSensitiveTimes(ctx: Context, on: Boolean) {
        ctx.getSharedPreferences(FILE, Context.MODE_PRIVATE).edit().putBoolean(SENSITIVE_TIMES, on).apply()
    }

    // 카톡 대화에서 "해야 할 일"만 뽑기 (기본 꺼짐). 꺼져 있으면 대화 화면 글자를 읽지 않음
    fun kakaoTodo(ctx: Context): Boolean =
        ctx.getSharedPreferences(FILE, Context.MODE_PRIVATE).getBoolean(KAKAO_TODO, false)

    fun setKakaoTodo(ctx: Context, on: Boolean) {
        ctx.getSharedPreferences(FILE, Context.MODE_PRIVATE).edit().putBoolean(KAKAO_TODO, on).apply()
    }

    // 인스타 DM에서 "해야 할 일"만 뽑기 (기본 꺼짐). 꺼져 있으면 DM 화면 트리를 펼치지 않음
    fun igTodo(ctx: Context): Boolean =
        ctx.getSharedPreferences(FILE, Context.MODE_PRIVATE).getBoolean(IG_TODO, false)

    fun setIgTodo(ctx: Context, on: Boolean) {
        ctx.getSharedPreferences(FILE, Context.MODE_PRIVATE).edit().putBoolean(IG_TODO, on).apply()
    }

    // 할 일 옆에 누구와의 대화인지(방·상대 이름)도 남기기 (기본 꺼짐). 이 폰 안에만, 서버·로그엔 안 감
    fun todoWho(ctx: Context): Boolean =
        ctx.getSharedPreferences(FILE, Context.MODE_PRIVATE).getBoolean(TODO_WHO, false)

    fun setTodoWho(ctx: Context, on: Boolean) {
        ctx.getSharedPreferences(FILE, Context.MODE_PRIVATE).edit().putBoolean(TODO_WHO, on).apply()
    }

    // 할 일 후보 말풍선을 중계 서버(Claude)에 한 번 더 물어보기 (기본 꺼짐). 켜면 가명 처리한 말풍선 일부가 서버로 감
    fun todoLlm(ctx: Context): Boolean =
        ctx.getSharedPreferences(FILE, Context.MODE_PRIVATE).getBoolean("kakao_todo_llm", false)

    fun todoRelayUrl(ctx: Context): String =
        ctx.getSharedPreferences(FILE, Context.MODE_PRIVATE).getString("todo_relay_url", "") ?: ""

    fun todoRelayToken(ctx: Context): String =
        ctx.getSharedPreferences(FILE, Context.MODE_PRIVATE).getString("todo_relay_token", "") ?: ""

    fun setTodoLlm(ctx: Context, on: Boolean, url: String, token: String) {
        ctx.getSharedPreferences(FILE, Context.MODE_PRIVATE).edit()
            .putBoolean("kakao_todo_llm", on)
            .putString("todo_relay_url", url)
            .putString("todo_relay_token", token)
            .apply()
    }

    // 하루 한 번 하다 만 일 알림 (기본 켬)
    fun remindDaily(ctx: Context): Boolean =
        ctx.getSharedPreferences(FILE, Context.MODE_PRIVATE).getBoolean("remind_daily", true)

    fun setRemindDaily(ctx: Context, on: Boolean) {
        ctx.getSharedPreferences(FILE, Context.MODE_PRIVATE).edit().putBoolean("remind_daily", on).apply()
    }
}
