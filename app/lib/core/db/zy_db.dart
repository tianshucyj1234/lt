import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:uuid/uuid.dart';

/// 本地数据层：SQLite 直接读写（冻结契约见设计稿 §2.9-B）。
/// 通过 ZyDb.instance 单例访问；open() 必须在 runApp 前完成。
class ZyDb {
  ZyDb._();
  static final ZyDb instance = ZyDb._();

  Database? _db;
  Database? get raw => _db;
  bool get isReady => _db != null;

  String get repoId => 'default';

  Future<void> open() async {
    if (_db != null) return;
    final dir = await getApplicationSupportDirectory();
    final file = p.join(dir.path, 'zhiyi.db');
    final db = sqlite3.open(file);
    db.execute('PRAGMA journal_mode = WAL');
    db.execute('PRAGMA foreign_keys = ON');
    db.execute('PRAGMA busy_timeout = 5000');
    _migrate(db);
    _db = db;
  }

  void _execScript(Database db, String sql) {
    for (final stmt in sql.split(';')) {
      final t = stmt.trim();
      if (t.isEmpty) continue;
      db.execute(t);
    }
  }

  void _migrate(Database db) {
    _execScript(db, '''
CREATE TABLE IF NOT EXISTS schema_migrations(version INTEGER PRIMARY KEY, applied INTEGER, note TEXT);
CREATE TABLE IF NOT EXISTS repo_meta(id TEXT PRIMARY KEY, name TEXT, schema_version INTEGER, storage_kind TEXT, path TEXT, encrypted INTEGER DEFAULT 0, created INTEGER, updated INTEGER, last_opened INTEGER, sync_state TEXT, index_state TEXT);
CREATE TABLE IF NOT EXISTS events(id TEXT PRIMARY KEY, repo_id TEXT NOT NULL, source TEXT NOT NULL, type TEXT NOT NULL, title TEXT, original_text TEXT, content_hash TEXT, attachments_json TEXT, dedupe_key TEXT NOT NULL, ts INTEGER NOT NULL, received_ts INTEGER, device_id TEXT, meta_json TEXT, UNIQUE(repo_id, dedupe_key));
CREATE TABLE IF NOT EXISTS inbox_cards(id TEXT PRIMARY KEY, repo_id TEXT NOT NULL, event_id TEXT NOT NULL, state TEXT NOT NULL, reason_code TEXT, reason_detail TEXT, summary TEXT, tags_json TEXT, project_id TEXT, created_ts INTEGER, processed_ts INTEGER, version INTEGER DEFAULT 1);
CREATE TABLE IF NOT EXISTS memory_items(id TEXT PRIMARY KEY, repo_id TEXT NOT NULL, layer TEXT NOT NULL, title TEXT, body TEXT, source_refs_json TEXT, source_event_id TEXT, version INTEGER DEFAULT 1, supersedes_id TEXT, rollback_to TEXT, status TEXT DEFAULT 'active', importance INTEGER DEFAULT 0, ts INTEGER, updated_ts INTEGER);
CREATE TABLE IF NOT EXISTS entities(id TEXT PRIMARY KEY, repo_id TEXT, name TEXT, type TEXT, canonical_id TEXT, ts INTEGER);
CREATE TABLE IF NOT EXISTS tags(id TEXT PRIMARY KEY, repo_id TEXT, name TEXT, color TEXT, ts INTEGER);
CREATE TABLE IF NOT EXISTS projects(id TEXT PRIMARY KEY, repo_id TEXT, name TEXT, description TEXT, status TEXT, ts INTEGER);
CREATE TABLE IF NOT EXISTS relations(id TEXT PRIMARY KEY, repo_id TEXT, from_type TEXT, from_id TEXT, to_type TEXT, to_id TEXT, rel TEXT, weight REAL DEFAULT 1.0, ts INTEGER);
CREATE TABLE IF NOT EXISTS workflow_defs(id TEXT PRIMARY KEY, repo_id TEXT, name TEXT, enabled INTEGER DEFAULT 1, version INTEGER DEFAULT 1, dag_json TEXT NOT NULL, trigger_json TEXT, priority INTEGER DEFAULT 0, created_ts INTEGER, updated_ts INTEGER);
CREATE TABLE IF NOT EXISTS workflow_runs(id TEXT PRIMARY KEY, repo_id TEXT, workflow_id TEXT, workflow_version INTEGER, trigger_event_id TEXT, status TEXT, decision TEXT, started INTEGER, finished INTEGER, duration_ms INTEGER, error_code TEXT, error_msg TEXT, parent_run TEXT, retry_of TEXT, retry_count INTEGER DEFAULT 0);
CREATE TABLE IF NOT EXISTS step_logs(id TEXT PRIMARY KEY, run_id TEXT NOT NULL, node_id TEXT, node_type TEXT, input_json TEXT, output_json TEXT, decision_json TEXT, status TEXT, started INTEGER, duration_ms INTEGER, error TEXT, compensate_json TEXT, idempotency_key TEXT);
CREATE TABLE IF NOT EXISTS plugins(plugin_key TEXT PRIMARY KEY, name TEXT, version TEXT, type TEXT, manifest_json TEXT, permissions_json TEXT, sha256 TEXT, signature TEXT, abi_version TEXT, enabled INTEGER DEFAULT 0, install_ts INTEGER);
CREATE TABLE IF NOT EXISTS plugin_versions(plugin_key TEXT, version TEXT, manifest_json TEXT, sha256 TEXT, signature TEXT, download_url TEXT, installed INTEGER DEFAULT 0, ts INTEGER, PRIMARY KEY(plugin_key, version));
CREATE TABLE IF NOT EXISTS permissions(plugin_key TEXT, perm TEXT, granted INTEGER DEFAULT 0, grant_mode TEXT, granted_ts INTEGER, PRIMARY KEY(plugin_key, perm));
CREATE TABLE IF NOT EXISTS search_index_meta(repo_id TEXT PRIMARY KEY, fts_version INTEGER, fts_status TEXT, fts_progress REAL, vector_version INTEGER, vector_model TEXT, vector_dim INTEGER, vector_status TEXT, vector_progress REAL, rebuilt_ts INTEGER);
CREATE TABLE IF NOT EXISTS oplog(id TEXT PRIMARY KEY, repo_id TEXT, object_type TEXT, object_id TEXT, op TEXT, payload TEXT, device_id TEXT, logical_clock INTEGER, ts INTEGER, acked INTEGER DEFAULT 0);
CREATE TABLE IF NOT EXISTS attachments(id TEXT PRIMARY KEY, repo_id TEXT, event_id TEXT, memory_id TEXT, object_sha256 TEXT, mime TEXT, size INTEGER, name TEXT, encrypted INTEGER DEFAULT 0, ts INTEGER);
CREATE TABLE IF NOT EXISTS objects(sha256 TEXT PRIMARY KEY, repo_id TEXT, kind TEXT, size INTEGER, rel_path TEXT, refs INTEGER DEFAULT 0, ts INTEGER);
CREATE TABLE IF NOT EXISTS embeddings(memory_id TEXT PRIMARY KEY, repo_id TEXT, model TEXT, dim INTEGER, vec BLOB, vec_norm REAL, ts INTEGER);
CREATE TABLE IF NOT EXISTS todos(id TEXT PRIMARY KEY, repo_id TEXT, title TEXT, note TEXT, due INTEGER, done INTEGER DEFAULT 0, source_memory TEXT, ts INTEGER);
CREATE TABLE IF NOT EXISTS flashcards(id TEXT PRIMARY KEY, repo_id TEXT, front TEXT, back TEXT, memory_id TEXT, ease REAL DEFAULT 2.5, due INTEGER, ts INTEGER);
CREATE TABLE IF NOT EXISTS reports(id TEXT PRIMARY KEY, repo_id TEXT, kind TEXT, period TEXT, body_json TEXT, ts INTEGER);
CREATE TABLE IF NOT EXISTS providers(id TEXT PRIMARY KEY, repo_id TEXT, name TEXT, base_url TEXT, adapter TEXT, model TEXT, caps_json TEXT, extra_json TEXT, enabled INTEGER, secret_ref TEXT, ts INTEGER);
CREATE TABLE IF NOT EXISTS templates(id TEXT PRIMARY KEY, repo_id TEXT, name TEXT, source TEXT, version TEXT, schema_version INTEGER, fork_of TEXT, payload_json TEXT, enabled INTEGER DEFAULT 1, ts INTEGER);
CREATE TABLE IF NOT EXISTS trash(id TEXT PRIMARY KEY, repo_id TEXT, kind TEXT, ref TEXT, deleted_ts INTEGER, expires_ts INTEGER);
CREATE TABLE IF NOT EXISTS result_versions(id TEXT PRIMARY KEY, repo_id TEXT, target TEXT, kind TEXT, version INTEGER, payload_json TEXT, ts INTEGER, author TEXT);
CREATE TABLE IF NOT EXISTS audit_logs(id TEXT PRIMARY KEY, repo_id TEXT, ts INTEGER, actor TEXT, action TEXT, input_digest TEXT, output_digest TEXT, model TEXT, duration_ms INTEGER, status TEXT, detail TEXT);
CREATE TABLE IF NOT EXISTS batch_runs(id TEXT PRIMARY KEY, repo_id TEXT, kind TEXT, filter_json TEXT, total INTEGER, done INTEGER, failed INTEGER, status TEXT, started INTEGER, finished INTEGER);
CREATE TABLE IF NOT EXISTS settings(key TEXT PRIMARY KEY, value TEXT);
CREATE TABLE IF NOT EXISTS kv(key TEXT PRIMARY KEY, value TEXT);
CREATE INDEX IF NOT EXISTS idx_events_ts ON events(ts DESC);
CREATE INDEX IF NOT EXISTS idx_inbox_state ON inbox_cards(state);
CREATE INDEX IF NOT EXISTS idx_mem_layer ON memory_items(layer, ts DESC);
CREATE INDEX IF NOT EXISTS idx_workflow_runs ON workflow_runs(workflow_id, started DESC);
CREATE INDEX IF NOT EXISTS idx_oplog_ts ON oplog(ts DESC);
CREATE INDEX IF NOT EXISTS idx_memories_fts ON memory_items(id);
''');

    final now = DateTime.now().millisecondsSinceEpoch;
    db.execute(
      'INSERT OR IGNORE INTO repo_meta(id, name, schema_version, storage_kind, '
      'path, encrypted, created, updated, last_opened, sync_state, index_state) '
      'VALUES(?,?,?,?,?,?,?,?,?,?,?)',
      ['default', '默认知识库', 1, 'internal', '', 0, now, now, now, 'idle', 'ready'],
    );
    db.execute(
      'INSERT OR IGNORE INTO schema_migrations(version, applied, note) VALUES(?,?,?)',
      [1, now, 'initial schema'],
    );
  }

  /// 收件箱卡片（与原始事件联查）
  List<Map<String, Object?>> inboxCards() {
    final db = _db;
    if (db == null) return const [];
    try {
      final rs = db.select('''
SELECT c.id, c.state, c.reason_code, c.reason_detail, c.summary,
       c.created_ts, c.processed_ts,
       e.title, e.original_text, e.source, e.type, e.ts
FROM inbox_cards c JOIN events e ON e.id = c.event_id
WHERE c.repo_id = ?
ORDER BY c.created_ts DESC
LIMIT 200
''', [repoId]);
      return rs.map((r) => Map<String, Object?>.from(r)).toList();
    } catch (_) {
      return const [];
    }
  }

  int countOf(String table) {
    final db = _db;
    if (db == null) return 0;
    try {
      final rs = db.select('SELECT COUNT(*) AS c FROM $table');
      return (rs.first['c'] as int?) ?? 0;
    } catch (_) {
      return 0;
    }
  }

  List<Map<String, Object?>> memoryItems() {
    final db = _db;
    if (db == null) return const [];
    try {
      return db
          .select('SELECT id, layer, title, body, ts FROM memory_items '
              'WHERE repo_id = ? AND status = ? ORDER BY ts DESC LIMIT 200',
              [repoId, 'active'])
          .map((r) => Map<String, Object?>.from(r))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  List<Map<String, Object?>> workflowDefs() {
    final db = _db;
    if (db == null) return const [];
    try {
      return db
          .select('SELECT id, name, enabled, version, updated_ts '
              'FROM workflow_defs WHERE repo_id = ? ORDER BY updated_ts DESC',
              [repoId])
          .map((r) => Map<String, Object?>.from(r))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  List<Map<String, Object?>> installedPlugins() {
    final db = _db;
    if (db == null) return const [];
    try {
      return db
          .select('SELECT plugin_key, name, version, type, enabled '
              'FROM plugins ORDER BY install_ts DESC')
          .map((r) => Map<String, Object?>.from(r))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  /// 手动捕获一段文本 → 写入原始事件 + 收件箱卡片（state=new）
  Future<void> captureText(String text) async {
    final db = _db;
    if (db == null) throw StateError('数据库未就绪');
    final t = text.trim();
    if (t.isEmpty) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    final dedupe = _hash('manual|text|${t.trim()}');
    final exists = db.select(
        'SELECT id FROM events WHERE repo_id = ? AND dedupe_key = ? LIMIT 1',
        [repoId, dedupe]);
    if (exists.isNotEmpty) {
      // 幂等：60 秒内重复内容不重复进收件箱
      final ts = (db.select(
                  'SELECT ts FROM events WHERE id = ?',
                  [exists.first['id']])
              .first['ts'] as int?) ??
          0;
      if (now - ts < 60000) return;
    }
    final evtId = _newId('evt');
    final cardId = _newId('card');
    db.execute('BEGIN IMMEDIATE');
    try {
      db.execute(
        'INSERT INTO events(id, repo_id, source, type, title, original_text, '
        'content_hash, attachments_json, dedupe_key, ts, received_ts, device_id) '
        'VALUES(?,?,?,?,?,?,?,?,?,?,?,?)',
        [evtId, repoId, 'manual', 'text', '手动记录', t, _hash(t), '[]',
         dedupe, now, now, 'android'],
      );
      db.execute(
        'INSERT INTO inbox_cards(id, repo_id, event_id, state, created_ts, version) '
        'VALUES(?,?,?,?,?,1)',
        [cardId, repoId, evtId, 'new', now],
      );
      db.execute('COMMIT');
    } catch (e) {
      db.execute('ROLLBACK');
      rethrow;
    }
  }

  String _hash(String s) => sha256.convert(utf8.encode(s)).toString();

  String _newId(String prefix) =>
      '${prefix}_${Uuid().v4().replaceAll('-', '').substring(0, 16)}';
}
