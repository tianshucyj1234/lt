import '../db/zy_db.dart';

/// 记忆写入（派生层）：每条记忆保留来源事件引用
class MemoryService {
  MemoryService._();

  static Future<String> save({
    required String layer,
    required String title,
    required String body,
    String? sourceEventId,
    String? sourceRefsJson,
  }) async {
    final db = ZyDb.instance;
    final raw = db.raw;
    if (raw == null) throw StateError('数据库未就绪');
    final id = db.newId('mem');
    final now = DateTime.now().millisecondsSinceEpoch;
    final refs = sourceRefsJson ??
        (sourceEventId == null
            ? '[]'
            : '[{"event_id":"$sourceEventId","kind":"event"}]');
    raw.execute(
      'INSERT INTO memory_items(id, repo_id, layer, title, body, '
      'source_refs_json, source_event_id, version, status, importance, ts, updated_ts) '
      'VALUES(?,?,?,?,?,?,?,1,?,?,?,?)',
      [id, db.repoId, layer, title, body, refs, sourceEventId,
       'active', 0, now, now],
    );
    db.logOp('memory', id, 'upsert',
        {'layer': layer, 'title': title, 'source_event_id': sourceEventId});
    return id;
  }
}
