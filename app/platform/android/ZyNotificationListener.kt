package top.zhiyicy.zhiyi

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
            val sp = getSharedPreferences("zy_pending", MODE_PRIVATE)
            val arr = JSONArray(sp.getString("zy_notifs", "[]"))
            val item = JSONObject()
            item.put("app", pkg)
            item.put("title", title)
            item.put("text", text)
            arr.put(item)
            while (arr.length() > 50) arr.remove(0)
            sp.edit().putString("zy_notifs", arr.toString()).apply()
        } catch (_: Exception) {
        }
    }
}
