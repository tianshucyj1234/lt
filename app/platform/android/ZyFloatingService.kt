package top.zhiyicy.zhiyi

import android.app.Service
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.graphics.PixelFormat
import android.os.IBinder
import android.provider.Settings
import android.view.Gravity
import android.view.WindowManager
import android.widget.TextView
import org.json.JSONArray

/// 悬浮球：点一下 → 读取剪贴板进入待捕获队列，并打开知忆
class ZyFloatingService : Service() {
    private var view: TextView? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (!Settings.canDrawOverlays(this)) {
            stopSelf()
            return START_NOT_STICKY
        }
        if (view == null) {
            val wm = getSystemService(Context.WINDOW_SERVICE) as WindowManager
            val size = dp(46)
            val v = TextView(this)
            v.text = "知"
            v.setTextColor(0xFFFFFFFF.toInt())
            v.textSize = 16f
            v.gravity = Gravity.CENTER
            v.setBackgroundColor(0xFF6F8BFF.toInt())
            val lp = WindowManager.LayoutParams(
                size, size,
                WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY,
                WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE,
                PixelFormat.TRANSLUCENT
            )
            lp.gravity = Gravity.END or Gravity.CENTER_VERTICAL
            lp.x = dp(10)
            v.setOnClickListener {
                try {
                    val cm = getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
                    val clip = cm.primaryClip
                    if (clip != null && clip.itemCount > 0) {
                        val t = clip.getItemAt(0).coerceToText(this).toString()
                        if (t.isNotBlank()) {
                            val sp = getSharedPreferences("zy_pending", MODE_PRIVATE)
                            val arr = JSONArray(sp.getString("zy_shares", "[]"))
                            arr.put(t)
                            while (arr.length() > 50) arr.remove(0)
                            sp.edit().putString("zy_shares", arr.toString()).apply()
                        }
                    }
                } catch (_: Exception) {
                }
                val i = packageManager.getLaunchIntentForPackage(packageName)
                i?.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                if (i != null) startActivity(i)
            }
            wm.addView(v, lp)
            view = v
        }
        return START_STICKY
    }

    override fun onDestroy() {
        try {
            view?.let {
                (getSystemService(Context.WINDOW_SERVICE) as WindowManager).removeView(it)
            }
        } catch (_: Exception) {
        }
        view = null
        super.onDestroy()
    }

    private fun dp(v: Int): Int = (v * resources.displayMetrics.density).toInt()
}
