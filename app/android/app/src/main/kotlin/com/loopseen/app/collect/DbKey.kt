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

    /** 수집기·Flutter 둘 다 이걸 거쳐서 연다. 처음 부를 때 평문 DB를 암호화본으로 옮김 (11-02 전까지는 평문) */
    @Synchronized
    fun get(ctx: Context): String {
        cached?.let { return it }
        System.loadLibrary("sqlcipher")
        val prefs = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val stored = prefs.getString(PREF_KEY, null)
        var key = stored?.let { runCatching { unwrap(it) }.getOrNull() }
        if (key == null) {
            // 키스토어 키가 없어졌으면(초기화 등) 옛 암호화 DB는 못 여니 버리고 새로 시작
            if (stored != null) {
                Log.w(TAG, "db key lost, starting a new database")
                deleteDb(ctx)
            }
            key = ByteArray(32).also { SecureRandom().nextBytes(it) }
            prefs.edit().putString(PREF_KEY, wrap(key)).commit()
        }
        val hex = key.joinToString("") { "%02x".format(it) }
        encryptPlain(ctx, hex)
        cached = hex
        return hex
    }

    private fun dbFile(ctx: Context) = ctx.getDatabasePath(CaptureDb.NAME)

    private fun deleteDb(ctx: Context) {
        val f = dbFile(ctx)
        for (suffix in listOf("", "-wal", "-shm", "-journal")) File(f.path + suffix).delete()
    }

    private fun isPlain(f: File): Boolean {
        if (!f.exists() || f.length() < 16) return false
        val head = ByteArray(16)
        f.inputStream().use { it.read(head) }
        return String(head, Charsets.US_ASCII) == PLAIN_HEADER
    }

    // 평문 DB → sqlcipher_export로 새 파일에 암호화해 복사한 뒤 바꿔치기
    private fun encryptPlain(ctx: Context, hex: String) {
        val f = dbFile(ctx)
        if (!isPlain(f)) return
        val tmp = File(f.parent, "loopseen.enc.db").apply { delete() }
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
        deleteDb(ctx)
        check(tmp.renameTo(f)) { "rename failed" }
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
