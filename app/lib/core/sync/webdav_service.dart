import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../backup/backup_service.dart';

class WebDavResult {
  final bool ok;
  final String? data;
  final String? error;

  const WebDavResult({required this.ok, this.data, this.error});
}

/// WebDAV 云备份：手动上传/恢复 + 自动上传 + 冲突检测（按云端 ts 与上次同步 ts 比较）
class WebDavService {
  WebDavService._();

  static const _storage = FlutterSecureStorage();
  static const _autoKey = 'zy_webdav_auto';
  static const _lastTsKey = 'zy_webdav_last_ts';
  static const _encKey = 'zy_webdav_enc_pass';
  static const _lastAutoKey = 'zy_webdav_last_auto';

  static Future<Map<String, String>> config() async {
    final sp = await SharedPreferences.getInstance();
    var pass = '';
    try {
      pass = (await _storage.read(key: 'zy_webdav_pass')) ?? '';
    } catch (_) {}
    return {
      'url': sp.getString('zy_webdav_url') ?? '',
      'user': sp.getString('zy_webdav_user') ?? '',
      'pass': pass,
    };
  }

  static Future<void> save(
      {required String url,
      required String user,
      required String pass,
      String? encPass}) async {
    final sp = await SharedPreferences.getInstance();
    await sp.setString('zy_webdav_url', url.trim());
    await sp.setString('zy_webdav_user', user.trim());
    try {
      await _storage.write(key: 'zy_webdav_pass', value: pass);
      if (encPass != null) {
        if (encPass.trim().isEmpty) {
          await _storage.delete(key: _encKey);
        } else {
          await _storage.write(key: _encKey, value: encPass.trim());
        }
      }
    } catch (_) {}
  }

  static Future<String> encPass() async {
    try {
      return (await _storage.read(key: _encKey)) ?? '';
    } catch (_) {
      return '';
    }
  }

  static Future<bool> autoEnabled() async {
    final sp = await SharedPreferences.getInstance();
    return sp.getBool(_autoKey) ?? false;
  }

  static Future<void> setAuto(bool v) async {
    final sp = await SharedPreferences.getInstance();
    await sp.setBool(_autoKey, v);
  }

  static Future<int> _lastTs() async {
    final sp = await SharedPreferences.getInstance();
    return sp.getInt(_lastTsKey) ?? 0;
  }

  static Future<void> _setLastTs(int ts) async {
    final sp = await SharedPreferences.getInstance();
    await sp.setInt(_lastTsKey, ts);
  }

  static int? _tsOf(String raw) {
    try {
      final m = jsonDecode(raw);
      if (m is Map && m['ts'] is num) return (m['ts'] as num).toInt();
    } catch (_) {}
    return null;
  }

  static String _norm(String u) {
    var x = u.trim();
    while (x.endsWith('/')) {
      x = x.substring(0, x.length - 1);
    }
    return x;
  }

  static Uri _uri(Map<String, String> c) =>
      Uri.parse('${_norm(c['url'] ?? '')}/zhiyi-backup.json');

  static Map<String, String> _headers(Map<String, String> c) => {
        'Authorization':
            'Basic ${base64Encode(utf8.encode('${c['user'] ?? ''}:${c['pass'] ?? ''}'))}',
        'Content-Type': 'application/json; charset=utf-8',
      };

  static Future<http.Response?> _get(Map<String, String> c) async {
    try {
      return await http
          .get(_uri(c), headers: _headers(c))
          .timeout(const Duration(seconds: 30));
    } catch (_) {
      return null;
    }
  }

  static Future<WebDavResult> upload(String content, {bool force = false}) async {
    final c = await config();
    if ((c['url'] ?? '').isEmpty) {
      return const WebDavResult(ok: false, error: '还没有配置 WebDAV');
    }
    if (!force) {
      final remote = await _get(c);
      if (remote != null &&
          remote.statusCode >= 200 &&
          remote.statusCode < 300) {
        final rts = _tsOf(utf8.decode(remote.bodyBytes));
        final last = await _lastTs();
        if (rts != null && rts > last) {
          return const WebDavResult(
              ok: false,
              data: 'conflict',
              error: '云端有更新的备份，继续上传会覆盖它');
        }
      }
    }
    try {
      final resp = await http
          .put(_uri(c), headers: _headers(c), body: utf8.encode(content))
          .timeout(const Duration(seconds: 30));
      if (resp.statusCode >= 200 && resp.statusCode < 300) {
        await _setLastTs(_tsOf(content) ?? DateTime.now().millisecondsSinceEpoch);
        return const WebDavResult(ok: true);
      }
      return WebDavResult(ok: false, error: '上传失败：HTTP ${resp.statusCode}');
    } catch (_) {
      return const WebDavResult(ok: false, error: '连不上 WebDAV，检查地址/网络');
    }
  }

  static Future<WebDavResult> download() async {
    final c = await config();
    if ((c['url'] ?? '').isEmpty) {
      return const WebDavResult(ok: false, error: '还没有配置 WebDAV');
    }
    final resp = await _get(c);
    if (resp == null) {
      return const WebDavResult(ok: false, error: '连不上 WebDAV，检查地址/网络');
    }
    if (resp.statusCode >= 200 && resp.statusCode < 300) {
      final data = utf8.decode(resp.bodyBytes);
      final ts = _tsOf(data);
      if (ts != null) await _setLastTs(ts);
      return WebDavResult(ok: true, data: data);
    }
    if (resp.statusCode == 404) {
      return const WebDavResult(ok: false, error: '云端还没有备份文件');
    }
    return WebDavResult(ok: false, error: '下载失败：HTTP ${resp.statusCode}');
  }

  /// 自动上传（若开启）：24 小时内最多一次；配置了口令则加密上传；遇冲突不覆盖云端
  static Future<WebDavResult> maybeAutoUpload() async {
    if (!await autoEnabled()) return const WebDavResult(ok: true);
    final c = await config();
    if ((c['url'] ?? '').isEmpty) {
      return const WebDavResult(ok: false, error: '还没有配置 WebDAV');
    }
    try {
      final sp = await SharedPreferences.getInstance();
      final last = sp.getInt(_lastAutoKey) ?? 0;
      final now = DateTime.now().millisecondsSinceEpoch;
      if (now - last < const Duration(hours: 24).inMilliseconds) {
        return const WebDavResult(ok: true);
      }
      final ep = await encPass();
      final content = ep.isNotEmpty
          ? await BackupService.exportEncryptedJson(ep)
          : await BackupService.exportJsonString();
      final r = await upload(content);
      if (r.ok) await sp.setInt(_lastAutoKey, now);
      return r;
    } catch (_) {
      return const WebDavResult(ok: false, error: '自动上传没成功');
    }
  }
}
