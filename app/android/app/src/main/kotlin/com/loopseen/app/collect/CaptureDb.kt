package com.loopseen.app.collect

import android.content.ContentValues
import android.content.Context
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteOpenHelper

// 수집 서비스가 직접 쓰는 DB. Flutter(sqflite)는 같은 파일을 읽는다.
class CaptureDb(ctx: Context) : SQLiteOpenHelper(ctx, NAME, null, 1) {
    companion object {
        const val NAME = "loopseen.db"
    }

    init {
        setWriteAheadLoggingEnabled(true)
    }

    override fun onCreate(db: SQLiteDatabase) {
        db.execSQL(
            """CREATE TABLE captures(
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                pkg TEXT NOT NULL, title TEXT, summary TEXT, author TEXT, domain TEXT,
                ts INTEGER NOT NULL, url TEXT)"""
        )
        db.execSQL("CREATE INDEX captures_ts ON captures(ts)")
    }

    override fun onUpgrade(db: SQLiteDatabase, oldVersion: Int, newVersion: Int) {}

    // url 열은 10-31에 추가. Flutter도 같은 파일을 버전 1로 열어서 버전을 못 올림 → 열 때 없으면 추가
    override fun onOpen(db: SQLiteDatabase) {
        val has = db.rawQuery("PRAGMA table_info(captures)", null).use { cur ->
            generateSequence { if (cur.moveToNext()) cur.getString(1) else null }.any { it == "url" }
        }
        if (!has) db.execSQL("ALTER TABLE captures ADD COLUMN url TEXT")
    }

    private fun values(c: Capture) = ContentValues().apply {
        put("pkg", c.pkg); put("title", c.title); put("summary", c.summary)
        put("author", c.author); put("domain", c.domain); put("ts", c.ts); put("url", c.url)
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

    // 임시 제목 행을 나중에 찾은 진짜 제목으로 덮어쓴다 (시각은 처음 본 때를 유지)
    fun replace(id: Long, c: Capture) {
        val v = values(c).apply { remove("ts") }
        writableDatabase.update("captures", v, "id = ?", arrayOf(id.toString()))
    }
}
