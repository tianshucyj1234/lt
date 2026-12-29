import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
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

  /// FTS5 trigram 是否可用（失败时自动回落 LIKE 检索）
  bool ftsReady = false;

  String get repoId => 'default';

  String _activeRepo = 'default';
  String get activeRepo => _activeRepo;

  Future<void> open() async {
    if (_db != null) return;
    try {
      final sp = await SharedPreferences.getInstance();
      _activeRepo = sp.getString('zy_active_repo') ?? 'default';
    } catch (_) {}
    final dir = await getApplicationSupportDirectory();
    final name =
        _activeRepo == 'default' ? 'zhiyi.db' : 'zhiyi_$_activeRepo.db';
    final file = p.join(dir.path, name);
    final db = sqlite3.open(file);
    db.execute('PRAGMA journal_mode = WAL');
    db.execute('PRAGMA foreign_keys = ON');
    db.execute('PRAGMA busy_timeout = 5000');
    _migrate(db);
    _db = db;
  }

  Future<void> close() async {
    try {
      _db?.dispose();
    } catch (_) {}
    _db = null;
    ftsReady = false;
  }

  Future<void> switchRepo(String id) async {
    await close();
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setString('zy_active_repo', id);
    } catch (_) {}
    _activeRepo = id;
    await open();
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
CREATE TABLE IF NOT EXISTS todos(id TEXT PRIMARY KEY, repo_id TEXT, title TEXT, note TEXT, due INTEGER, done INTEGER DEFAULT 0, source_memory TEXT, ts INTEGER, category TEXT);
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
CREATE TABLE IF NOT EXISTS boards(id TEXT PRIMARY KEY, repo_id TEXT, name TEXT, description TEXT, created_ts INTEGER, updated_ts INTEGER);
CREATE TABLE IF NOT EXISTS canvas_nodes(id TEXT PRIMARY KEY, board_id TEXT, repo_id TEXT, type TEXT, title TEXT, body TEXT, x REAL, y REAL, source_refs_json TEXT, group_id TEXT, created_ts INTEGER, updated_ts INTEGER);
CREATE TABLE IF NOT EXISTS canvas_edges(id TEXT PRIMARY KEY, board_id TEXT, repo_id TEXT, from_id TEXT, to_id TEXT, rel TEXT, created_ts INTEGER);
CREATE TABLE IF NOT EXISTS canvas_groups(id TEXT PRIMARY KEY, board_id TEXT, repo_id TEXT, name TEXT, created_ts INTEGER);
CREATE INDEX IF NOT EXISTS idx_canvas_nodes ON canvas_nodes(board_id);
CREATE INDEX IF NOT EXISTS idx_canvas_groups ON canvas_groups(board_id);
CREATE INDEX IF NOT EXISTS idx_canvas_edges ON canvas_edges(board_id);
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
    try {
      db.execute('ALTER TABLE canvas_nodes ADD COLUMN group_id TEXT');
    } catch (_) {}
    try {
      db.execute('ALTER TABLE todos ADD COLUMN category TEXT');
    } catch (_) {}
    _installFts(db);
    _seedBuiltinWorkflows(db, now);
  }

  void _installFts(Database db) {
    try {
      db.execute(
          "CREATE VIRTUAL TABLE IF NOT EXISTS memory_fts USING fts5(title, body, "
          "content='memory_items', content_rowid='rowid', tokenize='trigram')");
      db.execute(
          "CREATE TRIGGER IF NOT EXISTS memory_items_ai AFTER INSERT ON memory_items "
          "BEGIN INSERT INTO memory_fts(rowid,title,body) VALUES (new.rowid,new.title,new.body); END");
      db.execute(
          "CREATE TRIGGER IF NOT EXISTS memory_items_ad AFTER DELETE ON memory_items "
          "BEGIN INSERT INTO memory_fts(memory_fts,rowid,title,body) VALUES ('delete',old.rowid,old.title,old.body); END");
      db.execute(
          "CREATE TRIGGER IF NOT EXISTS memory_items_au AFTER UPDATE ON memory_items "
          "BEGIN INSERT INTO memory_fts(memory_fts,rowid,title,body) VALUES ('delete',old.rowid,old.title,old.body); "
          "INSERT INTO memory_fts(rowid,title,body) VALUES (new.rowid,new.title,new.body); END");
      ftsReady = true;
    } catch (_) {
      ftsReady = false;
    }
  }

  void _seedBuiltinWorkflows(Database db, int now) {
    try {
      final verifyRule = r'''{"entry":"n1","nodes":[
        {"id":"n1","type":"extract","pattern":"(?:验证码|校验码|动态码|服务码|code)[^0-9A-Za-z]{0,8}([0-9A-Za-z]{4,8})","group":1,"as":"code","next":"n2"},
        {"id":"n2","type":"condition","field":"code","op":"exists","onTrue":"n3","onFalse":"nf"},
        {"id":"n3","type":"memory","layer":"episodic","title":"验证码：{{code}}","body":"{{event.original_text}}","next":"n4"},
        {"id":"n4","type":"summary","text":"已提取验证码 {{code}}","next":"n5"},
        {"id":"n5","type":"stop"},
        {"id":"nf","type":"stop"}
      ]}''';
      final billRule = r'''{"entry":"n1","nodes":[
        {"id":"n1","type":"extract","pattern":"(?:消费|支出|付款|收款|入账|交易|扣款)[^0-9]{0,10}([0-9]+(?:\.[0-9]{1,2})?)\s*元","group":1,"as":"amount","next":"n2"},
        {"id":"n2","type":"extract","pattern":"(?:快递|包裹|运单号|运单|单号)[^A-Za-z0-9]{0,8}([A-Za-z0-9]{8,24})","group":1,"as":"tracking","next":"n3"},
        {"id":"n3","type":"condition","any":["amount","tracking"],"onTrue":"n4","onFalse":"nf"},
        {"id":"n4","type":"memory","layer":"episodic","title":"账单 / 快递","body":"金额：{{amount}} 单号：{{tracking}} 原文：{{event.original_text}}","next":"n5"},
        {"id":"n5","type":"summary","text":"已归档账单/快递信息","next":"n6"},
        {"id":"n6","type":"condition","field":"tracking","op":"exists","onTrue":"n7","onFalse":"n8"},
        {"id":"n7","type":"todo","title":"跟进快递 {{tracking}}","dueHours":24,"next":"n8"},
        {"id":"n8","type":"stop"},
        {"id":"nf","type":"stop"}
      ]}''';
      final trig = '{"sources":["manual","notification","share","clipboard","sms"],"types":["text"]}';
      db.execute(
        'INSERT OR IGNORE INTO workflow_defs(id, repo_id, name, enabled, version, '
        'dag_json, trigger_json, priority, created_ts, updated_ts) VALUES(?,?,?,?,?,?,?,?,?,?)',
        ['builtin_verify_code', repoId, '验证码速取', 1, 1, verifyRule, trig, 10, now, now],
      );
      db.execute(
        'INSERT OR IGNORE INTO workflow_defs(id, repo_id, name, enabled, version, '
        'dag_json, trigger_json, priority, created_ts, updated_ts) VALUES(?,?,?,?,?,?,?,?,?,?)',
        ['builtin_bill_express', repoId, '账单 / 快递 / 日程', 1, 1, billRule, trig, 9, now, now],
      );
      final generic = r'''{"entry":"n1","nodes":[
        {"id":"n1","type":"condition","field":"event.original_text","op":"exists","onTrue":"n2","onFalse":"nf"},
        {"id":"n2","type":"memory","layer":"episodic","title":"__TITLE__","body":"{{event.original_text}}","next":"n3"},
        {"id":"n3","type":"summary","text":"__SUMMARY__","next":"n4"},
        {"id":"n4","type":"stop"},
        {"id":"nf","type":"stop"}
      ]}''';
      final shotTrig = '{"sources":["screenshot"],"types":["text"]}';
      final voiceTrig = '{"sources":["voice"],"types":["text"]}';
      final webTrig = '{"sources":["webclip"],"types":["text"]}';
      final pdfTrig = '{"sources":["pdf"],"types":["text"]}';

      final screenshotRule = r'''{"entry":"n1","nodes":[
        {"id":"n1","type":"diagnose","next":"n2","onError":"n5"},
        {"id":"n2","type":"memory","layer":"episodic","title":"报错诊断：{{diagnosis_title}}","body":"{{diagnosis_steps}}；原始识别：{{event.original_text}}","next":"n3"},
        {"id":"n3","type":"summary","text":"已诊断：{{diagnosis_title}}","next":"n6"},
        {"id":"n5","type":"memory","layer":"episodic","title":"截图识别","body":"{{event.original_text}}","next":"n7"},
        {"id":"n7","type":"summary","text":"已识别截图文字（未匹配到已知报错）","next":"n6"},
        {"id":"n6","type":"stop"}
      ]}''';

      final voiceRule = r'''{"entry":"n1","nodes":[
        {"id":"n1","type":"ai","prompt":"请把下面这段语音转写整理成简短纪要，并列出行动项（每条一行；没有行动项就写“无”）。转写：{{event.original_text}}","as":"minutes","next":"n2","onError":"n5"},
        {"id":"n2","type":"memory","layer":"episodic","title":"语音纪要","body":"{{minutes}}；原文：{{event.original_text}}","next":"n3"},
        {"id":"n3","type":"todosFromText","field":"minutes","next":"n4"},
        {"id":"n4","type":"summary","text":"已生成语音纪要并提取行动项","next":"n6"},
        {"id":"n5","type":"memory","layer":"episodic","title":"语音速记","body":"{{event.original_text}}","next":"n7"},
        {"id":"n7","type":"summary","text":"已记录语音（未配置模型，未生成纪要）","next":"n6"},
        {"id":"n6","type":"stop"}
      ]}''';

      db.execute(
        'INSERT OR IGNORE INTO workflow_defs(id, repo_id, name, enabled, version, '
        'dag_json, trigger_json, priority, created_ts, updated_ts) VALUES(?,?,?,?,?,?,?,?,?,?)',
        ['builtin_screenshot', repoId, '截图报错诊断', 1, 1, screenshotRule, shotTrig, 8, now, now],
      );
      db.execute(
        'INSERT OR IGNORE INTO workflow_defs(id, repo_id, name, enabled, version, '
        'dag_json, trigger_json, priority, created_ts, updated_ts) VALUES(?,?,?,?,?,?,?,?,?,?)',
        ['builtin_voice_memo', repoId, '语音纪要', 1, 1, voiceRule, voiceTrig, 7, now, now],
      );
      db.execute(
        'INSERT OR IGNORE INTO workflow_defs(id, repo_id, name, enabled, version, '
        'dag_json, trigger_json, priority, created_ts, updated_ts) VALUES(?,?,?,?,?,?,?,?,?,?)',
        ['builtin_webclip', repoId, '网页剪藏', 1, 1,
         generic.replaceAll('__TITLE__', '网页剪藏').replaceAll('__SUMMARY__', '已剪藏网页正文'),
         webTrig, 6, now, now],
      );
      db.execute(
        'INSERT OR IGNORE INTO workflow_defs(id, repo_id, name, enabled, version, '
        'dag_json, trigger_json, priority, created_ts, updated_ts) VALUES(?,?,?,?,?,?,?,?,?,?)',
        ['builtin_pdf_clip', repoId, 'PDF 剪藏', 1, 1,
         generic.replaceAll('__TITLE__', 'PDF 剪藏').replaceAll('__SUMMARY__', '已剪藏 PDF 正文'),
         pdfTrig, 5, now, now],
      );
    } catch (_) {}
  }

  String newId(String prefix) => _newId(prefix);

  Map<String, Object?>? workflowDefById(String id) {
    final db = _db;
    if (db == null) return null;
    try {
      final rs = db.select(
          'SELECT * FROM workflow_defs WHERE id = ? AND repo_id = ? LIMIT 1',
          [id, repoId]);
      if (rs.isEmpty) return null;
      return Map<String, Object?>.from(rs.first);
    } catch (_) {
      return null;
    }
  }

  void saveWorkflowDag(String id, String dagJson) {
    final db = _db;
    if (db == null) return;
    try {
      db.execute(
          'UPDATE workflow_defs SET dag_json = ?, updated_ts = ? WHERE id = ? AND repo_id = ?',
          [dagJson, DateTime.now().millisecondsSinceEpoch, id, repoId]);
    } catch (_) {}
  }

  List<Map<String, Object?>> workflowDefsForRun() {
    final db = _db;
    if (db == null) return const [];
    try {
      return db
          .select('SELECT * FROM workflow_defs WHERE repo_id = ? AND enabled = 1 '
              'ORDER BY priority DESC, updated_ts DESC', [repoId])
          .map((r) => Map<String, Object?>.from(r))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Map<String, Object?>? eventById(String id) {
    final db = _db;
    if (db == null) return null;
    try {
      final rs = db.select('SELECT * FROM events WHERE id = ? LIMIT 1', [id]);
      if (rs.isEmpty) return null;
      return Map<String, Object?>.from(rs.first);
    } catch (_) {
      return null;
    }
  }

  void updateInboxCardForEvent(
    String eventId, {
    required String state,
    String? summary,
    String? reasonCode,
    String? reasonDetail,
  }) {
    final db = _db;
    if (db == null) return;
    db.execute(
      'UPDATE inbox_cards SET state=?, summary=?, reason_code=?, reason_detail=?, '
      'processed_ts=? WHERE repo_id=? AND event_id=?',
      [state, summary, reasonCode, reasonDetail,
       DateTime.now().millisecondsSinceEpoch, repoId, eventId],
    );
  }

  List<Map<String, Object?>> todos() {
    final db = _db;
    if (db == null) return const [];
    try {
      return db
          .select(
            'SELECT id, title, note, due, done, source_memory, ts, category FROM todos '
            'WHERE repo_id = ? ORDER BY done ASC, COALESCE(due, ts) ASC LIMIT 200',
            [repoId])
          .map((r) => Map<String, Object?>.from(r))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  void setTodoDone(String id, bool done) {
    final db = _db;
    if (db == null) return;
    db.execute('UPDATE todos SET done = ? WHERE id = ? AND repo_id = ?',
        [done ? 1 : 0, id, repoId]);
  }

  void updateTodo(String id,
      {String? title, String? note, String? category, int? due}) {
    final db = _db;
    if (db == null) return;
    db.execute(
      'UPDATE todos SET title=COALESCE(?,title), note=?, category=?, due=COALESCE(?,due) '
      'WHERE id=? AND repo_id=?',
      [title, note, category, due, id, repoId],
    );
  }

  void deleteTodo(String id) {
    final db = _db;
    if (db == null) return;
    db.execute('DELETE FROM todos WHERE id = ? AND repo_id = ?', [id, repoId]);
  }

  /// 可溯源问答：按问题提取关键词（中文取二元组）做本地检索
  List<Map<String, Object?>> retrieveMemories(String query, {int limit = 6}) {
    final db = _db;
    if (db == null) return const [];
    final q = query.replaceAll(RegExp(r'[^0-9A-Za-z\u4e00-\u9fa5]+'), ' ').trim();
    if (q.isEmpty) return const [];
    final terms = <String>{};
    for (final seg in q.split(' ')) {
      if (seg.isEmpty) continue;
      if (seg.length <= 6) {
        terms.add(seg);
      } else {
        for (var i = 0; i + 2 <= seg.length && terms.length < 10; i += 2) {
          terms.add(seg.substring(i, i + 2));
        }
      }
    }
    if (terms.isEmpty) return const [];
    final t = terms.take(8).toList();
    try {
      final where = List.filled(t.length, '(title LIKE ? OR body LIKE ?)')
          .join(' OR ');
      final args = <String>[repoId, 'active'];
      for (final x in t) {
        args.add('%$x%');
        args.add('%$x%');
      }
      args.add('$limit');
      return db
          .select(
            'SELECT id, layer, title, body, ts, source_event_id FROM memory_items '
            'WHERE repo_id = ? AND status = ? AND ($where) '
            'ORDER BY ts DESC LIMIT ?',
            args)
          .map((r) => Map<String, Object?>.from(r))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  List<Map<String, Object?>> runs({String? workflowId, int limit = 100}) {
    final db = _db;
    if (db == null) return const [];
    try {
      final rows = workflowId == null
          ? db.select(
              'SELECT r.*, w.name AS wf_name FROM workflow_runs r '
              'LEFT JOIN workflow_defs w ON w.id = r.workflow_id '
              'WHERE r.repo_id = ? ORDER BY r.started DESC LIMIT ?',
              [repoId, limit])
          : db.select(
              'SELECT r.*, w.name AS wf_name FROM workflow_runs r '
              'LEFT JOIN workflow_defs w ON w.id = r.workflow_id '
              'WHERE r.repo_id = ? AND r.workflow_id = ? '
              'ORDER BY r.started DESC LIMIT ?',
              [repoId, workflowId, limit]);
      return rows.map((r) => Map<String, Object?>.from(r)).toList();
    } catch (_) {
      return const [];
    }
  }

  Map<String, Object?>? runById(String runId) {
    final db = _db;
    if (db == null) return null;
    try {
      final rs = db.select(
          'SELECT r.*, w.name AS wf_name FROM workflow_runs r '
          'LEFT JOIN workflow_defs w ON w.id = r.workflow_id '
          'WHERE r.id = ? LIMIT 1',
          [runId]);
      if (rs.isEmpty) return null;
      return Map<String, Object?>.from(rs.first);
    } catch (_) {
      return null;
    }
  }

  List<Map<String, Object?>> stepsForRun(String runId) {
    final db = _db;
    if (db == null) return const [];
    try {
      return db
          .select(
              'SELECT * FROM step_logs WHERE run_id = ? ORDER BY started ASC',
              [runId])
          .map((r) => Map<String, Object?>.from(r))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  List<Map<String, Object?>> auditLogs({String action = 'ai_chat', int limit = 20}) {
    final db = _db;
    if (db == null) return const [];
    try {
      return db
          .select(
              'SELECT ts, action, model, duration_ms, status, detail FROM audit_logs '
              'WHERE repo_id = ? AND action = ? ORDER BY ts DESC LIMIT ?',
              [repoId, action, limit])
          .map((r) => Map<String, Object?>.from(r))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  void setWorkflowEnabled(String id, bool enabled) {
    final db = _db;
    if (db == null) return;
    db.execute(
      'UPDATE workflow_defs SET enabled=?, updated_ts=? WHERE id=? AND repo_id=?',
      [enabled ? 1 : 0, DateTime.now().millisecondsSinceEpoch, id, repoId],
    );
  }

  String createWorkflow({
    required String name,
    required String dagJson,
    String triggerJson = '{}',
    int priority = 0,
  }) {
    final db = _db;
    if (db == null) throw StateError('数据库未就绪');
    final id = _newId('wf');
    final now = DateTime.now().millisecondsSinceEpoch;
    db.execute(
      'INSERT INTO workflow_defs(id, repo_id, name, enabled, version, dag_json, trigger_json, priority, created_ts, updated_ts) '
      'VALUES(?,?,?,?,?,?,?,?,?,?)',
      [id, repoId, name, 1, 1, dagJson, triggerJson, priority, now, now],
    );
    logOp('workflow', id, 'create', {'name': name});
    return id;
  }

  String duplicateWorkflow(String sourceId, String name) {
    final src = workflowDefById(sourceId);
    if (src == null) throw StateError('模板不存在');
    return createWorkflow(
      name: name,
      dagJson: '${src['dag_json'] ?? '{}'}',
      triggerJson: '${src['trigger_json'] ?? '{}'}',
      priority: (src['priority'] as int?) ?? 0,
    );
  }

  String insertTodo({
    required String title,
    int? due,
    String? sourceMemory,
    String? note,
    String? category,
  }) {
    final id = _newId('todo');
    final db = _db;
    if (db == null) return id;
    try {
      db.execute(
        'INSERT INTO todos(id, repo_id, title, note, due, done, source_memory, ts, category) '
        'VALUES(?,?,?,?,?,0,?,?,?)',
        [id, repoId, title, note, due, sourceMemory,
         DateTime.now().millisecondsSinceEpoch, category],
      );
    } catch (_) {}
    return id;
  }

  void logOp(String objectType, String objectId, String op,
      Map<String, Object?> payload) {
    final db = _db;
    if (db == null) return;
    try {
      db.execute(
        'INSERT INTO oplog(id, repo_id, object_type, object_id, op, payload, '
        'device_id, logical_clock, ts, acked) VALUES(?,?,?,?,?,?,?,?,?,0)',
        [_newId('op'), repoId, objectType, objectId, op, jsonEncode(payload),
         'android', DateTime.now().millisecondsSinceEpoch,
         DateTime.now().millisecondsSinceEpoch],
      );
    } catch (_) {}
  }

  List<Map<String, Object?>> searchMemories(String q) {
    final db = _db;
    if (db == null) return const [];
    final query = q.trim();
    if (query.isEmpty) return memoryItems();
    try {
      if (ftsReady && query.length >= 3) {
        return db
            .select(
              'SELECT m.id, m.layer, m.title, m.body, m.ts, m.source_event_id '
              'FROM memory_fts JOIN memory_items m ON m.rowid = memory_fts.rowid '
              'WHERE memory_fts MATCH ? AND m.repo_id = ? AND m.status = ? '
              'ORDER BY m.ts DESC LIMIT 100',
              [query, repoId, 'active'])
            .map((r) => Map<String, Object?>.from(r))
            .toList();
      }
    } catch (_) {}
    try {
      return db
          .select(
            'SELECT id, layer, title, body, ts, source_event_id FROM memory_items '
            'WHERE repo_id=? AND status=? AND (title LIKE ? OR body LIKE ?) '
            'ORDER BY ts DESC LIMIT 100',
            [repoId, 'active', '%$query%', '%$query%'])
          .map((r) => Map<String, Object?>.from(r))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  /// 尚未跑规则的收件箱事件（原生直接落库后由 App 补处理）
  List<String> newEventIds({int limit = 50}) {
    final db = _db;
    if (db == null) return const [];
    try {
      return db
          .select(
              "SELECT c.event_id FROM inbox_cards c WHERE c.repo_id = ? AND c.state = 'new' "
              'ORDER BY c.created_ts ASC LIMIT ?',
              [repoId, limit])
          .map((r) => '${r['event_id']}')
          .toList();
    } catch (_) {
      return const [];
    }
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
          .select('SELECT id, layer, title, body, ts, source_event_id FROM memory_items '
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
          .select('SELECT plugin_key, name, version, type, enabled, permissions_json '
              'FROM plugins ORDER BY install_ts DESC')
          .map((r) => Map<String, Object?>.from(r))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  /// 手动捕获一段文本 → 写入原始事件 + 收件箱卡片（state=new）
  Future<String?> captureText(String text,
      {String source = 'manual', String title = '手动记录'}) async {
    final db = _db;
    if (db == null) throw StateError('数据库未就绪');
    final t = text.trim();
    if (t.isEmpty) return null;
    final now = DateTime.now().millisecondsSinceEpoch;
    final dedupe = _hash('$source|text|${t.trim()}');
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
      if (now - ts < 60000) return null;
    }
    final evtId = _newId('evt');
    final cardId = _newId('card');
    db.execute('BEGIN IMMEDIATE');
    try {
      db.execute(
        'INSERT INTO events(id, repo_id, source, type, title, original_text, '
        'content_hash, attachments_json, dedupe_key, ts, received_ts, device_id) '
        'VALUES(?,?,?,?,?,?,?,?,?,?,?,?)',
        [evtId, repoId, source, 'text', title, t, _hash(t), '[]',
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
    return evtId;
  }

  String _hash(String s) => sha256.convert(utf8.encode(s)).toString();

  String _newId(String prefix) =>
      '${prefix}_${Uuid().v4().replaceAll('-', '').substring(0, 16)}';
}
