import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class WebDavResult {
  final bool ok;
  final String? data;
  final String? error;

  const WebDavResult({required this.ok, this.data, this.error});
}

/// 手动云备份：WebDAV PUT/GET 一个 JSON 文件（用户自备地址/账号）
class WebDavService {
  WebDavService._();

  static const _storage = FlutterSecureStorage();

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
      {required String url, required String user, required String pass}) async {
    final sp = await SharedPreferences.getInstance();
    await sp.setString('zy_webdav_url', url.trim());
    await sp.setString('zy_webdav_user', user.trim());
    try {
      await _storage.write(key: 'zy_webdav_pass', value: pass);
    } catch (_) {}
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

  static Future<WebDavResult> upload(String content) async {
    final c = await config();
    if ((c['url'] ?? '').isEmpty) {
      return const WebDavResult(ok: false, error: '还没有配置 WebDAV');
    }
    try {
      final resp = await http
          .put(_uri(c), headers: _headers(c), body: utf8.encode(content))
          .timeout(const Duration(seconds: 30));
      if (resp.statusCode >= 200 && resp.statusCode < 300) {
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
    try {
      final resp = await http
          .get(_uri(c), headers: _headers(c))
          .timeout(const Duration(seconds: 30));
      if (resp.statusCode >= 200 && resp.statusCode < 300) {
        return WebDavResult(ok: true, data: utf8.decode(resp.bodyBytes));
      }
      if (resp.statusCode == 404) {
        return const WebDavResult(ok: false, error: '云端还没有备份文件');
      }
      return WebDavResult(ok: false, error: '下载失败：HTTP ${resp.statusCode}');
    } catch (_) {
      return const WebDavResult(ok: false, error: '连不上 WebDAV，检查地址/网络');
    }
  }
}
