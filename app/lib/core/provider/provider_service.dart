import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import '../db/zy_db.dart';
import '../settings/app_settings.dart';

class ProviderInfo {
  final String id;
  final String name;
  final String baseUrl;
  final String model;
  final String adapter;

  const ProviderInfo({
    required this.id,
    required this.name,
    required this.baseUrl,
    required this.model,
    required this.adapter,
  });
}

/// BYOK 模型服务：API Key 经 Keystore 加密存储（flutter_secure_storage），
/// 不写入数据库明文字段；数据库只保存 secret_ref。
class ProviderService {
  ProviderService._();

  static const _storage = FlutterSecureStorage();

  static List<ProviderInfo> list() {
    final db = ZyDb.instance;
    final raw = db.raw;
    if (raw == null) return const [];
    try {
      final rows = raw.select(
          'SELECT id, name, base_url, model, adapter FROM providers '
          'WHERE repo_id = ? ORDER BY ts DESC',
          [db.repoId]);
      return rows
          .map((r) => ProviderInfo(
                id: '${r['id']}',
                name: '${r['name'] ?? ''}',
                baseUrl: '${r['base_url'] ?? ''}',
                model: '${r['model'] ?? ''}',
                adapter: '${r['adapter'] ?? 'openai'}',
              ))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  static String? firstId() {
    final l = list();
    return l.isEmpty ? null : l.first.id;
  }

  static Future<ProviderInfo> add({
    required String name,
    required String baseUrl,
    required String model,
    required String apiKey,
    String adapter = 'openai',
  }) async {
    final db = ZyDb.instance;
    final raw = db.raw;
    if (raw == null) throw StateError('数据库未就绪');
    final id = db.newId('prv');
    final now = DateTime.now().millisecondsSinceEpoch;
    final base = _normalize(baseUrl);
    raw.execute(
      'INSERT INTO providers(id, repo_id, name, base_url, adapter, model, '
      'caps_json, extra_json, enabled, secret_ref, ts) VALUES(?,?,?,?,?,?,?,?,?,?,?)',
      [id, db.repoId, name, base, adapter, model, '{}', '{}', 1,
       'keystore:prv_$id', now],
    );
    if (apiKey.isNotEmpty) {
      await _storage.write(key: 'prv_$id', value: apiKey);
    }
    db.logOp('provider', id, 'upsert', {'name': name, 'base_url': base, 'model': model});
    return ProviderInfo(
        id: id, name: name, baseUrl: base, model: model, adapter: adapter);
  }

  static Future<void> remove(String id) async {
    final db = ZyDb.instance;
    final raw = db.raw;
    if (raw == null) return;
    raw.execute('DELETE FROM providers WHERE id = ? AND repo_id = ?',
        [id, db.repoId]);
    try {
      await _storage.delete(key: 'prv_$id');
    } catch (_) {}
  }

  static Future<String> _apiKey(String id) async {
    try {
      return (await _storage.read(key: 'prv_$id')) ?? '';
    } catch (_) {
      return '';
    }
  }

  static void _audit(
      String model, String digest, int started, String status, String? detail) {
    final db = ZyDb.instance;
    final raw = db.raw;
    if (raw == null) return;
    try {
      final now = DateTime.now().millisecondsSinceEpoch;
      raw.execute(
        'INSERT INTO audit_logs(id, repo_id, ts, actor, action, input_digest, '
        'output_digest, model, duration_ms, status, detail) '
        'VALUES(?,?,?,?,?,?,?,?,?,?,?)',
        [db.newId('aud'), db.repoId, now, 'ai', 'ai_chat', digest, null,
         model, now - started, status, detail],
      );
    } catch (_) {}
  }

  static String _normalize(String base) {
    var b = base.trim();
    while (b.endsWith('/')) {
      b = b.substring(0, b.length - 1);
    }
    return b;
  }

  /// 测试连接：GET {base}/models
  static Future<String> test(ProviderInfo p) async {
    final key = await _apiKey(p.id);
    final uri = Uri.tryParse('${_normalize(p.baseUrl)}/models');
    if (uri == null || !uri.hasScheme) {
      return '地址不对：请填写完整的 http(s) 地址';
    }
    try {
      final resp = await http.get(uri, headers: {
        'Authorization': 'Bearer $key',
        'Content-Type': 'application/json',
      }).timeout(const Duration(seconds: 15));
      if (resp.statusCode >= 200 && resp.statusCode < 300) {
        return '连接成功';
      }
      if (resp.statusCode == 401 || resp.statusCode == 403) {
        return '密钥不对或没有权限';
      }
      return '连上了，但返回 ${resp.statusCode}（检查地址/模型）';
    } catch (_) {
      return '连不上这个地址，检查网络或 Base URL';
    }
  }

  /// 对话（OpenAI 兼容）：返回助手文本
  static Future<String> chat({
    required String providerId,
    required String prompt,
    String? system,
  }) async {
    if (AppSettings.instance.localOnly) {
      throw StateError('已开启仅本地模式，云端模型被禁止');
    }
    final db = ZyDb.instance;
    final raw = db.raw;
    if (raw == null) throw StateError('数据库未就绪');
    final rows = raw.select(
        'SELECT * FROM providers WHERE id = ? AND repo_id = ? LIMIT 1',
        [providerId, db.repoId]);
    if (rows.isEmpty) throw StateError('模型不存在');
    final row = rows.first;
    final base = _normalize('${row['base_url'] ?? ''}');
    final model = '${row['model'] ?? ''}';
    final key = await _apiKey(providerId);
    final uri = Uri.tryParse('$base/chat/completions');
    if (uri == null) throw StateError('模型地址不对');
    final messages = <Map<String, String>>[
      if (system != null && system.isNotEmpty)
        {'role': 'system', 'content': system},
      {'role': 'user', 'content': prompt},
    ];
    final started = DateTime.now().millisecondsSinceEpoch;
    final digest = sha256.convert(utf8.encode(prompt)).toString();
    try {
      final resp = await http
          .post(uri,
              headers: {
                'Authorization': 'Bearer $key',
                'Content-Type': 'application/json',
              },
              body: jsonEncode({
                'model': model,
                'messages': messages,
                'temperature': 0.3,
                'stream': false,
              }))
          .timeout(const Duration(seconds: 60));
      if (resp.statusCode < 200 || resp.statusCode >= 300) {
        _audit(model, digest, started, 'failed', 'HTTP ${resp.statusCode}');
        throw StateError('模型返回 ${resp.statusCode}');
      }
      final data = jsonDecode(utf8.decode(resp.bodyBytes));
      if (data is Map && data['choices'] is List && (data['choices'] as List).isNotEmpty) {
        final c = (data['choices'] as List).first;
        if (c is Map && c['message'] is Map) {
          _audit(model, digest, started, 'ok', null);
          return '${(c['message'] as Map)['content'] ?? ''}'.trim();
        }
      }
      _audit(model, digest, started, 'failed', '返回格式不认识');
      throw StateError('模型返回格式不认识');
    } catch (e) {
      if (e is! StateError) {
        _audit(model, digest, started, 'failed', '$e');
      }
      rethrow;
    }
  }
}
