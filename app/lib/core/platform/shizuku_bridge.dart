import 'package:shizuku_api/shizuku_api.dart';

/// Shizuku（ADB/root 授权）桥接：仅用于高级自动化节点
class ShizukuBridge {
  ShizukuBridge._();
  static final ShizukuApi _api = ShizukuApi();

  static Future<Map<String, dynamic>> status() async {
    var installed = false, running = false, permission = false;
    try {
      installed = await _api.isShizukuInstalled() ?? false;
    } catch (_) {}
    try {
      running = await _api.pingBinder() ?? false;
    } catch (_) {}
    if (running) {
      try {
        permission = await _api.checkPermission() ?? false;
      } catch (_) {}
    }
    return {
      'installed': installed,
      'running': running,
      'permission': permission,
    };
  }

  static Future<bool> ensurePermission() async {
    try {
      final has = await _api.checkPermission() ?? false;
      if (has) return true;
      return (await _api.requestPermission()) == true;
    } catch (_) {
      return false;
    }
  }

  static Future<String?> run(String command) async {
    try {
      if (!await ensurePermission()) return null;
      return await _api.runCommand(command);
    } catch (_) {
      return null;
    }
  }

  static Future<void> openShizuku() async {
    try {
      await _api.openShizukuApp();
    } catch (_) {}
  }
}
