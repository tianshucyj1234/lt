package top.zhiyicy.zhiyi

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.ClipboardManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.database.sqlite.SQLiteDatabase
import android.net.Uri
import android.nfc.NdefMessage
import android.nfc.NfcAdapter
import android.provider.OpenableColumns
import android.os.Build
import android.os.Bundle
import android.provider.DocumentsContract
import android.provider.Settings
import java.io.File
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import org.json.JSONArray
import org.json.JSONObject

class MainActivity : FlutterActivity() {
    private val CHANNEL = "top.zhiyicy.zhiyi/native"
    private var channel: MethodChannel? = null
    private var folderResult: MethodChannel.Result? = null
    private var fileResult: MethodChannel.Result? = null
    private var permResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
        channel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "status" -> result.success(mapOf(
                    "notificationListener" to notifListenerEnabled(),
                    "overlay" to Settings.canDrawOverlays(this),
                    "notifications" to hasNotifPermission(),
                    "nfc" to (NfcAdapter.getDefaultAdapter(this)?.isEnabled ?: false),
                    "widget" to hasWidget(),
                    "shareTarget" to hasShareTarget(),
                ))
                "hasNotificationPermission" -> result.success(hasNotifPermission())
                "requestNotificationPermission" -> {
                    if (hasNotifPermission()) {
                        result.success(true)
                    } else {
                        permResult?.success(false)
                        permResult = result
                        requestPermissions(
                            arrayOf(Manifest.permission.POST_NOTIFICATIONS), 7003)
                    }
                }
                "openNotificationListener" -> {
                    startActivity(Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS))
                    result.success(true)
                }
                "openOverlay" -> {
                    startActivity(Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                        Uri.parse("package:$packageName")))
                    result.success(true)
                }
                "notify" -> {
                    notifyLocal(
                        call.argument<String>("title") ?: "知忆",
                        call.argument<String>("body") ?: "")
                    result.success(true)
                }
                "pendingShares" -> result.success(pendingStrings("zy_shares"))
                "pendingSharedFiles" -> result.success(pendingFileMaps())
                "clearPendingSharedFiles" -> {
                    getSharedPreferences("zy_pending", MODE_PRIVATE).edit()
                        .putString("zy_share_files", "[]").apply()
                    result.success(true)
                }
                "clearPendingShares" -> {
                    getSharedPreferences("zy_pending", MODE_PRIVATE).edit()
                        .putString("zy_shares", "[]").apply()
                    result.success(true)
                }
                "pendingNotifications" -> result.success(drainNotificationDb() + pendingMaps("zy_notifs"))
                "clearPendingNotifications" -> {
                    getSharedPreferences("zy_pending", MODE_PRIVATE).edit()
                        .putString("zy_notifs", "[]").apply()
                    result.success(true)
                }
                "startFloating" -> {
                    if (!Settings.canDrawOverlays(this)) {
                        result.success(false)
                    } else {
                        startService(Intent(this, ZyFloatingService::class.java))
                        result.success(true)
                    }
                }
                "stopFloating" -> {
                    stopService(Intent(this, ZyFloatingService::class.java))
                    result.success(true)
                }
                "pickFolder" -> {
                    folderResult?.success(null)
                    folderResult = result
                    val intent = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE)
                    intent.addFlags(
                        Intent.FLAG_GRANT_READ_URI_PERMISSION or
                            Intent.FLAG_GRANT_WRITE_URI_PERMISSION or
                            Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION
                    )
                    startActivityForResult(intent, 7001)
                }
                "getSafFolder" -> result.success(safInfo())
                "clearSafFolder" -> {
                    getSharedPreferences("zy_saf", MODE_PRIVATE).edit().clear().apply()
                    result.success(true)
                }
                "pickTextFile" -> {
                    fileResult?.success(null)
                    fileResult = result
                    val intent = Intent(Intent.ACTION_OPEN_DOCUMENT)
                    intent.addCategory(Intent.CATEGORY_OPENABLE)
                    intent.type = "application/json"
                    intent.putExtra(
                        Intent.EXTRA_MIME_TYPES,
                        arrayOf("application/json", "text/plain", "application/octet-stream")
                    )
                    startActivityForResult(intent, 7002)
                }
                "writeTextToSaf" -> {
                    val name = call.argument<String>("name") ?: "zhiyi-backup.json"
                    val content = call.argument<String>("content") ?: ""
                    result.success(writeSaf(name, content))
                }
                else -> result.notImplemented()
            }
        }
        handleShare(intent)
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        handleShare(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        handleShare(intent)
    }

    private fun hasNotifPermission(): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) ==
                PackageManager.PERMISSION_GRANTED
        } else {
            true
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == 7003) {
            val r = permResult
            permResult = null
            r?.success(grantResults.isNotEmpty() &&
                grantResults[0] == PackageManager.PERMISSION_GRANTED)
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == 7002) {
            val fr = fileResult
            fileResult = null
            if (resultCode == android.app.Activity.RESULT_OK && data?.data != null) {
                val uri = data.data!!
                val name = uri.lastPathSegment ?: "backup.json"
                val content = try {
                    contentResolver.openInputStream(uri)?.bufferedReader()?.use {
                        it.readText()
                    } ?: ""
                } catch (_: Exception) {
                    ""
                }
                fr?.success(mapOf("name" to name, "content" to content))
            } else {
                fr?.success(null)
            }
        }
        if (requestCode == 7001) {
            val r = folderResult
            folderResult = null
            if (resultCode == android.app.Activity.RESULT_OK && data?.data != null) {
                val uri = data.data!!
                try {
                    contentResolver.takePersistableUriPermission(
                        uri,
                        Intent.FLAG_GRANT_READ_URI_PERMISSION or
                            Intent.FLAG_GRANT_WRITE_URI_PERMISSION
                    )
                } catch (_: Exception) {
                }
                val name = uri.lastPathSegment ?: uri.toString()
                getSharedPreferences("zy_saf", MODE_PRIVATE).edit()
                    .putString("uri", uri.toString())
                    .putString("name", name)
                    .apply()
                r?.success(mapOf("uri" to uri.toString(), "name" to name))
            } else {
                r?.success(null)
            }
        }
    }

    private fun safInfo(): Map<String, String>? {
        val sp = getSharedPreferences("zy_saf", MODE_PRIVATE)
        val uri = sp.getString("uri", null) ?: return null
        return mapOf("uri" to uri, "name" to (sp.getString("name", "") ?: ""))
    }

    private fun writeSaf(name: String, content: String): String? {
        val sp = getSharedPreferences("zy_saf", MODE_PRIVATE)
        val uriStr = sp.getString("uri", null) ?: return null
        return try {
            val treeUri = Uri.parse(uriStr)
            val parentId = DocumentsContract.getTreeDocumentId(treeUri)
            val parentDoc = DocumentsContract.buildDocumentUriUsingTree(treeUri, parentId)
            val docUri = DocumentsContract.createDocument(
                contentResolver, parentDoc, "application/json", name) ?: return null
            contentResolver.openOutputStream(docUri)?.use {
                it.write(content.toByteArray(Charsets.UTF_8))
            }
            docUri.toString()
        } catch (_: Exception) {
            null
        }
    }

    private fun handleShare(intent: Intent?) {
        if (intent == null) return
        val action = intent.action ?: return
        if (action == "android.nfc.action.NDEF_DISCOVERED") {
            handleNdef(intent)
            return
        }
        if (action != Intent.ACTION_SEND && action != Intent.ACTION_SEND_MULTIPLE) return
        val type = intent.type ?: ""
        if (type.startsWith("text/")) {
            val text = intent.getCharSequenceExtra(Intent.EXTRA_TEXT)?.toString() ?: return
            if (text.isBlank()) return
            addPending("zy_shares", text)
            try {
                channel?.invokeMethod("shareIncoming", text)
            } catch (_: Exception) {
            }
            return
        }
        val uris = ArrayList<Uri>()
        if (action == Intent.ACTION_SEND_MULTIPLE) {
            val list = intent.getParcelableArrayListExtra<Uri>(Intent.EXTRA_STREAM)
            if (list != null) uris.addAll(list)
        } else {
            @Suppress("DEPRECATION")
            val u = intent.getParcelableExtra<Uri>(Intent.EXTRA_STREAM)
            if (u != null) uris.add(u)
        }
        if (uris.isEmpty()) {
            val clip = intent.clipData
            if (clip != null) {
                for (i in 0 until clip.itemCount) {
                    clip.getItemAt(i).uri?.let { uris.add(it) }
                }
            }
        }
        for (u in uris.take(5)) {
            try {
                val name = displayName(u)
                val dir = File(filesDir, "incoming").apply { mkdirs() }
                val dest = File(dir, "${System.currentTimeMillis()}_$name")
                contentResolver.openInputStream(u)?.use { input ->
                    dest.outputStream().use { output -> input.copyTo(output) }
                }
                addPendingFile(dest.absolutePath, name, type)
            } catch (_: Exception) {
            }
        }
    }

    private fun displayName(uri: Uri): String {
        try {
            contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
                ?.use { c ->
                    if (c.moveToFirst()) {
                        val n = c.getString(0)
                        if (!n.isNullOrBlank()) return n.replace("/", "_")
                    }
                }
        } catch (_: Exception) {
        }
        return "share_${System.currentTimeMillis()}"
    }

    private fun handleNdef(intent: Intent) {
        try {
            @Suppress("DEPRECATION")
            val msgs = intent.getParcelableArrayExtra(NfcAdapter.EXTRA_NDEF_MESSAGES)
                ?: return
            val sb = StringBuilder()
            for (m in msgs) {
                val msg = m as? NdefMessage ?: continue
                for (rec in msg.records) {
                    try {
                        rec.toUri()?.let { sb.append(it.toString()).append("\n") }
                    } catch (_: Exception) {
                    }
                    try {
                        val text = String(rec.payload ?: ByteArray(0), Charsets.UTF_8).trim()
                        if (text.isNotEmpty()) sb.append(text).append("\n")
                    } catch (_: Exception) {
                    }
                }
            }
            val text = sb.toString().trim()
            if (text.isEmpty()) return
            addPending("zy_shares", text)
            try {
                channel?.invokeMethod("shareIncoming", text)
            } catch (_: Exception) {
            }
        } catch (_: Exception) {
        }
    }

    private fun addPendingFile(path: String, name: String, mime: String) {
        val sp = getSharedPreferences("zy_pending", MODE_PRIVATE)
        val arr = JSONArray(sp.getString("zy_share_files", "[]"))
        val o = JSONObject()
        o.put("path", path)
        o.put("name", name)
        o.put("mime", mime)
        arr.put(o)
        while (arr.length() > 20) arr.remove(0)
        sp.edit().putString("zy_share_files", arr.toString()).apply()
        try {
            channel?.invokeMethod("shareIncoming", name)
        } catch (_: Exception) {
        }
    }

    private fun pendingFileMaps(): List<Map<String, String>> {
        val sp = getSharedPreferences("zy_pending", MODE_PRIVATE)
        val arr = JSONArray(sp.getString("zy_share_files", "[]"))
        val out = ArrayList<Map<String, String>>()
        for (i in 0 until arr.length()) {
            val o = arr.optJSONObject(i) ?: continue
            out.add(mapOf(
                "path" to o.optString("path"),
                "name" to o.optString("name"),
                "mime" to o.optString("mime"),
            ))
        }
        return out
    }

    private fun notifyLocal(title: String, body: String) {
        try {
            val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            val id = "zy_alerts"
            val builder: Notification.Builder
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                if (nm.getNotificationChannel(id) == null) {
                    nm.createNotificationChannel(
                        NotificationChannel(id, "知忆提醒", NotificationManager.IMPORTANCE_DEFAULT))
                }
                builder = Notification.Builder(this, id)
            } else {
                builder = Notification.Builder(this)
            }
            val pi = PendingIntent.getActivity(
                this, 1, Intent(this, MainActivity::class.java),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
            builder.setSmallIcon(android.R.drawable.ic_dialog_info)
                .setContentTitle(title)
                .setContentText(body)
                .setAutoCancel(true)
                .setContentIntent(pi)
            nm.notify((System.currentTimeMillis() % 100000).toInt(), builder.build())
        } catch (_: Exception) {
        }
    }

    private fun hasWidget(): Boolean {
        return try {
            packageManager.getReceiverInfo(
                ComponentName(this, ZyWidgetProvider::class.java), 0)
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun hasShareTarget(): Boolean {
        return try {
            val intent = Intent(Intent.ACTION_SEND).apply { type = "text/plain" }
            packageManager.queryIntentActivities(intent, 0).any {
                it.activityInfo.packageName == packageName
            }
        } catch (_: Exception) {
            false
        }
    }

    private fun notifListenerEnabled(): Boolean {
        val flat = Settings.Secure.getString(contentResolver,
            "enabled_notification_listeners") ?: return false
        val cn = ComponentName(this, ZyNotificationListener::class.java)
        return flat.contains(cn.flattenToString()) ||
            flat.contains(packageName + "/" + ZyNotificationListener::class.java.name)
    }

    private fun addPending(key: String, text: String) {
        val sp = getSharedPreferences("zy_pending", MODE_PRIVATE)
        val arr = JSONArray(sp.getString(key, "[]"))
        arr.put(text)
        while (arr.length() > 50) arr.remove(0)
        sp.edit().putString(key, arr.toString()).apply()
    }

    private fun pendingStrings(key: String): List<String> {
        val sp = getSharedPreferences("zy_pending", MODE_PRIVATE)
        val arr = JSONArray(sp.getString(key, "[]"))
        val out = ArrayList<String>()
        for (i in 0 until arr.length()) out.add(arr.optString(i))
        return out
    }

    private fun drainNotificationDb(): List<Map<String, String>> {
        val out = ArrayList<Map<String, String>>()
        try {
            val db = openOrCreateDatabase("zy_notifs.db", MODE_PRIVATE, null)
            db.execSQL("CREATE TABLE IF NOT EXISTS notifs(id INTEGER PRIMARY KEY AUTOINCREMENT, app TEXT, title TEXT, text TEXT, ts INTEGER)")
            val c = db.rawQuery("SELECT app,title,text FROM notifs ORDER BY id ASC LIMIT 200", null)
            while (c.moveToNext()) {
                out.add(mapOf(
                    "app" to (c.getString(0) ?: ""),
                    "title" to (c.getString(1) ?: ""),
                    "text" to (c.getString(2) ?: ""),
                ))
            }
            c.close()
            db.execSQL("DELETE FROM notifs")
            db.close()
        } catch (_: Exception) {
        }
        return out
    }

    private fun pendingMaps(key: String): List<Map<String, String>> {
        val sp = getSharedPreferences("zy_pending", MODE_PRIVATE)
        val arr = JSONArray(sp.getString(key, "[]"))
        val out = ArrayList<Map<String, String>>()
        for (i in 0 until arr.length()) {
            val o = arr.optJSONObject(i) ?: continue
            out.add(mapOf(
                "app" to o.optString("app"),
                "title" to o.optString("title"),
                "text" to o.optString("text"),
            ))
        }
        return out
    }
}
