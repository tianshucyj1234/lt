import 'dart:async';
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
    double? pricePer1k,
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
      [id, db.repoId, name, base, adapter, model, '{}',
       pricePer1k != null && pricePer1k > 0
           ? jsonEncode({'price_per_1k': pricePer1k})
           : '{}',
       1, 'keystore:prv_$id', now],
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

  static void _audit(String model, String digest, int started, String status,
      String? detail,
      {String action = 'ai_chat'}) {
    final db = ZyDb.instance;
    final raw = db.raw;
    if (raw == null) return;
    try {
      final now = DateTime.now().millisecondsSinceEpoch;
      raw.execute(
        'INSERT INTO audit_logs(id, repo_id, ts, actor, action, input_digest, '
        'output_digest, model, duration_ms, status, detail) '
        'VALUES(?,?,?,?,?,?,?,?,?,?,?)',
        [db.newId('aud'), db.repoId, now, 'ai', action, digest, null,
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

  /// 测试连接
  static Future<String> test(ProviderInfo p) async {
    final key = await _apiKey(p.id);
    final uri = Uri.tryParse('${_normalize(p.baseUrl)}/models');
    if (uri == null || !uri.hasScheme) {
      return '地址不对：请填写完整的 http(s) 地址';
    }
    final headers = <String, String>{
      'Content-Type': 'application/json',
      if (p.adapter == 'anthropic') ...{
        'x-api-key': key,
        'anthropic-version': '2023-06-01'
      } else if (p.adapter == 'gemini') ...{
        'x-goog-api-key': key
      } else
        'Authorization': 'Bearer $key',
    };
    try {
      final resp = await http
          .get(uri, headers: headers)
          .timeout(const Duration(seconds: 15));
      if (resp.statusCode >= 200 && resp.statusCode < 300) return '连接成功';
      if (resp.statusCode == 401 || resp.statusCode == 403) {
        return '密钥不对或没有权限';
      }
      return '连上了，但返回 ${resp.statusCode}（检查地址/模型）';
    } catch (_) {
      return '连不上这个地址，检查网络或 Base URL';
    }
  }

  static double _pricePer1k(String model) {
    final m = model.toLowerCase();
    if (m.contains('deepseek')) return 0.002;
    if (m.contains('gpt-4o-mini')) return 0.0008;
    if (m.contains('qwen')) return 0.001;
    if (m.contains('claude')) return 0.02;
    if (m.contains('gemini')) return 0.001;
    if (m.contains('gpt-4o')) return 0.01;
    return 0.0;
  }

  static String _detail(int inTok, int outTok, String model,
      [double? customPrice]) {
    if (inTok + outTok == 0) return '';
    final cost =
        (inTok + outTok) * (customPrice ?? _pricePer1k(model)) / 1000.0;
    return 'tokens in=$inTok out=$outTok · 参考费用≈¥${cost.toStringAsFixed(5)}（以官方账单为准）';
  }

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
    final adapter = '${row['adapter'] ?? 'openai'}';
    final key = await _apiKey(providerId);
    final started = DateTime.now().millisecondsSinceEpoch;
    var customPrice = 0.0;
    try {
      final ex = jsonDecode('${row['extra_json'] ?? '{}'}');
      if (ex is Map && ex['price_per_1k'] is num) {
        customPrice = (ex['price_per_1k'] as num).toDouble();
      }
    } catch (_) {}
    final digest = sha256.convert(utf8.encode(prompt)).toString();
    try {
      _ChatOut out;
      if (adapter == 'anthropic') {
        out = await _chatAnthropic(base, model, key, prompt, system);
      } else if (adapter == 'gemini') {
        out = await _chatGemini(base, model, key, prompt, system);
      } else {
        out = await _chatOpenAi(base, model, key, prompt, system);
      }
      _audit(model, digest, started, 'ok',
          _detail(out.inTok, out.outTok, model, customPrice > 0 ? customPrice : null));
      return out.text;
    } catch (e) {
      _audit(model, digest, started, 'failed',
          e is StateError ? e.message : '$e');
      rethrow;
    }
  }

  static Future<_ChatOut> _chatOpenAi(String base, String model, String key,
      String prompt, String? system) async {
    final uri = Uri.tryParse('$base/chat/completions');
    if (uri == null) throw StateError('模型地址不对');
    final messages = <Map<String, String>>[
      if (system != null && system.isNotEmpty)
        {'role': 'system', 'content': system},
      {'role': 'user', 'content': prompt},
    ];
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
      throw StateError('模型返回 ${resp.statusCode}');
    }
    final data = jsonDecode(utf8.decode(resp.bodyBytes));
    if (data is Map &&
        data['choices'] is List &&
        (data['choices'] as List).isNotEmpty) {
      final c = (data['choices'] as List).first;
      if (c is Map && c['message'] is Map) {
        final usage = data['usage'];
        final inTok = usage is Map
            ? ((usage['prompt_tokens'] as num?)?.toInt() ?? 0)
            : 0;
        final outTok = usage is Map
            ? ((usage['completion_tokens'] as num?)?.toInt() ?? 0)
            : 0;
        return _ChatOut(
            '${(c['message'] as Map)['content'] ?? ''}'.trim(), inTok, outTok);
      }
    }
    throw StateError('模型返回格式不认识');
  }

  static Future<_ChatOut> _chatAnthropic(String base, String model, String key,
      String prompt, String? system) async {
    final uri = Uri.tryParse('$base/messages');
    if (uri == null) throw StateError('模型地址不对');
    final resp = await http
        .post(uri,
            headers: {
              'x-api-key': key,
              'anthropic-version': '2023-06-01',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({
              'model': model,
              'max_tokens': 1024,
              'messages': [
                {'role': 'user', 'content': prompt}
              ],
              if (system != null && system.isNotEmpty) 'system': system,
            }))
        .timeout(const Duration(seconds: 60));
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      throw StateError('模型返回 ${resp.statusCode}');
    }
    final data = jsonDecode(utf8.decode(resp.bodyBytes));
    if (data is Map && data['content'] is List) {
      final text = (data['content'] as List)
          .whereType<Map>()
          .where((e) => '${e['type']}' == 'text')
          .map((e) => '${e['text'] ?? ''}')
          .join('');
      final usage = data['usage'];
      final inTok = usage is Map
          ? ((usage['input_tokens'] as num?)?.toInt() ?? 0)
          : 0;
      final outTok = usage is Map
          ? ((usage['output_tokens'] as num?)?.toInt() ?? 0)
          : 0;
      return _ChatOut(text.trim(), inTok, outTok);
    }
    throw StateError('模型返回格式不认识');
  }

  static Future<_ChatOut> _chatGemini(String base, String model, String key,
      String prompt, String? system) async {
    final uri = Uri.tryParse('$base/models/$model:generateContent');
    if (uri == null) throw StateError('模型地址不对');
    final resp = await http
        .post(uri,
            headers: {
              'x-goog-api-key': key,
              'Content-Type': 'application/json',
            },
            body: jsonEncode({
              'contents': [
                {
                  'role': 'user',
                  'parts': [
                    {'text': prompt}
                  ]
                }
              ],
              if (system != null && system.isNotEmpty)
                'systemInstruction': {
                  'parts': [
                    {'text': system}
                  ]
                },
            }))
        .timeout(const Duration(seconds: 60));
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      throw StateError('模型返回 ${resp.statusCode}');
    }
    final data = jsonDecode(utf8.decode(resp.bodyBytes));
    if (data is Map && data['candidates'] is List) {
      final cands = data['candidates'] as List;
      if (cands.isNotEmpty && cands.first is Map) {
        final content = (cands.first as Map)['content'];
        if (content is Map && content['parts'] is List) {
          final text = (content['parts'] as List)
              .whereType<Map>()
              .map((e) => '${e['text'] ?? ''}')
              .join('');
          final usage = data['usageMetadata'];
          final inTok = usage is Map
              ? ((usage['promptTokenCount'] as num?)?.toInt() ?? 0)
              : 0;
          final outTok = usage is Map
              ? ((usage['candidatesTokenCount'] as num?)?.toInt() ?? 0)
              : 0;
          return _ChatOut(text.trim(), inTok, outTok);
        }
      }
    }
    throw StateError('模型返回格式不认识');
  }

  static Future<List<List<double>>> embed({
    required String providerId,
    required List<String> texts,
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
    final adapter = '${row['adapter'] ?? 'openai'}';
    final key = await _apiKey(providerId);
    final started = DateTime.now().millisecondsSinceEpoch;
    final digest = sha256.convert(utf8.encode(texts.join('\n'))).toString();
    try {
      final out = <List<double>>[];
      if (adapter == 'anthropic') {
        throw StateError('Anthropic 暂不支持 embedding');
      } else if (adapter == 'gemini') {
        for (final t in texts) {
          final uri = Uri.parse('$base/models/$model:embedContent');
          final resp = await http
              .post(uri,
                  headers: {
                    'x-goog-api-key': key,
                    'Content-Type': 'application/json',
                  },
                  body: jsonEncode({
                    'content': {
                      'parts': [
                        {'text': t}
                      ]
                    }
                  }))
              .timeout(const Duration(seconds: 60));
          if (resp.statusCode < 200 || resp.statusCode >= 300) {
            throw StateError('模型返回 ${resp.statusCode}');
          }
          final data = jsonDecode(utf8.decode(resp.bodyBytes));
          final emb = data is Map && data['embedding'] is Map
              ? (data['embedding'] as Map)['values']
              : null;
          if (emb is List) {
            out.add(emb.map((e) => (e as num).toDouble()).toList());
          } else {
            throw StateError('embedding 返回格式不认识');
          }
        }
      } else {
        final uri = Uri.parse('$base/embeddings');
        final resp = await http
            .post(uri,
                headers: {
                  'Authorization': 'Bearer $key',
                  'Content-Type': 'application/json',
                },
                body: jsonEncode({'model': model, 'input': texts}))
            .timeout(const Duration(seconds: 60));
        if (resp.statusCode < 200 || resp.statusCode >= 300) {
          throw StateError('模型返回 ${resp.statusCode}');
        }
        final data = jsonDecode(utf8.decode(resp.bodyBytes));
        final list = data is Map ? data['data'] : null;
        if (list is! List) throw StateError('embedding 返回格式不认识');
        final sorted = list.whereType<Map>().toList()
          ..sort((a, b) =>
              ((a['index'] as num?) ?? 0).compareTo((b['index'] as num?) ?? 0));
        for (final item in sorted) {
          final emb = item['embedding'];
          if (emb is List) {
            out.add(emb.map((e) => (e as num).toDouble()).toList());
          }
        }
      }
      _audit(model, digest, started, 'ok', 'embedding n=${out.length}',
          action: 'ai_embed');
      return out;
    } catch (e) {
      _audit(model, digest, started, 'failed',
          e is StateError ? e.message : '$e',
          action: 'ai_embed');
      rethrow;
    }
  }

  /// 流式输出：OpenAI / Anthropic / Gemini 原生 SSE
  static Stream<String> chatStream({
    required String providerId,
    required String prompt,
    String? system,
  }) async* {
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
    final adapter = '${row['adapter'] ?? 'openai'}';
    final base = _normalize('${row['base_url'] ?? ''}');
    final model = '${row['model'] ?? ''}';
    final key = await _apiKey(providerId);
    final started = DateTime.now().millisecondsSinceEpoch;
    final digest = sha256.convert(utf8.encode(prompt)).toString();
    final client = http.Client();
    var ok = false;
    try {
      http.StreamedResponse resp;
      if (adapter == 'anthropic') {
        final uri = Uri.tryParse('$base/messages');
        if (uri == null) throw StateError('模型地址不对');
        final req = http.Request('POST', uri)
          ..headers.addAll({
            'x-api-key': key,
            'anthropic-version': '2023-06-01',
            'Content-Type': 'application/json',
            'Accept': 'text/event-stream',
          })
          ..body = jsonEncode({
            'model': model,
            'max_tokens': 1024,
            'stream': true,
            'messages': [
              {'role': 'user', 'content': prompt}
            ],
            if (system != null && system.isNotEmpty) 'system': system,
          });
        resp = await client.send(req).timeout(const Duration(seconds: 60));
        if (resp.statusCode < 200 || resp.statusCode >= 300) {
          throw StateError('模型返回 ${resp.statusCode}');
        }
        await for (final line in resp.stream
            .transform(utf8.decoder)
            .transform(const LineSplitter())) {
          final t = line.trim();
          if (!t.startsWith('data:')) continue;
          final d = t.substring(5).trim();
          if (d.isEmpty) continue;
          try {
            final m = jsonDecode(d);
            if (m is Map && m['type'] == 'content_block_delta') {
              final delta = m['delta'];
              if (delta is Map) {
                final txt = '${delta['text'] ?? ''}';
                if (txt.isNotEmpty) yield txt;
              }
            }
          } catch (_) {}
        }
      } else if (adapter == 'gemini') {
        final uri = Uri.tryParse('$base/models/$model:streamGenerateContent?alt=sse');
        if (uri == null) throw StateError('模型地址不对');
        final req = http.Request('POST', uri)
          ..headers.addAll({
            'x-goog-api-key': key,
            'Content-Type': 'application/json',
          })
          ..body = jsonEncode({
            'contents': [
              {
                'role': 'user',
                'parts': [
                  {'text': prompt}
                ]
              }
            ],
            if (system != null && system.isNotEmpty)
              'systemInstruction': {
                'parts': [
                  {'text': system}
                ]
              },
          });
        resp = await client.send(req).timeout(const Duration(seconds: 60));
        if (resp.statusCode < 200 || resp.statusCode >= 300) {
          throw StateError('模型返回 ${resp.statusCode}');
        }
        await for (final line in resp.stream
            .transform(utf8.decoder)
            .transform(const LineSplitter())) {
          final t = line.trim();
          if (!t.startsWith('data:')) continue;
          final d = t.substring(5).trim();
          if (d.isEmpty || d == '[DONE]') continue;
          try {
            final m = jsonDecode(d);
            final cands = m is Map ? m['candidates'] : null;
            if (cands is List && cands.isNotEmpty) {
              final content = (cands.first as Map)['content'];
              if (content is Map && content['parts'] is List) {
                final txt = (content['parts'] as List)
                    .whereType<Map>()
                    .map((e) => '${e['text'] ?? ''}')
                    .join();
                if (txt.isNotEmpty) yield txt;
              }
            }
          } catch (_) {}
        }
      } else {
        final uri = Uri.tryParse('$base/chat/completions');
        if (uri == null) throw StateError('模型地址不对');
        final req = http.Request('POST', uri)
          ..headers.addAll({
            'Authorization': 'Bearer $key',
            'Content-Type': 'application/json',
            'Accept': 'text/event-stream',
          })
          ..body = jsonEncode({
            'model': model,
            'messages': [
              if (system != null && system.isNotEmpty)
                {'role': 'system', 'content': system},
              {'role': 'user', 'content': prompt},
            ],
            'temperature': 0.3,
            'stream': true,
          });
        resp = await client.send(req).timeout(const Duration(seconds: 60));
        if (resp.statusCode < 200 || resp.statusCode >= 300) {
          throw StateError('模型返回 ${resp.statusCode}');
        }
        await for (final line in resp.stream
            .transform(utf8.decoder)
            .transform(const LineSplitter())) {
          final t = line.trim();
          if (!t.startsWith('data:')) continue;
          final d = t.substring(5).trim();
          if (d == '[DONE]') break;
          if (d.isEmpty) continue;
          try {
            final m = jsonDecode(d);
            final choices = m is Map ? m['choices'] : null;
            if (choices is List && choices.isNotEmpty) {
              final delta = (choices.first as Map)['delta'];
              if (delta is Map) {
                final c = '${delta['content'] ?? ''}';
                if (c.isNotEmpty) yield c;
              }
            }
          } catch (_) {}
        }
      }
      ok = true;
    } finally {
      client.close();
      _audit(model, digest, started, ok ? 'ok' : 'failed',
          ok ? 'stream' : 'stream failed');
    }
  }
}

class _ChatOut {
  final String text;
  final int inTok;
  final int outTok;
  const _ChatOut(this.text, this.inTok, this.outTok);
}
