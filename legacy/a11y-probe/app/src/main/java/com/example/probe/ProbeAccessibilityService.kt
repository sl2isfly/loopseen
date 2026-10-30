package com.example.probe

import android.accessibilityservice.AccessibilityService
import android.accessibilityservice.AccessibilityServiceInfo
import android.util.Log
import android.view.accessibility.AccessibilityEvent
import android.view.accessibility.AccessibilityNodeInfo

class ProbeAccessibilityService : AccessibilityService() {
    companion object {
        @Volatile var instance: ProbeAccessibilityService? = null
        @Volatile var extraFlags = false
        // 화면에서 직접 추가한 대상 패키지
        @Volatile var userTargets: Set<String> = emptySet()

        // 내용을 덤프하는 기본 대상 (브라우저 + SNS + 미디어)
        val defaultTargets = setOf(
            // 브라우저
            "com.android.chrome", "com.sec.android.app.sbrowser", "com.nhn.android.search",
            "com.naver.whale", "org.mozilla.firefox", "com.microsoft.emmx", "com.brave.browser",
            // 카톡 (인앱 웹뷰 확인용)
            "com.kakao.talk",
            // SNS
            "com.instagram.android", "com.instagram.barcelona", "com.twitter.android",
            "com.facebook.katana", "com.zhiliaoapp.musically", "com.reddit.frontpage",
            // 미디어
            "com.google.android.youtube", "com.netflix.mediaclient", "com.spotify.music",
            "com.nhn.android.webtoon", "com.naver.chzzk", "tv.twitch.android.app"
        )

        // 내용은 물론 패키지 이름도 안 남기는 앱 (잡음 + 민감 가능성)
        private val ignored = setOf(
            "com.android.systemui", "com.sec.android.app.launcher", "com.samsung.android.honeyboard",
            "com.google.android.inputmethod.latin", "com.example.probe", "android"
        )
    }

    private val tag = "A11yProbe"
    private var lastDumpAt = 0L
    private var lastPkgLogged: String? = null

    private fun isTarget(pkg: String) = pkg in defaultTargets || pkg in userTargets

    override fun onServiceConnected() {
        super.onServiceConnected()
        instance = this
        applyFlags(extraFlags)
        Log.d(tag, "service connected (v4)")
    }

    override fun onDestroy() {
        instance = null
        super.onDestroy()
    }

    fun applyFlags(extra: Boolean) {
        extraFlags = extra
        val info = serviceInfo ?: return
        var f = AccessibilityServiceInfo.FLAG_REPORT_VIEW_IDS
        if (extra) {
            f = f or AccessibilityServiceInfo.FLAG_INCLUDE_NOT_IMPORTANT_VIEWS or
                AccessibilityServiceInfo.FLAG_RETRIEVE_INTERACTIVE_WINDOWS
        }
        info.flags = f
        serviceInfo = info
        Log.d(tag, "flags mode=${if (extra) "EXTRA_ON" else "BASIC"}")
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        if (event == null) return
        val type = event.eventType
        if (type != AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED &&
            type != AccessibilityEvent.TYPE_WINDOW_CONTENT_CHANGED) return
        val evPkg = event.packageName?.toString() ?: return
        if (evPkg in ignored) return

        // 대상이 아닌 앱: 내용은 안 읽고, 앱이 바뀔 때 패키지 이름 한 줄만 남긴다
        if (!isTarget(evPkg)) {
            if (type == AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED && evPkg != lastPkgLogged) {
                lastPkgLogged = evPkg
                Log.d(tag, "PKG-ONLY $evPkg")
            }
            return
        }
        lastPkgLogged = evPkg

        val now = System.currentTimeMillis()
        if (now - lastDumpAt < 3000) return
        lastDumpAt = now

        val root = rootInActiveWindow
        if (root == null) { Log.d(tag, "root null evPkg=$evPkg"); return }
        // 이벤트 패키지가 아니라 실제로 읽은 루트의 패키지로 판정 (앱 전환 순간 어긋남 방지)
        val pkg = root.packageName?.toString() ?: evPkg
        if (pkg != evPkg) { Log.d(tag, "SKIP mismatch event=$evPkg root=$pkg"); return }

        Log.d(tag, "=== DUMP pkg=$pkg mode=${if (extraFlags) "EXTRA_ON" else "BASIC"} event=${AccessibilityEvent.eventTypeToString(type)}")
        val counter = IntArray(1)
        dump(root, 0, counter)
        Log.d(tag, "=== END nodes=${counter[0]}")
        if (extraFlags) {
            for (w in windows) {
                val wr = w.root ?: continue
                if (wr.packageName?.toString() != pkg) continue
                val c2 = IntArray(1)
                Log.d(tag, "--- WINDOW id=${w.id} type=${w.type} layer=${w.layer}")
                dump(wr, 0, c2)
                Log.d(tag, "--- END WINDOW nodes=${c2[0]}")
            }
        }
    }

    private fun dump(node: AccessibilityNodeInfo?, depth: Int, counter: IntArray) {
        if (node == null || depth > 16 || counter[0] > 700) return
        counter[0]++
        val text = node.text?.toString()?.take(80)
        val desc = node.contentDescription?.toString()?.take(80)
        val id = node.viewIdResourceName
        val interesting = !text.isNullOrBlank() || !desc.isNullOrBlank() ||
            (id != null && (id.contains("url", true) || id.contains("title", true) || id.contains("location", true)))
        if (interesting) Log.d(tag, "${"  ".repeat(depth)}[${node.className}] id=$id text=$text desc=$desc")
        for (i in 0 until node.childCount) dump(node.getChild(i), depth + 1, counter)
    }

    override fun onInterrupt() {}
}
