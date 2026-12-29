import 'dart:async';

import 'package:shared_preferences/shared_preferences.dart';

import '../db/zy_db.dart';
import '../platform/platform_bridge.dart';

/// 定时简报：每天一次（周一为周报），发本地通知；仅在 App 进程存活时触发
class BriefService {
  BriefService._();
  static Timer? _timer;

  static void startScheduler() {
    _timer ??= Timer.periodic(const Duration(minutes: 30), (_) => maybeNotify());
    maybeNotify();
  }

  static Future<void> maybeNotify() async {
    try {
      final sp = await SharedPreferences.getInstance();
      if (sp.getBool('zy_auto_brief') != true) return;
      final now = DateTime.now();
      final today = '${now.year}-${now.month}-${now.day}';
      if (sp.getString('zy_brief_last') == today) return;
      final raw = ZyDb.instance.raw;
      if (raw == null) return;
      final weekly = now.weekday == 1;
      final start = weekly
          ? DateTime(now.year, now.month, now.day)
              .subtract(const Duration(days: 7))
          : DateTime(now.year, now.month, now.day);
      final since = start.millisecondsSinceEpoch;
      int count(String sql) {
        try {
          final r = raw.select(sql, [ZyDb.instance.repoId, since]);
          return (r.first['c'] as int?) ?? 0;
        } catch (_) {
          return 0;
        }
      }

      final events = count(
          'SELECT COUNT(*) AS c FROM events WHERE repo_id=? AND ts>=?');
      final memories = count(
          "SELECT COUNT(*) AS c FROM memory_items WHERE repo_id=? AND status='active' AND ts>=?");
      final todos = count(
          'SELECT COUNT(*) AS c FROM todos WHERE repo_id=? AND done=0 AND ts>=?');
      final title = weekly ? '本周简报' : '今日简报';
      await PlatformBridge.notifyLocal(
          title, '新增事件 $events · 记忆 $memories · 待办 $todos');
      await sp.setString('zy_brief_last', today);
    } catch (_) {}
  }
}
