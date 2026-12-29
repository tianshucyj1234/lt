import 'package:flutter/services.dart';

/// Kotlin 平台通道：分享 / 通知监听 / 悬浮球 / 权限状态
class PlatformBridge {
  PlatformBridge._();

  static const MethodChannel _ch = MethodChannel('top.zhiyicy.zhiyi/native');

  static Future<Map<String, dynamic>> status() async {
    try {
      final r = await _ch.invokeMethod('status');
      if (r is Map) return Map<String, dynamic>.from(r);
    } catch (_) {}
    return <String, dynamic>{};
  }

  static Future<void> openNotificationListener() async {
    try {
      await _ch.invokeMethod('openNotificationListener');
    } catch (_) {}
  }

  static Future<bool> hasNotificationPermission() async {
    try {
      final r = await _ch.invokeMethod('hasNotificationPermission');
      return r == true;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> requestNotificationPermission() async {
    try {
      final r = await _ch.invokeMethod('requestNotificationPermission');
      return r == true;
    } catch (_) {
      return false;
    }
  }

  static Future<void> openOverlay() async {
    try {
      await _ch.invokeMethod('openOverlay');
    } catch (_) {}
  }

  static Future<void> notifyLocal(String title, String body) async {
    try {
      await _ch.invokeMethod('notify', {'title': title, 'body': body});
    } catch (_) {}
  }

  static Future<List<String>> pendingShares() async {
    try {
      final r = await _ch.invokeMethod('pendingShares');
      if (r is List) return r.map((e) => '$e').toList();
    } catch (_) {}
    return const [];
  }

  static Future<List<Map<String, String>>> pendingSharedFiles() async {
    try {
      final r = await _ch.invokeMethod('pendingSharedFiles');
      if (r is List) {
        return r.map((e) {
          final m = e as Map;
          return {
            'path': '${m['path'] ?? ''}',
            'name': '${m['name'] ?? ''}',
            'mime': '${m['mime'] ?? ''}',
          };
        }).toList();
      }
    } catch (_) {}
    return const [];
  }

  static Future<void> clearPendingSharedFiles() async {
    try {
      await _ch.invokeMethod('clearPendingSharedFiles');
    } catch (_) {}
  }

  static Future<void> clearPendingShares() async {
    try {
      await _ch.invokeMethod('clearPendingShares');
    } catch (_) {}
  }

  static Future<List<Map<String, String>>> pendingNotifications() async {
    try {
      final r = await _ch.invokeMethod('pendingNotifications');
      if (r is List) {
        return r.map((e) {
          final m = e as Map;
          return {
            'app': '${m['app'] ?? ''}',
            'title': '${m['title'] ?? ''}',
            'text': '${m['text'] ?? ''}',
          };
        }).toList();
      }
    } catch (_) {}
    return const [];
  }

  static Future<void> clearPendingNotifications() async {
    try {
      await _ch.invokeMethod('clearPendingNotifications');
    } catch (_) {}
  }

  static Future<bool> startFloating() async {
    try {
      final r = await _ch.invokeMethod('startFloating');
      return r == true;
    } catch (_) {
      return false;
    }
  }

  static Future<Map<String, String>?> pickFolder() async {
    try {
      final r = await _ch.invokeMethod('pickFolder');
      if (r is Map) {
        return {'uri': '${r['uri']}', 'name': '${r['name']}'};
      }
    } catch (_) {}
    return null;
  }

  static Future<Map<String, String>?> getSafFolder() async {
    try {
      final r = await _ch.invokeMethod('getSafFolder');
      if (r is Map) {
        return {'uri': '${r['uri']}', 'name': '${r['name']}'};
      }
    } catch (_) {}
    return null;
  }

  static Future<void> clearSafFolder() async {
    try {
      await _ch.invokeMethod('clearSafFolder');
    } catch (_) {}
  }

  static Future<Map<String, String>?> pickTextFile() async {
    try {
      final r = await _ch.invokeMethod('pickTextFile');
      if (r is Map) {
        return {
          'name': '${r['name'] ?? ''}',
          'content': '${r['content'] ?? ''}',
        };
      }
    } catch (_) {}
    return null;
  }

  static Future<String?> writeTextToSaf(String name, String content) async {
    try {
      final r = await _ch.invokeMethod('writeTextToSaf',
          {'name': name, 'content': content});
      return r is String ? r : null;
    } catch (_) {
      return null;
    }
  }

  static Future<void> stopFloating() async {
    try {
      await _ch.invokeMethod('stopFloating');
    } catch (_) {}
  }
}
