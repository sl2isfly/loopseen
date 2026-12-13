package com.loopseen.app.collect

import android.content.ContentValues
import android.content.Context
import net.zetetic.database.DatabaseErrorHandler
import android.util.Log
import com.loopseen.app.collect.todo.TodoDbLogic
import net.zetetic.database.sqlcipher.SQLiteDatabase
import net.zetetic.database.sqlcipher.SQLiteOpenHelper

// 수집 서비스가 직접 쓰는 DB (SQLCipher로 암호화, 키는 DbKey). Flutter(sqflite_sqlcipher)는 같은 파일을 같은 키로 읽는다.
// 기본 오류 처리기는 "손상"이면 파일을 지움 → 키가 틀린 경우에도 기록을 날릴 수 있어서 로그만 남김
class CaptureDb(ctx: Context) : SQLiteOpenHelper(
    ctx, NAME, DbKey.get(ctx), null, 1, 0,
    DatabaseErrorHandler { db, _ -> Log.e("Loopseen", "database error (not deleting): ${db.path}") }, null, true,
) {
    companion object {
        const val NAME = "loopseen.db"
    }

    override fun onCreate(db: SQLiteDatabase) {
        db.execSQL(
            """CREATE TABLE captures(
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                pkg TEXT NOT NULL, title TEXT, summary TEXT, author TEXT, domain TEXT,
                ts INTEGER NOT NULL, url TEXT, seen_until INTEGER)"""
        )
        db.execSQL("CREATE INDEX captures_ts ON captures(ts)")
    }

    override fun onUpgrade(db: SQLiteDatabase, oldVersion: Int, newVersion: Int) {}

    // url 열은 10-31에 추가. Flutter도 같은 파일을 버전 1로 열어서 버전을 못 올림 → 열 때 없으면 추가
    override fun onOpen(db: SQLiteDatabase) {
        val cols = db.rawQuery("PRAGMA table_info(captures)", null).use { cur ->
            generateSequence { if (cur.moveToNext()) cur.getString(1) else null }.toSet()
        }
        if ("url" !in cols) db.execSQL("ALTER TABLE captures ADD COLUMN url TEXT")
        // seen_until(11-29): 그 화면을 마지막으로 본 시각. 없는 옛 행(NULL)은 Flutter가 예전처럼 다음 기록까지로 어림함
        if ("seen_until" !in cols) db.execSQL("ALTER TABLE captures ADD COLUMN seen_until INTEGER")
        // 카톡 "말해 놓은 일" 표 (Flutter open과 같은 문장)
        db.execSQL(
            """CREATE TABLE IF NOT EXISTS todos(
                id INTEGER PRIMARY KEY AUTOINCREMENT, phrase TEXT NOT NULL, ts INTEGER NOT NULL,
                state TEXT NOT NULL DEFAULT 'new', polished TEXT, src TEXT, who TEXT)"""
        )
        db.execSQL("CREATE INDEX IF NOT EXISTS todos_ts ON todos(ts)")
        // src(11-30): 어느 앱에서 한 말인지(패키지). 없는 옛 행은 NULL → 화면엔 시각만
        val todoCols = db.rawQuery("PRAGMA table_info(todos)", null).use { cur ->
            generateSequence { if (cur.moveToNext()) cur.getString(1) else null }.toSet()
        }
        if ("src" !in todoCols) db.execSQL("ALTER TABLE todos ADD COLUMN src TEXT")
        // who(11-30): 누구와의 대화인지(방·상대 이름). 설정에서 켰을 때만 채워짐
        if ("who" !in todoCols) db.execSQL("ALTER TABLE todos ADD COLUMN who TEXT")
    }

    // 같은 문구가 24시간 안에 이미 있으면 false (열린 행이면 시각만 지금으로)
    fun insertTodo(phrase: String, ts: Long, src: String? = null, who: String? = null): Boolean {
        val db = writableDatabase
        var latestId = 0L; var latestState: String? = null
        val latest = db.rawQuery(
            "SELECT id, ts, state FROM todos WHERE phrase = ? ORDER BY ts DESC, id DESC LIMIT 1", arrayOf(phrase),
        ).use { cur ->
            if (cur.moveToFirst()) { latestId = cur.getLong(0); latestState = cur.getString(2); cur.getLong(1) } else null
        }
        if (TodoDbLogic.isDuplicate(latest, ts)) {
            if (TodoDbLogic.refreshOnDuplicate(latestState))
                db.update("todos", ContentValues().apply { put("ts", ts) }, "id = ?", arrayOf(latestId.toString()))
            return false
        }
        db.insert("todos", null, ContentValues().apply { put("phrase", phrase); put("ts", ts); put("src", src); put("who", who) })
        return true
    }

    // 그 문구들 중 since 이후 열린(new|seen) 행을 state(done|dismissed)로. 바꾼 행 수
    fun closeTodos(phrases: List<String>, state: String, since: Long): Int {
        if (phrases.isEmpty() || !TodoDbLogic.validCloseState(state)) return 0
        val (where, args) = TodoDbLogic.closeWhere(phrases, since)
        return writableDatabase.update("todos", ContentValues().apply { put("state", state) }, where, args)
    }

    // closeTodos와 같되 그 중 가장 최근 열린 행에서 gap 안의 행만
    fun closeTodosNear(phrases: List<String>, state: String, since: Long, gap: Long): Int {
        if (phrases.isEmpty() || !TodoDbLogic.validCloseState(state)) return 0
        val (where, args) = TodoDbLogic.closeWhere(phrases, since)
        val newest = writableDatabase.rawQuery("SELECT MAX(ts) FROM todos WHERE $where", args).use { cur ->
            if (cur.moveToFirst() && !cur.isNull(0)) cur.getLong(0) else null
        }
        return closeTodos(phrases, state, TodoDbLogic.nearFloor(newest, since, gap))
    }

    private fun values(c: Capture) = ContentValues().apply {
        put("pkg", c.pkg); put("title", c.title); put("summary", c.summary)
        put("author", c.author); put("domain", c.domain); put("ts", c.ts); put("url", c.url)
        put("seen_until", c.ts)
    }

    fun insert(c: Capture): Long = writableDatabase.insert("captures", null, values(c))

    // 서비스가 다시 떴을 때 중복 판정용 (오래된 것부터)
    fun since(ts: Long): List<Pair<Long, Capture>> =
        readableDatabase.rawQuery(
            "SELECT id, pkg, title, summary, author, domain, ts, url FROM captures WHERE ts >= ? ORDER BY ts",
            arrayOf(ts.toString()),
        ).use { cur ->
            buildList {
                while (cur.moveToNext()) add(cur.getLong(0) to Capture(
                    cur.getString(1), cur.getString(2), cur.getString(3),
                    cur.getString(4), cur.getString(5), cur.getLong(6), url = cur.getString(7),
                ))
            }
        }

    // 하루 알림 후보 (제목 있는 행, 시간순)
    fun reminderRows(since: Long): List<Reminder.Row> =
        readableDatabase.rawQuery(
            "SELECT id, pkg, title, domain, summary, ts FROM captures WHERE title IS NOT NULL AND ts >= ? ORDER BY ts",
            arrayOf(since.toString()),
        ).use { cur ->
            buildList {
                while (cur.moveToNext()) add(Reminder.Row(
                    cur.getLong(0), cur.getString(1), cur.getString(2), cur.getString(3), cur.getString(4), cur.getLong(5),
                ))
            }
        }

    // 이어보기에서 치웠거나 나중에로 미룬 행 (task_state는 Flutter가 만들어서 없을 수 있음)
    fun hiddenIds(now: Long): Set<Long> = try {
        readableDatabase.rawQuery(
            "SELECT capture_id FROM task_state WHERE dismissed = 1 OR snoozed_until > ?", arrayOf(now.toString()),
        ).use { cur -> buildSet { while (cur.moveToNext()) add(cur.getLong(0)) } }
    } catch (e: Exception) {
        emptySet()
    }

    // 작업에서 뺀 행의 제목. hiddenIds와 따로 물음: detached 열은 Flutter가 나중에 붙여서 없을 수 있는데,
    // 한 문장에 넣으면 열이 없을 때 치움·나중에까지 같이 못 읽음
    fun detachedTitles(): Set<String> = try {
        readableDatabase.rawQuery(
            "SELECT DISTINCT c.title FROM captures c JOIN task_state s ON s.capture_id = c.id " +
                "WHERE s.detached = 1 AND c.title IS NOT NULL",
            null,
        ).use { cur -> buildSet { while (cur.moveToNext()) add(cur.getString(0)) } }
    } catch (e: Exception) {
        emptySet()
    }

    // 영상 진행 시간만 갱신 (제목이 그대로라 벡터는 둠)
    fun updateSummary(id: Long, summary: String?, seenAt: Long) {
        writableDatabase.update(
            "captures", ContentValues().apply { put("summary", summary); put("seen_until", seenAt) }, "id = ?", arrayOf(id.toString()),
        )
    }

    // 같은 화면을 아직 보고 있음 (30초에 한 번)
    fun touch(id: Long, seenAt: Long) {
        writableDatabase.update("captures", ContentValues().apply { put("seen_until", seenAt) }, "id = ?", arrayOf(id.toString()))
    }

    // 임시 제목 행을 나중에 찾은 진짜 제목으로 덮어쓴다 (시각은 처음 본 때를 유지)
    fun replace(id: Long, c: Capture) {
        val v = values(c).apply { remove("ts") }
        val db = writableDatabase
        db.update("captures", v, "id = ?", arrayOf(id.toString()))
        // 임시 제목으로 이미 계산된 벡터는 버림 → Flutter가 진짜 제목으로 다시 계산 (vectors 표는 Flutter가 만들어서 없을 수 있음)
        try {
            db.delete("vectors", "capture_id = ?", arrayOf(id.toString()))
        } catch (e: Exception) {
            Log.d("Loopseen", "no vectors table yet")
        }
    }
}
