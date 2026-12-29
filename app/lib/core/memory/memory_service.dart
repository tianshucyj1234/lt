import '../db/zy_db.dart';
import '../undo/undo_service.dart';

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

/// 记忆整理：编辑 / 回收站 / 标签与项目关系
class MemoryOrganizeService {
  MemoryOrganizeService._();

  static Future<void> updateMemory(String id,
      {required String title, required String body}) async {
    final raw = ZyDb.instance.raw;
    if (raw == null) return;
    raw.execute(
      'UPDATE memory_items SET title=?, body=?, version=version+1, updated_ts=? '
      'WHERE id=? AND repo_id=?',
      [title, body, DateTime.now().millisecondsSinceEpoch, id, ZyDb.instance.repoId],
    );
  }

  static Future<void> trashMemory(String id) async {
    final raw = ZyDb.instance.raw;
    if (raw == null) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    raw.execute(
      'INSERT OR REPLACE INTO trash(id, repo_id, kind, ref, deleted_ts, expires_ts) '
      'VALUES(?,?,?,?,?,?)',
      [ZyDb.instance.newId('trash'), ZyDb.instance.repoId, 'memory', id, now,
       now + const Duration(days: 30).inMilliseconds],
    );
    raw.execute(
        "UPDATE memory_items SET status='trashed', updated_ts=? WHERE id=? AND repo_id=?",
        [now, id, ZyDb.instance.repoId]);
  }

  static List<Map<String, Object?>> trashItems() {
    final raw = ZyDb.instance.raw;
    if (raw == null) return const [];
    try {
      return raw
          .select(
              "SELECT t.id AS trash_id, m.id, m.title, m.body, m.layer, m.ts "
              "FROM trash t JOIN memory_items m ON m.id=t.ref "
              "WHERE t.repo_id=? AND t.kind='memory' ORDER BY t.deleted_ts DESC",
              [ZyDb.instance.repoId])
          .map((r) => Map<String, Object?>.from(r))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  static Future<void> restoreMemory(String id) async {
    final raw = ZyDb.instance.raw;
    if (raw == null) return;
    Map<String, Object?>? trashRow;
    try {
      final rs = raw.select(
          "SELECT id, repo_id, kind, ref, deleted_ts, expires_ts FROM trash WHERE kind='memory' AND ref=? AND repo_id=?",
          [id, ZyDb.instance.repoId]);
      if (rs.isNotEmpty) trashRow = Map<String, Object?>.from(rs.first);
    } catch (_) {}
    raw.execute(
        "UPDATE memory_items SET status='active', updated_ts=? WHERE id=? AND repo_id=?",
        [DateTime.now().millisecondsSinceEpoch, id, ZyDb.instance.repoId]);
    raw.execute(
        "DELETE FROM trash WHERE kind='memory' AND ref=? AND repo_id=?",
        [id, ZyDb.instance.repoId]);
    final ops = <Map<String, dynamic>>[
      {
        'sql':
            "UPDATE memory_items SET status='trashed', updated_ts=? WHERE id=? AND repo_id=?",
        'args': [DateTime.now().millisecondsSinceEpoch, id, ZyDb.instance.repoId]
      }
    ];
    if (trashRow != null) {
      ops.add({
        'sql':
            'INSERT OR REPLACE INTO trash(id, repo_id, kind, ref, deleted_ts, expires_ts) VALUES(?,?,?,?,?,?)',
        'args': [
          trashRow['id'], trashRow['repo_id'], trashRow['kind'],
          trashRow['ref'], trashRow['deleted_ts'], trashRow['expires_ts']
        ]
      });
    }
    await UndoService.instance.push('恢复记忆到回收站前状态', ops);
  }

  static Future<void> deleteMemoryForever(String id) async {
    final raw = ZyDb.instance.raw;
    if (raw == null) return;
    raw.execute("DELETE FROM trash WHERE kind='memory' AND ref=? AND repo_id=?",
        [id, ZyDb.instance.repoId]);
    raw.execute('DELETE FROM memory_items WHERE id=? AND repo_id=?',
        [id, ZyDb.instance.repoId]);
    raw.execute('DELETE FROM embeddings WHERE memory_id=?', [id]);
    raw.execute(
        "DELETE FROM relations WHERE from_type='memory' AND from_id=?", [id]);
  }

  static List<Map<String, Object?>> tags() {
    final raw = ZyDb.instance.raw;
    if (raw == null) return const [];
    try {
      return raw
          .select('SELECT id, name FROM tags WHERE repo_id=? ORDER BY ts ASC',
              [ZyDb.instance.repoId])
          .map((r) => Map<String, Object?>.from(r))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  static List<Map<String, Object?>> projects() {
    final raw = ZyDb.instance.raw;
    if (raw == null) return const [];
    try {
      return raw
          .select(
              'SELECT id, name FROM projects WHERE repo_id=? ORDER BY ts ASC',
              [ZyDb.instance.repoId])
          .map((r) => Map<String, Object?>.from(r))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  static Future<void> addTag(String name) async {
    final raw = ZyDb.instance.raw;
    if (raw == null || name.trim().isEmpty) return;
    final id = ZyDb.instance.newId('tag');
    raw.execute(
        'INSERT INTO tags(id, repo_id, name, color, ts) VALUES(?,?,?,?,?)',
        [id, ZyDb.instance.repoId, name.trim(), '',
         DateTime.now().millisecondsSinceEpoch]);
    await UndoService.instance.push('新建标签：${name.trim()}', [
      {
        'sql': 'DELETE FROM tags WHERE id=? AND repo_id=?',
        'args': [id, ZyDb.instance.repoId]
      }
    ]);
  }

  static Future<void> addProject(String name) async {
    final raw = ZyDb.instance.raw;
    if (raw == null || name.trim().isEmpty) return;
    final id = ZyDb.instance.newId('proj');
    raw.execute(
        'INSERT INTO projects(id, repo_id, name, description, status, ts) VALUES(?,?,?,?,?,?)',
        [id, ZyDb.instance.repoId, name.trim(), '',
         'active', DateTime.now().millisecondsSinceEpoch]);
    await UndoService.instance.push('新建项目：${name.trim()}', [
      {
        'sql': 'DELETE FROM projects WHERE id=? AND repo_id=?',
        'args': [id, ZyDb.instance.repoId]
      }
    ]);
  }

  static Future<void> deleteTag(String id) async {
    final raw = ZyDb.instance.raw;
    if (raw == null) return;
    Map<String, Object?>? row;
    var rels = <Map<String, Object?>>[];
    try {
      final rs = raw.select(
          'SELECT id, repo_id, name, color, ts FROM tags WHERE id=? AND repo_id=?',
          [id, ZyDb.instance.repoId]);
      if (rs.isNotEmpty) row = Map<String, Object?>.from(rs.first);
      rels = raw
          .select(
              "SELECT id, repo_id, from_type, from_id, to_type, to_id, rel, weight, ts FROM relations WHERE to_type='tag' AND to_id=?",
              [id])
          .map((r) => Map<String, Object?>.from(r))
          .toList();
    } catch (_) {}
    raw.execute('DELETE FROM tags WHERE id=? AND repo_id=?',
        [id, ZyDb.instance.repoId]);
    raw.execute("DELETE FROM relations WHERE to_type='tag' AND to_id=?", [id]);
    final ops = <Map<String, dynamic>>[];
    if (row != null) {
      ops.add({
        'sql':
            'INSERT OR REPLACE INTO tags(id, repo_id, name, color, ts) VALUES(?,?,?,?,?)',
        'args': [
          row['id'], row['repo_id'], row['name'], row['color'], row['ts']
        ]
      });
    }
    for (final r in rels) {
      ops.add({
        'sql':
            'INSERT OR REPLACE INTO relations(id, repo_id, from_type, from_id, to_type, to_id, rel, weight, ts) VALUES(?,?,?,?,?,?,?,?,?)',
        'args': [
          r['id'], r['repo_id'], r['from_type'], r['from_id'], r['to_type'],
          r['to_id'], r['rel'], r['weight'], r['ts']
        ]
      });
    }
    await UndoService.instance.push('删除标签：${row?['name'] ?? ''}', ops);
  }

  static Future<void> deleteProject(String id) async {
    final raw = ZyDb.instance.raw;
    if (raw == null) return;
    Map<String, Object?>? row;
    var rels = <Map<String, Object?>>[];
    try {
      final rs = raw.select(
          'SELECT id, repo_id, name, description, status, ts FROM projects WHERE id=? AND repo_id=?',
          [id, ZyDb.instance.repoId]);
      if (rs.isNotEmpty) row = Map<String, Object?>.from(rs.first);
      rels = raw
          .select(
              "SELECT id, repo_id, from_type, from_id, to_type, to_id, rel, weight, ts FROM relations WHERE to_type='project' AND to_id=?",
              [id])
          .map((r) => Map<String, Object?>.from(r))
          .toList();
    } catch (_) {}
    raw.execute('DELETE FROM projects WHERE id=? AND repo_id=?',
        [id, ZyDb.instance.repoId]);
    raw.execute(
        "DELETE FROM relations WHERE to_type='project' AND to_id=?", [id]);
    final ops = <Map<String, dynamic>>[];
    if (row != null) {
      ops.add({
        'sql':
            'INSERT OR REPLACE INTO projects(id, repo_id, name, description, status, ts) VALUES(?,?,?,?,?,?)',
        'args': [
          row['id'], row['repo_id'], row['name'], row['description'],
          row['status'], row['ts']
        ]
      });
    }
    for (final r in rels) {
      ops.add({
        'sql':
            'INSERT OR REPLACE INTO relations(id, repo_id, from_type, from_id, to_type, to_id, rel, weight, ts) VALUES(?,?,?,?,?,?,?,?,?)',
        'args': [
          r['id'], r['repo_id'], r['from_type'], r['from_id'], r['to_type'],
          r['to_id'], r['rel'], r['weight'], r['ts']
        ]
      });
    }
    await UndoService.instance.push('删除项目：${row?['name'] ?? ''}', ops);
  }

  static List<String> memoryOrgIds(String memoryId, String toType) {
    final raw = ZyDb.instance.raw;
    if (raw == null) return const [];
    try {
      return raw
          .select(
              "SELECT to_id FROM relations WHERE from_type='memory' AND from_id=? AND to_type=?",
              [memoryId, toType])
          .map((r) => '${r['to_id']}')
          .toList();
    } catch (_) {
      return const [];
    }
  }

  static Future<void> setMemoryOrgs(String memoryId,
      {required List<String> tagIds, required List<String> projectIds}) async {
    final raw = ZyDb.instance.raw;
    if (raw == null) return;
    raw.execute(
        "DELETE FROM relations WHERE from_type='memory' AND from_id=? AND to_type IN ('tag','project')",
        [memoryId]);
    final now = DateTime.now().millisecondsSinceEpoch;
    for (final id in tagIds) {
      raw.execute(
        'INSERT INTO relations(id, repo_id, from_type, from_id, to_type, to_id, rel, weight, ts) '
        'VALUES(?,?,?,?,?,?,?,?,?)',
        [ZyDb.instance.newId('rel'), ZyDb.instance.repoId, 'memory', memoryId,
         'tag', id, 'tagged', 1.0, now],
      );
    }
    for (final id in projectIds) {
      raw.execute(
        'INSERT INTO relations(id, repo_id, from_type, from_id, to_type, to_id, rel, weight, ts) '
        'VALUES(?,?,?,?,?,?,?,?,?)',
        [ZyDb.instance.newId('rel'), ZyDb.instance.repoId, 'memory', memoryId,
         'project', id, 'belongs', 1.0, now],
      );
    }
  }
}
