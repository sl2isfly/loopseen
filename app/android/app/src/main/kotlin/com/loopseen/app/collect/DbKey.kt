package com.loopseen.app.collect

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import android.util.Log
import net.zetetic.database.sqlcipher.SQLiteDatabase
import java.io.File
import java.security.KeyStore
import java.security.SecureRandom
import java.security.UnrecoverableKeyException
import android.security.keystore.KeyPermanentlyInvalidatedException
import javax.crypto.AEADBadTagException
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

// 기록 DB(SQLCipher) 암호화 키. 처음 한 번 무작위 32바이트를 만들고, 안드로이드 키스토어의 AES 키로 감싸서 prefs에 둔다.
// 키스토어 키는 기기 밖으로 못 꺼내서 prefs 파일만 가져가서는 못 푼다. 백업은 매니페스트에서 꺼 둠.
// Flutter(sqflite_sqlcipher)는 채널 "dbKey"로 같은 키를 받아 같은 파일을 연다.
object DbKey {
    private const val TAG = "Loopseen"
    private const val ALIAS = "loopseen_db"
    private const val PREFS = "loopseen_keys"
    private const val PREF_KEY = "db_key"
    private const val PLAIN_HEADER = "SQLite format 3\u0000"
    @Volatile private var cached: String? = null

    /**
     * 수집기·Flutter 둘 다 이걸 거쳐서 연다. 처음 부를 때 평문 DB를 암호화본으로 옮김 (11-02 전까지는 평문).
     * 키를 못 풀면 예외를 던짐 → 부른 쪽이 나중에 다시 시도. 키가 "확실히" 없어진 경우만 새 키로 시작.
     */
    @Synchronized
    fun get(ctx: Context): String {
        cached?.let { return it }
        System.loadLibrary("sqlcipher")
        val prefs = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val stored = prefs.getString(PREF_KEY, null)
        var key = stored?.let {
            try {
                unwrap(it)
            } catch (e: Exception) {
                // 재부팅 직후 키스토어 일시 오류 등은 그대로 던짐 (전엔 모든 오류를 "키 분실"로 보고 DB를 지웠음)
                if (!isKeyGone(e)) throw e
                null
            }
        }
        if (key == null) {
            // 키스토어 키가 진짜 없어졌으면(초기화 등) 옛 암호화 DB는 못 여니 옆으로 치워 두고 새로 시작 (지우지는 않음)
            if (stored != null) {
                Log.w(TAG, "db key lost, moving the old database aside")
                moveAside(ctx, ".lost")
            }
            key = ByteArray(32).also { SecureRandom().nextBytes(it) }
            prefs.edit().putString(PREF_KEY, wrap(key)).commit()
        }
        val hex = key.joinToString("") { "%02x".format(it) }
        encryptPlain(ctx, hex)
        cached = hex
        return hex
    }

    // 키가 영구히 못 쓰게 됐거나 저장값이 안 맞는 경우만 "분실" (키스토어 키가 지워졌으면 secret()이 새 키를 만들어
    // 복호화가 AEADBadTag로 실패함, 저장값이 깨졌으면 Base64가 IllegalArgument)
    private fun isKeyGone(e: Exception) =
        e is UnrecoverableKeyException || e is KeyPermanentlyInvalidatedException ||
            e is AEADBadTagException || e is IllegalArgumentException

    private fun dbFile(ctx: Context) = ctx.getDatabasePath(CaptureDb.NAME)
    private fun tmpFile(ctx: Context) = File(dbFile(ctx).parent, "loopseen.enc.db")
    private fun bakFile(ctx: Context) = File(dbFile(ctx).path + ".plain.bak")

    private fun deleteSidecars(f: File) {
        for (suffix in listOf("-wal", "-shm", "-journal")) File(f.path + suffix).delete()
    }

    private fun moveAside(ctx: Context, suffix: String) {
        val f = dbFile(ctx)
        if (f.exists()) f.renameTo(File(f.path + suffix + System.currentTimeMillis()))
        deleteSidecars(f)
    }

    private fun isPlain(f: File): Boolean {
        if (!f.exists() || f.length() < 16) return false
        val head = ByteArray(16)
        f.inputStream().use { it.read(head) }
        return String(head, Charsets.US_ASCII) == PLAIN_HEADER
    }

    // 평문 DB → sqlcipher_export로 새 파일에 암호화해 복사한 뒤 바꿔치기.
    // 순서: 평문을 .plain.bak으로 → 암호화본을 제자리로 → .plain.bak 삭제. 어느 단계에서 죽어도 다음 실행에서 복구됨
    private fun encryptPlain(ctx: Context, hex: String) {
        val f = dbFile(ctx)
        val tmp = tmpFile(ctx)
        val bak = bakFile(ctx)
        if (bak.exists()) {
            if (f.exists() && !isPlain(f)) {
                bak.delete() // 바꿔치기는 끝났고 백업만 남음
            } else {
                // 평문을 치운 뒤 암호화본을 못 옮기고 죽음 → 평문을 되살리고 처음부터
                deleteSidecars(f)
                f.delete()
                check(bak.renameTo(f)) { "restore failed" }
            }
        }
        if (!isPlain(f)) return
        tmp.delete()
        // 붙이는(ATTACH) 파일도 본 DB의 열기 플래그를 따라서 CREATE가 없으면 새 파일을 못 만듦 (S25: code 14)
        // 기본 오류 처리기는 "손상"이면 파일을 지우니 로그만
        val db = SQLiteDatabase.openDatabase(
            f.path, "", null, SQLiteDatabase.OPEN_READWRITE or SQLiteDatabase.CREATE_IF_NECESSARY,
            { _, e -> Log.e(TAG, "plain db error (not deleting)", e) }, null,
        )
        try {
            val version = db.version
            db.execSQL("ATTACH DATABASE ? AS enc KEY ?", arrayOf<Any>(tmp.path, hex))
            db.rawQuery("SELECT sqlcipher_export('enc')", null).use { it.moveToFirst() }
            db.execSQL("PRAGMA enc.user_version = $version")
            db.execSQL("DETACH DATABASE enc")
        } finally {
            db.close()
        }
        check(f.renameTo(bak)) { "backup rename failed" }
        deleteSidecars(f) // 닫을 때 WAL은 본 파일에 합쳐졌고, 내용은 이미 암호화본에 있음
        check(tmp.renameTo(f)) { "rename failed" }
        bak.delete()
        Log.d(TAG, "database encrypted")
    }

    /** 개발용(디버그 빌드에서만 부름): 암호화 DB의 평문 사본. 키가 빈 DB로 export하면 평문 */
    fun exportPlain(ctx: Context, out: File) {
        out.delete()
        val db = SQLiteDatabase.openDatabase(
            dbFile(ctx).path, get(ctx), null, SQLiteDatabase.OPEN_READWRITE or SQLiteDatabase.CREATE_IF_NECESSARY,
            { _, e -> Log.e(TAG, "export error (not deleting)", e) }, null,
        )
        try {
            db.execSQL("ATTACH DATABASE ? AS plain KEY ''", arrayOf<Any>(out.path))
            db.rawQuery("SELECT sqlcipher_export('plain')", null).use { it.moveToFirst() }
            db.execSQL("DETACH DATABASE plain")
        } finally {
            db.close()
        }
        Log.d(TAG, "exported ${out.length()} bytes")
    }

    /**
     * 디버그: 평문 DB(PC에서 백업을 추려 만든 것, captures·vectors 표)의 기록과 검색용 벡터를 암호화 DB에 넣음 (12-07, 옛 백업 되살리기).
     * exportPlain의 반대. 들어올 id가 폰에 하나라도 이미 있으면 아무것도 안 넣음. 로그엔 개수만.
     * 기본 오류 처리기는 "손상"이면 파일을 지우므로(붙인 파일이 깨졌을 때도) 로그만 남기는 처리기로 엶
     */
    fun importPlain(ctx: Context, src: File) {
        check(src.exists() && isPlain(src)) { "import file missing or not a plain database" }
        val db = SQLiteDatabase.openDatabase(
            dbFile(ctx).path, get(ctx), null, SQLiteDatabase.OPEN_READWRITE,
            { _, e -> Log.e(TAG, "import error (not deleting file)", e) }, null,
        )
        try {
            fun count(sql: String) = db.rawQuery(sql, null).use { it.moveToFirst(); it.getInt(0) }
            db.execSQL("ATTACH DATABASE ? AS src KEY ''", arrayOf<Any>(src.path)) // ATTACH는 트랜잭션 밖에서만 됨
            try {
                val before = count("SELECT COUNT(*) FROM captures")
                val incoming = count("SELECT COUNT(*) FROM src.captures")
                val incomingVec = count("SELECT COUNT(*) FROM src.vectors")
                val clash = count("SELECT COUNT(*) FROM captures WHERE id IN (SELECT id FROM src.captures)") +
                    count("SELECT COUNT(*) FROM vectors WHERE capture_id IN (SELECT capture_id FROM src.vectors)")
                if (clash > 0) {
                    Log.e(TAG, "import: $clash ids already here, nothing written")
                    return
                }
                db.beginTransaction()
                try {
                    db.execSQL(
                        "INSERT INTO captures(id, pkg, title, summary, author, domain, ts, url) " +
                            "SELECT id, pkg, title, summary, author, domain, ts, url FROM src.captures"
                    )
                    db.execSQL("INSERT INTO vectors(capture_id, task, vec) SELECT capture_id, task, vec FROM src.vectors")
                    db.setTransactionSuccessful()
                } finally {
                    db.endTransaction()
                }
                Log.d(
                    TAG,
                    "import: captures $before -> ${count("SELECT COUNT(*) FROM captures")} (incoming $incoming), " +
                        "vectors incoming $incomingVec, now ${count("SELECT COUNT(*) FROM vectors")}",
                )
            } finally {
                runCatching { db.execSQL("DETACH DATABASE src") }
            }
        } finally {
            db.close()
        }
    }

    /** 디버그: 지정한 기록 행과 그 벡터·나중에/치움 상태를 지움 (개인정보가 새어 들어간 행 정리용) */
    fun deleteRows(ctx: Context, ids: List<Long>) {
        if (ids.isEmpty()) return
        val db = SQLiteDatabase.openDatabase(
            dbFile(ctx).path, get(ctx), null, SQLiteDatabase.OPEN_READWRITE,
            { _, e -> Log.e(TAG, "delete error (not deleting file)", e) }, null,
        )
        try {
            val marks = ids.joinToString(",") { "?" }
            val args = ids.map { it as Any }.toTypedArray()
            db.beginTransaction()
            try {
                for (t in listOf("vectors", "task_state")) {
                    runCatching { db.execSQL("DELETE FROM $t WHERE capture_id IN ($marks)", args) }
                }
                db.execSQL("DELETE FROM captures WHERE id IN ($marks)", args)
                db.setTransactionSuccessful()
            } finally {
                db.endTransaction()
            }
            val left = db.rawQuery("SELECT COUNT(*) FROM captures WHERE id IN ($marks)", ids.map { it.toString() }.toTypedArray())
                .use { it.moveToFirst(); it.getInt(0) }
            Log.d(TAG, "deleteRows ${ids.size} requested, $left left")
        } finally {
            db.close()
        }
    }

    /** 디버그: 할 일 한 행을 hours시간 전에 말한 열린(seen) 할 일로 되돌림(완료 닫기 시간 제한 폰 확인용) */
    // 시연 준비용: id가 fromId 이상인 기록을 minutes분 앞당김 (하다 만 일은 20분 안 활동을 숨겨서)
    fun shiftCaptures(ctx: Context, fromId: Long, minutes: Long) {
        val db = SQLiteDatabase.openDatabase(
            dbFile(ctx).path, get(ctx), null, SQLiteDatabase.OPEN_READWRITE,
            { _, e -> Log.e(TAG, "shiftCaptures error (not deleting file)", e) }, null,
        )
        try {
            db.execSQL("UPDATE captures SET ts = ts - ? WHERE id >= ?", arrayOf<Any>(minutes * 60_000L, fromId))
            Log.d(TAG, "shiftCaptures from=$fromId min=$minutes")
        } finally {
            db.close()
        }
    }

    fun backdateTodo(ctx: Context, id: Long, hours: Long) {
        val db = SQLiteDatabase.openDatabase(
            dbFile(ctx).path, get(ctx), null, SQLiteDatabase.OPEN_READWRITE,
            { _, e -> Log.e(TAG, "backdateTodo error (not deleting file)", e) }, null,
        )
        try {
            val ts = System.currentTimeMillis() - hours * 3_600_000L
            db.execSQL("UPDATE todos SET ts = ?, state = 'seen' WHERE id = ?", arrayOf<Any>(ts, id))
            Log.d(TAG, "backdateTodo id=$id hours=$hours")
        } finally {
            db.close()
        }
    }

    /** 작업 이름 캐시만 비움 (기록은 그대로, 이름은 다시 받으면 됨) */
    fun clearNames(ctx: Context) {
        val db = SQLiteDatabase.openDatabase(
            dbFile(ctx).path, get(ctx), null, SQLiteDatabase.OPEN_READWRITE,
            { _, e -> Log.e(TAG, "clearNames error (not deleting file)", e) }, null,
        )
        try {
            runCatching { db.execSQL("DELETE FROM task_names") }
            Log.d(TAG, "clearNames done")
        } finally {
            db.close()
        }
    }

    private fun secret(): SecretKey {
        val ks = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        (ks.getKey(ALIAS, null) as? SecretKey)?.let { return it }
        val gen = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore")
        gen.init(
            KeyGenParameterSpec.Builder(ALIAS, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setKeySize(256)
                .build()
        )
        return gen.generateKey()
    }

    // 저장 형식: base64(iv 12바이트 + 암호문)
    private fun wrap(key: ByteArray): String {
        val c = Cipher.getInstance("AES/GCM/NoPadding").apply { init(Cipher.ENCRYPT_MODE, secret()) }
        return Base64.encodeToString(c.iv + c.doFinal(key), Base64.NO_WRAP)
    }

    private fun unwrap(s: String): ByteArray {
        val b = Base64.decode(s, Base64.NO_WRAP)
        val c = Cipher.getInstance("AES/GCM/NoPadding")
        c.init(Cipher.DECRYPT_MODE, secret(), GCMParameterSpec(128, b, 0, 12))
        return c.doFinal(b, 12, b.size - 12)
    }
}
