package top.zhiyicy.zhiyi

import android.database.sqlite.SQLiteDatabase
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import org.json.JSONArray
import org.json.JSONObject

/// 通知监听：把通知标题/正文放入本机待捕获队列（Flutter 启动或回到前台时同步）
class ZyNotificationListener : NotificationListenerService() {
    override fun onNotificationPosted(sbn: StatusBarNotification) {
        try {
            val pkg = sbn.packageName ?: return
            if (pkg == packageName) return
            val extras = sbn.notification.extras
            val title = extras.getCharSequence("android.title")?.toString() ?: ""
            val text = extras.getCharSequence("android.text")?.toString() ?: ""
            if (title.isBlank() && text.isBlank()) return
            val body = if (title.isNotBlank() && text.isNotBlank()) "$title：$text"
                       else if (title.isNotBlank()) title else text
            // 优先直接写入当前仓库主库（App 未打开也能落库）
            val direct = ZyNativeStore.insertEvent(
                applicationContext, "notification", "通知 · $pkg", body)
            if (!direct) {
                val db = openOrCreateDatabase("zy_notifs.db", MODE_PRIVATE, null)
                db.execSQL("CREATE TABLE IF NOT EXISTS notifs(id INTEGER PRIMARY KEY AUTOINCREMENT, app TEXT, title TEXT, text TEXT, ts INTEGER)")
                db.execSQL("INSERT INTO notifs(app,title,text,ts) VALUES(?,?,?,?)",
                    arrayOf<Any>(pkg, title, text, System.currentTimeMillis()))
                db.execSQL("DELETE FROM notifs WHERE id NOT IN (SELECT id FROM notifs ORDER BY id DESC LIMIT 200)")
                db.close()
            }
        } catch (_: Exception) {
        }
    }
}
