import 'dart:math' as math;
import 'dart:typed_data';

import '../db/zy_db.dart';
import '../provider/provider_service.dart';
import '../settings/app_settings.dart';

/// 本地向量检索：哈希字符二元组 64 维向量 + 余弦相似度（不联网、不调用模型）
class MemoryVectorService {
  MemoryVectorService._();

  static const dim = 64;
  static const model = 'local-hash-64';

  static int _hash(String s) {
    var h = 0x811c9dc5;
    for (final c in s.codeUnits) {
      h ^= c;
      h = (h * 0x01000193) & 0x7fffffff;
    }
    return h;
  }

  static List<double> embed(String text) {
    final t = text.toLowerCase().replaceAll(
        RegExp(r'[^0-9A-Za-z\u4e00-\u9fa5]+'), ' ');
    final v = List<double>.filled(dim, 0);
    final parts = t.split(' ');
    for (final p in parts) {
      if (p.isEmpty) continue;
      for (var i = 0; i < p.length; i++) {
        final ch = p.substring(i, i + 1);
        final h0 = _hash(ch);
        v[h0 % dim] += ((h0 >> 8) & 1) == 0 ? 1.0 : -1.0;
        if (i + 1 < p.length) {
          final h = _hash(p.substring(i, i + 2));
          v[h % dim] += ((h >> 8) & 1) == 0 ? 1.0 : -1.0;
        }
      }
    }
    var norm = 0.0;
    for (final x in v) {
      norm += x * x;
    }
    norm = math.sqrt(norm);
    if (norm > 0) {
      for (var i = 0; i < dim; i++) {
        v[i] /= norm;
      }
    }
    return v;
  }

  static List<int> _encode(List<double> v) {
    final bd = ByteData(v.length * 4);
    for (var i = 0; i < v.length; i++) {
      bd.setFloat32(i * 4, v[i], Endian.little);
    }
    return bd.buffer.asUint8List();
  }

  static List<double> _decode(List<int> b) {
    final n = b.length ~/ 4;
    final v = List<double>.filled(n, 0);
    if (n == 0) return v;
    final bd = ByteData.sublistView(Uint8List.fromList(b));
    for (var i = 0; i < n; i++) {
      v[i] = bd.getFloat32(i * 4, Endian.little);
    }
    return v;
  }

  static double _cos(List<double> a, List<double> b) {
    var s = 0.0;
    final n = a.length < b.length ? a.length : b.length;
    for (var i = 0; i < n; i++) {
      s += a[i] * b[i];
    }
    return s;
  }

  static Future<int> indexAll({String? providerId}) async {
    final raw = ZyDb.instance.raw;
    if (raw == null) return 0;
    var n = 0;
    try {
      final rows = raw
          .select(
              "SELECT id, title, body FROM memory_items WHERE repo_id=? AND status='active'",
              [ZyDb.instance.repoId])
          .map((r) => Map<String, Object?>.from(r))
          .toList();
      final now = DateTime.now().millisecondsSinceEpoch;
      if (providerId != null) {
        final texts = rows
            .map((r) => '${r['title'] ?? ''} ${r['body'] ?? ''}')
            .toList();
        final emb = await ProviderService.embed(
            providerId: providerId, texts: texts);
        for (var i = 0; i < rows.length && i < emb.length; i++) {
          final v = emb[i];
          raw.execute(
            'INSERT OR REPLACE INTO embeddings(memory_id, repo_id, model, dim, vec, vec_norm, ts) '
            'VALUES(?,?,?,?,?,?,?)',
            [rows[i]['id'], ZyDb.instance.repoId, 'remote:$providerId',
             v.length, _encode(v), 1.0, now],
          );
          n++;
        }
        return n;
      }
      for (final r in rows) {
        final text = '${r['title'] ?? ''} ${r['body'] ?? ''}';
        final v = embed(text);
        raw.execute(
          'INSERT OR REPLACE INTO embeddings(memory_id, repo_id, model, dim, vec, vec_norm, ts) '
          'VALUES(?,?,?,?,?,?,?)',
          [r['id'], ZyDb.instance.repoId, model, v.length, _encode(v), 1.0, now],
        );
        n++;
      }
    } catch (_) {}
    return n;
  }

  static Future<List<Map<String, Object?>>> search(String query,
      {int limit = 8, String? providerId}) async {
    final raw = ZyDb.instance.raw;
    if (raw == null) return const [];
    List<double> q;
    if (providerId != null) {
      await indexAll(providerId: providerId);
      final emb = await ProviderService.embed(
          providerId: providerId, texts: [query]);
      q = emb.isEmpty ? embed(query) : emb.first;
    } else {
      await indexAll();
      q = embed(query);
    }
    final out = <Map<String, Object?>>[];
    try {
      final rows = raw
          .select(
              'SELECT e.vec, m.id, m.layer, m.title, m.body, m.ts, m.source_event_id '
              "FROM embeddings e JOIN memory_items m ON m.id=e.memory_id "
              "WHERE m.repo_id=? AND m.status='active' "
              'ORDER BY m.ts DESC LIMIT 500',
              [ZyDb.instance.repoId])
          .map((r) => Map<String, Object?>.from(r))
          .toList();
      for (final r in rows) {
        final vec = _decode((r['vec'] as List).cast<int>());
        if (vec.length != q.length) continue;
        final score = _cos(q, vec);
        if (score <= 0.05) continue;
        out.add({
          'id': r['id'],
          'layer': r['layer'],
          'title': r['title'],
          'body': r['body'],
          'ts': r['ts'],
          'source_event_id': r['source_event_id'],
          'score': score,
        });
      }
      out.sort((a, b) =>
          (b['score'] as double).compareTo(a['score'] as double));
      return out.take(limit).toList();
    } catch (_) {
      return const [];
    }
  }

}

/// 关键词 + 向量混合检索
class MemorySearchService {
  MemorySearchService._();

  static Future<List<Map<String, Object?>>> retrieve(String query,
      {int limit = 6}) async {
    final kw = ZyDb.instance.retrieveMemories(query, limit: limit * 2);
    List<Map<String, Object?>> vec = const [];
    final pid = AppSettings.instance.remoteEmbedding ? ProviderService.firstId() : null;
    if (pid != null) {
      try {
        vec = await MemoryVectorService.search(query,
            limit: limit * 2, providerId: pid);
      } catch (_) {
        vec = await MemoryVectorService.search(query, limit: limit * 2);
      }
    } else {
      vec = await MemoryVectorService.search(query, limit: limit * 2);
    }
    final merged = <String, Map<String, Object?>>{};
    for (var i = 0; i < kw.length; i++) {
      final m = Map<String, Object?>.from(kw[i]);
      m['score'] = 1.0 - i * 0.03;
      merged['${m['id']}'] = m;
    }
    for (final v in vec) {
      final id = '${v['id']}';
      final s = (v['score'] as num?)?.toDouble() ?? 0;
      if (merged.containsKey(id)) {
        merged[id]!['score'] =
            ((merged[id]!['score'] as num?)?.toDouble() ?? 0) + s * 0.6;
      } else {
        final m = Map<String, Object?>.from(v);
        m['score'] = s * 0.6;
        merged[id] = m;
      }
    }
    final list = merged.values.toList()
      ..sort((a, b) =>
          ((b['score'] as num?) ?? 0).compareTo((a['score'] as num?) ?? 0));
    return list.take(limit).toList();
  }
}
