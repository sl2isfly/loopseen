package com.loopseen.app.collect

import android.accessibilityservice.AccessibilityService
import android.content.SharedPreferences
import android.os.Handler
import android.os.Looper
import android.util.Log
import android.view.accessibility.AccessibilityEvent
import android.view.accessibility.AccessibilityNodeInfo
import com.loopseen.app.collect.rules.KakaoBrowserRule
import com.loopseen.app.collect.rules.Rules
import com.loopseen.app.collect.rules.InstagramTodoRule
import com.loopseen.app.collect.todo.TodoClassifier
import com.loopseen.app.collect.todo.TodoExtractor
import com.loopseen.app.collect.todo.TodoJudge
import com.loopseen.app.collect.todo.TodoLlm
import com.loopseen.app.collect.todo.TodoPipeline
import com.loopseen.app.collect.todo.TodoSink
import java.io.File

// legacy/a11y-probe의 ProbeAccessibilityService(v4) 흐름 기반. 덤프 로그 대신 추출 → 필터 → 저장.
class CollectorService : AccessibilityService() {
    companion object {
        @Volatile var instance: CollectorService? = null
        // 저장 후 새 행 id 알림 (Flutter 화면이 열려 있을 때만 연결됨)
        @Volatile var onInsert: ((Long) -> Unit)? = null
        private const val TAG = "Loopseen"
        private const val DUMP_TAG = "LoopseenDump"
        private const val THROTTLE_MS = 3000L
        private const val CHROME = "com.android.chrome"
        private const val INSTAGRAM = "com.instagram.android"
        private const val MODEL_ON = true
        private const val MODEL_ASSET = "todo_clf.bin"
    }

    // 분류 모델은 수집기 시작당 한 번만 시도(처음 대화를 읽을 때)
    private var modelTried = false

    private fun loadModel() {
        modelTried = true
        if (!MODEL_ON) { TodoExtractor.classifier = null; return }
        var bytes: ByteArray? = null
        try {
            bytes = assets.open(MODEL_ASSET).use { it.readBytes() }
            val c = TodoClassifier.load((bytes ?: throw java.io.FileNotFoundException()).inputStream())
            TodoExtractor.classifier = c
            Log.d(TAG, "todo model ok buckets=${c.buckets} v=${c.version}")
        } catch (e: Exception) {
            TodoExtractor.classifier = null
            Log.w(TAG, "todo model failed ${e.javaClass.simpleName} size=${bytes?.size ?: -1}")
        } catch (e: OutOfMemoryError) {
            TodoExtractor.classifier = null
            Log.w(TAG, "todo model failed ${e.javaClass.simpleName} size=${bytes?.size ?: -1}")
        }
    }

    // 키를 못 받으면(키스토어 일시 오류 등) 서비스를 죽이지 않고 비워 두고 1분 뒤 다시 엶.
    // 전엔 생성자 예외로 프로세스가 죽었고, 반복되면 시스템이 접근성 서비스를 꺼 버릴 수 있었음
    private var db: CaptureDb? = null
    private var dbRetryAt = 0L
    private val filter = SensitiveFilter(Apps.sensitive)
    private val deduper = Deduper()
    private val gate = DwellGate()
    private val recheck = Runnable { recheckDwell() }
    private var recheckTries = 0
    private val stale = StaleWatch()
    private var enabled: Set<String> = emptySet()
    private var sensitiveTimes = true
    // src: 어느 앱의 대화에서 나온 할 일인지 (홈에 "카카오톡 · 오늘 오후 2:10"처럼 보여 줌)
    private fun todoSink(src: String) = object : TodoSink {
        override fun insert(phrase: String, ts: Long): Boolean = insertFrom(phrase, ts, null)
        override fun insertFrom(phrase: String, ts: Long, who: String?): Boolean {
            val ok = db()?.insertTodo(phrase, ts, src, who) ?: false
            if (ok) todoSaved(phrase)
            return ok
        }
        override fun closeByPhrases(phrases: List<String>, state: String, since: Long) =
            db()?.closeTodos(phrases, state, since) ?: 0
        override fun closeNear(phrases: List<String>, state: String, since: Long, gapMs: Long) =
            db()?.closeTodosNear(phrases, state, since, gapMs) ?: 0
    }

    // 할 일이 저장되면 그 자리에서 잠깐 알려 줌 (알림 대신 화면 아래 반투명 안내, 11-30).
    // 문구는 방금 내가 보낸 말에서 나온 것이고 로그엔 안 남김
    private fun todoSaved(phrase: String) {
        handler.post {
            try {
                android.widget.Toast.makeText(this, "할 일로 저장했어요 · $phrase", android.widget.Toast.LENGTH_SHORT).show()
            } catch (e: Exception) {
                Log.w(TAG, "todo toast failed ${e.javaClass.simpleName}")
            }
        }
    }

    // 대화 앱 하나당 하나: 토글·쓰로틀·본 기록이 앱마다 따로
    // titleId: 대화 화면 위쪽의 방·상대 이름 칸 (모르면 null → 이름 없이 저장)
    private inner class ChatTodo(val pkg: String, val pipe: TodoPipeline, val listId: String, val titleId: String? = null) {
        var on = false
        var readAt = 0L
        var trailing = false
    }
    private val kakaoChat = ChatTodo(Apps.KAKAO, TodoPipeline(todoSink(Apps.KAKAO)), "chat_log_recycler_list", "toolbar_default_title_text")
    // 인스타 DM: 화면에 message_list가 있을 때만 트리를 펼침(피드 볼 땐 ID 찾기만)
    private val igChat = ChatTodo(INSTAGRAM, TodoPipeline(todoSink(INSTAGRAM), InstagramTodoRule::bubbles), "message_list", "header_title")
    private val chats = listOf(kakaoChat, igChat)
    private var todoWho = false
    private var lastDumpAt = 0L
    private var lastSensitivePkg: String? = null
    private val handler = Handler(Looper.getMainLooper())
    private var trailingPending = false
    private var trailingPkg: String? = null
    private var kakaoBrowser = false
    private var kakaoCheckedAt = 0L
    private val prefListener = SharedPreferences.OnSharedPreferenceChangeListener { _, _ ->
        enabled = Prefs.enabledApps(this)
        sensitiveTimes = Prefs.sensitiveTimes(this)
        loadTodoToggles()
        setupJudge()
    }

    private fun loadTodoToggles() {
        kakaoChat.on = Prefs.kakaoTodo(this)
        igChat.on = Prefs.igTodo(this)
        todoWho = Prefs.todoWho(this)
        for (c in chats) if (!c.on) c.pipe.onLeftChat()
    }

    // 할 일 판정 중계(토글 켰고 주소·토큰 있을 때만). 말풍선 글은 로그에 안 남김(상태 코드·개수만)
    private var judgeExec: java.util.concurrent.ExecutorService? = null

    private fun setupJudge() {
        val url = Prefs.todoRelayUrl(this)
        val token = Prefs.todoRelayToken(this)
        if (!Prefs.todoLlm(this) || url.isBlank() || token.isBlank()) { for (c in chats) c.pipe.judge = null; return }
        val exec = judgeExec ?: java.util.concurrent.Executors.newSingleThreadExecutor().also { judgeExec = it }
        val judge = TodoJudge { json, cb ->
            exec.execute {
                var res: List<Pair<Int, String>>? = null
                var code = -1
                try {
                    val c = java.net.URL(url).openConnection() as java.net.HttpURLConnection
                    c.requestMethod = "POST"
                    c.connectTimeout = 8000
                    c.readTimeout = 15000
                    c.doOutput = true
                    c.setRequestProperty("content-type", "application/json; charset=utf-8")
                    c.setRequestProperty("x-loopseen-token", token)
                    c.outputStream.use { it.write(json.toByteArray(Charsets.UTF_8)) }
                    code = c.responseCode
                    if (code == 200) res = TodoLlm.parseResponse(c.inputStream.bufferedReader(Charsets.UTF_8).use { it.readText() })
                    c.disconnect()
                } catch (e: Exception) {
                    Log.w(TAG, "todo judge failed ${e.javaClass.simpleName}")
                }
                Log.d(TAG, "todo judge code=$code n=${res?.size ?: -1}")
                handler.post {
                    cb(res)
                    if (isDebuggable()) Log.d(TAG, "todo llm ${kakaoChat.pipe.lastLlm} ig=${igChat.pipe.lastLlm}")
                }
            }
        }
        for (c in chats) c.pipe.judge = judge
    }

    override fun onServiceConnected() {
        super.onServiceConnected()
        instance = this
        // uiautomator 등이 붙으면 같은 인스턴스에 다시 불림 → 전 연결 닫고 새로 엶
        db?.close()
        db = null
        dbRetryAt = 0L
        enabled = Prefs.enabledApps(this)
        sensitiveTimes = Prefs.sensitiveTimes(this)
        loadTodoToggles()
        setupJudge()
        modelTried = false
        getSharedPreferences("loopseen_prefs", MODE_PRIVATE).registerOnSharedPreferenceChangeListener(prefListener)
        // 프로세스가 다시 떠도 방금 본 걸 또 저장하지 않게 최근 10분을 중복 판정 메모리에 채움
        val seeded = try {
            db()?.since(System.currentTimeMillis() - 10 * 60_000L)?.onEach { (id, c) -> deduper.saved(c, id) }?.size ?: 0
        } catch (e: Exception) { Log.w(TAG, "seed failed", e); 0 }
        Log.d(TAG, "collector connected, enabled=$enabled seeded=$seeded")
    }

    override fun onDestroy() {
        instance = null
        handler.removeCallbacksAndMessages(null)
        judgeExec?.shutdownNow()
        judgeExec = null
        for (c in chats) c.pipe.judge = null
        getSharedPreferences("loopseen_prefs", MODE_PRIVATE).unregisterOnSharedPreferenceChangeListener(prefListener)
        db?.close()
        super.onDestroy()
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        if (event == null) return
        val type = event.eventType
        if (type != AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED &&
            type != AccessibilityEvent.TYPE_WINDOW_CONTENT_CHANGED) return
        val evPkg = event.packageName?.toString() ?: return
        if (evPkg in Apps.ignored) return
        // 카톡을 떠나면 대화에서 본 기록을 비움 (돌아오면 첫 화면으로 쳐서 옛 말풍선을 새것으로 착각하지 않게)
        for (c in chats) if (evPkg != c.pkg && c.pipe.inChat) {
            val fg = rootInActiveWindow?.packageName?.toString()
            if (TodoPipeline.leftChat(evPkg, fg, c.pkg)) {
                c.pipe.onLeftChat()
                if (isDebuggable()) Log.d(TAG, "todo reset ${c.pkg} by $evPkg fg=$fg")
            }
        }

        // 카톡 인앱 브라우저인지는 주소창 뷰 ID가 있는지로만 판단 (ID로 찾기만 하고 채팅 화면 글자는 읽지 않음).
        // 화면 전환 이벤트의 className은 액티비티 이름일 때도, FrameLayout일 때도 있어서 못 믿음 (S25 실측).
        if (evPkg == Apps.KAKAO && Apps.KAKAO in enabled) {
            val now = System.currentTimeMillis()
            if (type == AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED || now - kakaoCheckedAt >= THROTTLE_MS) {
                kakaoCheckedAt = now
                val was = kakaoBrowser
                kakaoBrowser = rootInActiveWindow?.let {
                    it.packageName == Apps.KAKAO && it.findAccessibilityNodeInfosByViewId(KakaoBrowserRule.ADDRESS_BAR_ID).isNotEmpty()
                } ?: false
                if (was != kakaoBrowser) Log.d(TAG, "kakao browser=$kakaoBrowser")
            }
        }

        // 개발용(디버그 빌드 + files/kakao_probe): 카톡 화면 구조만 로그. 글자는 길이만, 저장 안 함
        if (evPkg == Apps.KAKAO && isDebuggable() && File(filesDir, "kakao_probe").exists()) {
            val now = System.currentTimeMillis()
            if (now - kakaoProbeAt >= THROTTLE_MS) { kakaoProbeAt = now; kakaoProbe(Apps.KAKAO) }
        }
        // 개발용(디버그 빌드 + files/ig_probe): 인스타 DM 화면 구조만 로그. 글자는 길이만, 저장 안 함
        if (evPkg == INSTAGRAM && isDebuggable() && File(filesDir, "ig_probe").exists()) {
            val now = System.currentTimeMillis()
            if (now - kakaoProbeAt >= THROTTLE_MS) { kakaoProbeAt = now; kakaoProbe(INSTAGRAM) }
        }

        // 민감 앱: 화면은 안 읽고 앱 전환 때 한 번만 앱+시간 기록 (세션이 끊기지 않게)
        if (evPkg in Apps.sensitive && !isBrowserScreen(evPkg)) {
            // 말해 놓은 일: 토글이 켜져 있을 때만 대화 화면을 읽음 (꺼져 있으면 노드를 펼치지도 않음)
            if (TodoPipeline.shouldReadChat(evPkg, isBrowserScreen(evPkg), kakaoChat.on)) readChat(kakaoChat)
            if (sensitiveTimes && type == AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED && evPkg != lastSensitivePkg) {
                lastSensitivePkg = evPkg
                save(Capture(evPkg, null, null, null, null, System.currentTimeMillis()))
            }
            return
        }
        lastSensitivePkg = null
        // 인스타 DM 말해 놓은 일: 인스타 수집 토글과 따로(DM 글은 일반 수집에서 안 읽음)
        if (evPkg == INSTAGRAM && igChat.on) readChat(igChat)
        if (evPkg !in enabled) return

        val now = System.currentTimeMillis()
        val wait = THROTTLE_MS - (now - lastDumpAt)
        if (wait > 0) {
            // 쓰로틀 중 들어온 마지막 화면도 놓치지 않게 창이 끝날 때 한 번 더 읽음
            // (유튜브 재생 화면은 로딩 이벤트가 몰려 온 뒤 조용해져서, 이게 없으면 다 그려진 화면을 못 읽음)
            trailingPkg = evPkg
            if (!trailingPending) {
                trailingPending = true
                handler.postDelayed({ trailingPending = false; trailingPkg?.let(::read) }, wait)
            }
            return
        }
        read(evPkg)
    }

    // 카톡 토글이 켜져 있고 지금 인앱 브라우저 화면일 때만 true
    private fun isBrowserScreen(pkg: String) = pkg == Apps.KAKAO && kakaoBrowser && pkg in enabled

    // 대화 화면 읽기. 글자는 저장·로그 안 함, 로그는 개수만
    // 누구와의 대화인지: 토글을 켰을 때만 방·상대 이름 칸 하나를 읽어, 할 일이 저장될 때 그 행에만 같이 남김.
    // 로그에 안 찍고 서버로도 안 보냄 (TodoLlm 요청엔 말풍선만 들어감)
    private fun roomTitle(root: AccessibilityNodeInfo, c: ChatTodo): String? {
        val id = c.titleId ?: return null
        return try {
            // 카톡 방 이름 칸(toolbar_default_title_text)은 text가 비어 있고 설명(contentDescription)에만 글자가 있음 (11-30 S25 구조 로그)
            val n = root.findAccessibilityNodeInfosByViewId("${c.pkg}:id/$id").firstOrNull()
            (n?.text?.toString()?.takeIf { it.isNotBlank() } ?: n?.contentDescription?.toString())
                ?.replace(Regex("""\s+"""), " ")?.trim()?.take(30)?.ifEmpty { null }
        } catch (e: Exception) { null }
    }

    private fun readChat(c: ChatTodo) {
        val now = System.currentTimeMillis()
        // 화면 전환마다 본 기록을 비우면 보낸 직후 첫 읽기가 "처음 화면"이 돼서 아무것도 못 잡음.
        // 방이 바뀌면 겹치는 말풍선이 없어 TodoSeen이 알아서 새것으로 안 침.
        val wait = THROTTLE_MS - (now - c.readAt)
        if (wait > 0) {
            // 보낸 직후 이벤트가 쓰로틀에 걸려도 창이 끝날 때 한 번 더 읽음
            if (!c.trailing) {
                c.trailing = true
                handler.postDelayed({ c.trailing = false; if (c.on) readChat(c) }, wait)
            }
            return
        }
        c.readAt = now
        val root = rootInActiveWindow ?: return
        if (root.packageName != c.pkg) return
        // 인스타: DM 대화 화면이 아니면 트리를 펼치지 않음(방을 나간 것으로 처리)
        if (c === igChat && root.findAccessibilityNodeInfosByViewId("$INSTAGRAM:id/${c.listId}").isEmpty()) {
            if (c.pipe.inChat) c.pipe.onLeftChat()
            return
        }
        val nodes = mutableListOf<Node>()
        collect(root, 0, nodes)
        if (MODEL_ON && !modelTried) loadModel()
        val todo = c.pipe
        val n = try {
            todo.onChatScreen(nodes, resources.displayMetrics.widthPixels, now, if (todoWho) roomTitle(root, c) else null)
        } catch (e: Exception) { Log.w(TAG, "todo failed", e); return }
        catch (e: LinkageError) { Log.w(TAG, "todo failed", e); return } // 클래스 초기화 실패(11-23: 안드로이드 정규식이 (?U) 못 받음)도 수집기는 안 죽게
        if (n > 0 || isDebuggable()) Log.d(TAG, "todo[${c.pkg.substringAfterLast('.')}] n=$n fresh=${todo.lastFresh} hits=${todo.lastHits} ${todo.lastDebug}")
        if (isDebuggable() && c === kakaoChat) {
            // 구조만(ID·클래스·깊이·좌우·글자 길이). 글자 자체는 안 찍음
            val list = nodes.indexOfFirst { it.shortId == c.listId }
            val shape = nodes.withIndex().filter { (_, it) -> it.shortId?.let { s -> s.contains("message") || s.contains("bubble") } == true }
                .joinToString(" ") { (i, it) -> "$i:${it.shortId}/${it.cls?.substringAfterLast('.')}/d${it.depth}/${it.left}-${it.right}/t${it.text?.length ?: -1}" }
            Log.d(TAG, "todoShape w=${resources.displayMetrics.widthPixels} nodes=${nodes.size} list=$list@d${nodes.getOrNull(list)?.depth} $shape")
            // 대화 목록 위쪽(툴바) 칸들: 방 이름 칸 ID를 찾으려는 것. ID·클래스·글자 길이만
            if (list > 0) Log.d(TAG, "todoHead " + nodes.take(list).filter { it.shortId != null }
                .joinToString(" ") { "${it.shortId}/${it.cls?.substringAfterLast('.')}/t${it.text?.length ?: -1}/d${it.desc?.length ?: -1}" })
        }
    }

    private fun read(evPkg: String) {
        if (evPkg !in enabled) return
        // 쓰로틀 뒤 다시 읽는 사이에 채팅으로 돌아갔을 수 있음
        if (evPkg in Apps.sensitive && !isBrowserScreen(evPkg)) return
        val now = System.currentTimeMillis()
        lastDumpAt = now
        val root = rootInActiveWindow ?: return
        // 이벤트 패키지가 아니라 실제로 읽은 루트의 패키지로 판정 (앱 전환 순간 어긋남 방지)
        val pkg = root.packageName?.toString() ?: return
        if (pkg != evPkg) return

        val nodes = mutableListOf<Node>()
        collect(root, 0, nodes)
        // 크롬은 주소창을 트리 맨 끝에 둬서 긴 문서에선 700개 상한에 잘린다(위키 메기, S25 실측) → ID로 따로 찾아 붙임
        if (pkg == CHROME && nodes.none { it.shortId == "url_bar" }) {
            root.findAccessibilityNodeInfosByViewId("$CHROME:id/url_bar").firstOrNull()?.let {
                nodes += Node(it.text?.toString(), null, it.viewIdResourceName, it.className?.toString(), 0, it.isVisibleToUser)
            }
        }
        // 디버그 빌드에서만 (릴리스로 덮어 깔아도 남아 있던 파일 때문에 화면 글자가 로그로 나가지 않게)
        if (isDebuggable() && File(filesDir, "dump_on").exists()) dump(pkg, nodes)
        val c = Rules.extract(pkg, nodes, now)
        // 규칙이 뭔가 뽑았으면(중복이라 안 저장돼도) 규칙은 살아 있음. 계속 못 뽑으면 앱 업데이트로 깨졌을 수 있음
        if (c == null) {
            if (pkg !in Apps.sensitive && stale.onRead(pkg, now)) Health.notifyStale(this, pkg)
            return
        }
        stale.onSaved(pkg)
        save(c, browserScreen = pkg in Apps.sensitive)
    }

    // 개발용: files/dump_on 파일이 있을 때만 노드 구조를 로그로 남긴다(규칙 만들 때 참고)
    private fun dump(pkg: String, nodes: List<Node>) {
        Log.d(DUMP_TAG, "=== DUMP pkg=$pkg nodes=${nodes.size}")
        for (n in nodes) {
            if (n.text == null && n.desc == null && n.id == null) continue
            Log.d(DUMP_TAG, "${"  ".repeat(n.depth)}${if (n.visible) "" else "~"}[${n.cls?.substringAfterLast('.')}] id=${n.id?.substringAfter(":id/")} text=${n.text?.take(400)} desc=${n.desc?.take(400)}")
        }
        Log.d(DUMP_TAG, "=== END")
    }

    private var kakaoProbeAt = 0L
    private fun isDebuggable() = (applicationInfo.flags and android.content.pm.ApplicationInfo.FLAG_DEBUGGABLE) != 0

    // 말풍선이 내 것/상대 것인지 구분할 단서(ID, 좌우 위치)만 본다. 글자 내용은 찍지 않음
    private fun kakaoProbe(pkg: String) {
        val root = rootInActiveWindow ?: return
        if (root.packageName != pkg) return
        Log.d(DUMP_TAG, "=== PROBE $pkg")
        val r = android.graphics.Rect()
        var count = 0
        fun walk(n: AccessibilityNodeInfo?, d: Int) {
            if (n == null || d > 25 || count > 400) return
            count++
            n.getBoundsInScreen(r)
            val t = n.text?.length ?: 0
            val c = n.contentDescription?.length ?: 0
            val id = n.viewIdResourceName?.substringAfter(":id/")
            if (id != null || t > 0 || c > 0)
                Log.d(DUMP_TAG, "${"  ".repeat(minOf(d, 14))}[${n.className?.toString()?.substringAfterLast('.')}] id=$id t=$t d=$c x=${r.left}-${r.right} y=${r.top}")
            for (i in 0 until n.childCount) walk(n.getChild(i), d + 1)
        }
        walk(root, 0)
        Log.d(DUMP_TAG, "=== END nodes=$count")
    }

    private fun db(): CaptureDb? {
        db?.let { return it }
        val now = System.currentTimeMillis()
        if (now < dbRetryAt) return null
        return try {
            CaptureDb(this).also { db = it }
        } catch (e: Exception) {
            dbRetryAt = now + 60_000L
            Log.e(TAG, "database open failed, retrying in 1 min", e)
            null
        }
    }

    private fun recheckDwell() {
        val pkg = gate.pendingPkg ?: return
        val front = rootInActiveWindow?.packageName?.toString()
        if (front != null && front != pkg) {
            gate.reset()
            return
        }
        val tries = recheckTries
        read(pkg) // 읽히면 save가 gate를 다시 판단
        if (gate.pendingPkg == null || handler.hasCallbacks(recheck)) return
        // 못 읽음(로딩 중·트리 비어 있음): 조금 뒤 두 번까지
        if (tries >= 2) {
            gate.reset()
        } else {
            recheckTries = tries + 1
            handler.postDelayed(recheck, 3000L)
        }
    }

    private fun save(raw: Capture, browserScreen: Boolean = false) {
        val c = filter.apply(raw, browserScreen)
        handler.removeCallbacks(recheck)
        recheckTries = 0
        if (c.title == null) {
            gate.reset() // 민감 앱 시각만 남는 행: 기다림 없음
        } else if (!gate.pass(c)) {
            // 멈춘 화면은 이벤트가 안 와서, 5초 찰 때 다시 읽음
            handler.postDelayed(recheck, gate.remaining(c.ts) + 100)
            return
        }
        val db = db() ?: return
        try {
            val id = when (val d = deduper.decide(c)) {
                Decision.Skip -> return
                Decision.Insert -> db.insert(c).also { deduper.saved(c, it) }
                is Decision.Update -> d.id.also { db.replace(it, c); deduper.saved(c, it, replaced = it) }
                is Decision.Progress -> {
                    db.updateSummary(d.id, c.summary, c.ts)
                    deduper.progressed(d.id, c)
                    Log.d(TAG, "progress id=${d.id} ${c.summary?.take(30)}")
                    return
                }
                is Decision.Seen -> {
                    db.touch(d.id, c.ts)
                    deduper.seen(d.id, c.ts)
                    return
                }
            }
            // 제목은 디버그 빌드에서만 로그에 (릴리스는 id·앱만)
            Log.d(TAG, "saved id=$id pkg=${c.pkg}" + if (isDebuggable()) " title=${c.title?.take(40)}" else "")
            onInsert?.invoke(id)
        } catch (e: Exception) {
            Log.w(TAG, "insert failed", e)
        }
    }

    private fun collect(node: AccessibilityNodeInfo?, depth: Int, out: MutableList<Node>) {
        if (node == null || depth > 16 || out.size > 700) return
        val bounds = android.graphics.Rect()
        node.getBoundsInScreen(bounds)
        out += Node(
            node.text?.toString()?.takeIf { it.isNotBlank() },
            node.contentDescription?.toString()?.takeIf { it.isNotBlank() },
            node.viewIdResourceName,
            node.className?.toString(),
            depth,
            node.isVisibleToUser,
            bounds.left,
            bounds.right,
        )
        for (i in 0 until node.childCount) collect(node.getChild(i), depth + 1, out)
    }

    override fun onInterrupt() {}
}
