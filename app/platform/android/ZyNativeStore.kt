package top.zhiyicy.zhiyi

import android.content.Context
import android.database.sqlite.SQLiteDatabase
import java.io.File
import java.security.MessageDigest
import java.util.UUID

/// App 未打开时直接写入当前仓库主库（events + inbox_cards，state=new）。
/// 打开 App 后由 CaptureService 补跑规则。
object ZyNativeStore {
    fun insertEvent(context: Context, source: String, title: String, text: String): Boolean {
        val t = text.trim()
        if (t.isEmpty()) return false
        return try {
            val sp = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            val active = sp.getString("flutter.zy_active_repo", "default") ?: "default"
            val name = if (active == "default") "zhiyi.db" else "zhiyi_$active.db"
            val file = File(context.filesDir, name)
            if (!file.exists()) return false
            val db = SQLiteDatabase.openDatabase(
                file.absolutePath, null, SQLiteDatabase.OPEN_READWRITE)
            db.execSQL("PRAGMA busy_timeout = 5000")
            val now = System.currentTimeMillis()
            val dedupe = sha256("$source|text|$t|${now / 60000}")
            val evtId = "evt_" + shortId()
            val cardId = "card_" + shortId()
            db.beginTransaction()
            try {
                db.execSQL(
                    "INSERT INTO events(id, repo_id, source, type, title, original_text, content_hash, attachments_json, dedupe_key, ts, received_ts, device_id) VALUES(?,?,?,?,?,?,?,?,?,?,?,?)",
                    arrayOf<Any>(evtId, "default", source, "text", title, t,
                        sha256(t), "[]", dedupe, now, now, "android")
                )
                db.execSQL(
                    "INSERT INTO inbox_cards(id, repo_id, event_id, state, created_ts, version) VALUES(?,?,?,?,?,1)",
                    arrayOf<Any>(cardId, "default", evtId, "new", now)
                )
                db.setTransactionSuccessful()
            } finally {
                db.endTransaction()
                db.close()
            }
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun shortId(): String =
        UUID.randomUUID().toString().replace("-", "").substring(0, 16)

    private fun sha256(s: String): String {
        val bytes = MessageDigest.getInstance("SHA-256").digest(s.toByteArray(Charsets.UTF_8))
        val sb = StringBuilder()
        for (b in bytes) sb.append(String.format("%02x", b))
        return sb.toString()
    }
}
