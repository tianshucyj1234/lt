import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../db/zy_db.dart';
import '../provider/provider_service.dart';

/// 主题 / 观点画布（LibTV 式自由画布）：节点 + 关系 + 融合
class CanvasService {
  CanvasService._();

  static ZyDb get _db => ZyDb.instance;

  static List<Map<String, Object?>> boards() {
    final raw = _db.raw;
    if (raw == null) return const [];
    try {
      var rows = raw
          .select(
              'SELECT id, name, description, updated_ts FROM boards '
              'WHERE repo_id = ? ORDER BY updated_ts DESC',
              [_db.repoId])
          .map((r) => Map<String, Object?>.from(r))
          .toList();
      if (rows.isEmpty) {
        final now = DateTime.now().millisecondsSinceEpoch;
        raw.execute(
          'INSERT OR IGNORE INTO boards(id, repo_id, name, description, created_ts, updated_ts) '
          'VALUES(?,?,?,?,?,?)',
          ['board_default', _db.repoId, '我的画布', '主题 / 观点 / 素材', now, now],
        );
        rows = [
          {
            'id': 'board_default',
            'name': '我的画布',
            'description': '主题 / 观点 / 素材',
            'updated_ts': now,
          }
        ];
      }
      return rows;
    } catch (_) {
      return const [];
    }
  }

  /// 对话→画布：把一轮问答写进画布（提问→回答，并与上一轮延续相连）
  static Future<void> syncChatTurn({
    required String question,
    required String answer,
    List<Map<String, Object?>> sources = const [],
    String? boardId,
  }) async {
    if (answer.trim().isEmpty) return;
    try {
      var board = boardId ?? ensureAiBoard();
      if (boardId != null &&
          !boards().any((b) => '${b['id']}' == boardId)) {
        board = ensureAiBoard();
      }
      final sp = await SharedPreferences.getInstance();
      final last = sp.getString('zy_ai_canvas_last_node');
      final existingIds = nodes(board).map((n) => '${n['id']}').toSet();
      final refs = sources.map((m) => <String, dynamic>{
            'memory_id': '${m['id'] ?? ''}',
            'title': '${m['title'] ?? ''}',
            'event_id': '${m['source_event_id'] ?? ''}',
          }).toList();
      final qn = addNode(
        boardId: board,
        type: '观点',
        title: '提问',
        body: question,
      );
      final an = addNode(
        boardId: board,
        type: '结论',
        title: 'AI 回答',
        body: answer,
        refs: refs,
      );
      addEdge(board, qn, an, rel: '回答');
      if (last != null && last.isNotEmpty && existingIds.contains(last)) {
        addEdge(board, last, qn, rel: '延续');
      }
      await sp.setString('zy_ai_canvas_last_node', an);
    } catch (_) {}
  }

  /// AI 工作台的专用任务画布（对话与画布双轨同步）
  static String ensureAiBoard() {
    final list = boards();
    for (final b in list) {
      if ('${b['name'] ?? ''}' == 'AI 任务流') return '${b['id']}';
    }
    return createBoard('AI 任务流');
  }

  static String createBoard(String name) {
    final raw = _db.raw!;
    final id = _db.newId('board');
    final now = DateTime.now().millisecondsSinceEpoch;
    raw.execute(
      'INSERT INTO boards(id, repo_id, name, description, created_ts, updated_ts) '
      'VALUES(?,?,?,?,?,?)',
      [id, _db.repoId, name, '', now, now],
    );
    return id;
  }

  static void renameBoard(String id, String name) {
    final raw = _db.raw;
    if (raw == null) return;
    raw.execute('UPDATE boards SET name=?, updated_ts=? WHERE id=? AND repo_id=?',
        [name, DateTime.now().millisecondsSinceEpoch, id, _db.repoId]);
  }

  static void deleteBoard(String id) {
    final raw = _db.raw;
    if (raw == null || id == 'board_default') return;
    raw.execute('DELETE FROM canvas_edges WHERE board_id=?', [id]);
    raw.execute('DELETE FROM canvas_nodes WHERE board_id=?', [id]);
    raw.execute('DELETE FROM boards WHERE id=? AND repo_id=?', [id, _db.repoId]);
  }

  static List<Map<String, Object?>> nodes(String boardId) {
    final raw = _db.raw;
    if (raw == null) return const [];
    try {
      return raw
          .select(
              'SELECT * FROM canvas_nodes WHERE board_id=? AND repo_id=? '
              'ORDER BY created_ts ASC',
              [boardId, _db.repoId])
          .map((r) => Map<String, Object?>.from(r))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  static List<Map<String, Object?>> edges(String boardId) {
    final raw = _db.raw;
    if (raw == null) return const [];
    try {
      return raw
          .select(
              'SELECT * FROM canvas_edges WHERE board_id=? AND repo_id=?',
              [boardId, _db.repoId])
          .map((r) => Map<String, Object?>.from(r))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  static String addNode({
    required String boardId,
    required String type,
    required String title,
    String body = '',
    double? x,
    double? y,
    List<Map<String, dynamic>> refs = const [],
    String? id,
  }) {
    final raw = _db.raw!;
    final nid = id ?? _db.newId('node');
    final now = DateTime.now().millisecondsSinceEpoch;
    final count = nodes(boardId).length;
    final nx = x ?? 40.0 + (count % 4) * 230.0;
    final ny = y ?? 40.0 + (count ~/ 4) * 150.0;
    raw.execute(
      'INSERT INTO canvas_nodes(id, board_id, repo_id, type, title, body, x, y, source_refs_json, created_ts, updated_ts) '
      'VALUES(?,?,?,?,?,?,?,?,?,?,?)',
      [nid, boardId, _db.repoId, type, title, body, nx, ny,
       jsonEncode(refs), now, now],
    );
    raw.execute('UPDATE boards SET updated_ts=? WHERE id=?',
        [now, boardId]);
    return nid;
  }

  static void updateNode(String id,
      {String? title, String? body, double? x, double? y}) {
    final raw = _db.raw;
    if (raw == null) return;
    final sets = <String>[];
    final args = <Object?>[];
    if (title != null) {
      sets.add('title=?');
      args.add(title);
    }
    if (body != null) {
      sets.add('body=?');
      args.add(body);
    }
    if (x != null) {
      sets.add('x=?');
      args.add(x);
    }
    if (y != null) {
      sets.add('y=?');
      args.add(y);
    }
    if (sets.isEmpty) return;
    sets.add('updated_ts=?');
    args.add(DateTime.now().millisecondsSinceEpoch);
    args.add(id);
    raw.execute('UPDATE canvas_nodes SET ${sets.join(',')} WHERE id=?', args);
  }

  static void deleteNode(String id) {
    final raw = _db.raw;
    if (raw == null) return;
    raw.execute('DELETE FROM canvas_edges WHERE from_id=? OR to_id=?', [id, id]);
    raw.execute('DELETE FROM canvas_nodes WHERE id=?', [id]);
  }

  static void addEdge(String boardId, String from, String to,
      {String rel = '相关'}) {
    final raw = _db.raw;
    if (raw == null) return;
    raw.execute(
      'INSERT INTO canvas_edges(id, board_id, repo_id, from_id, to_id, rel, created_ts) '
      'VALUES(?,?,?,?,?,?,?)',
      [_db.newId('edge'), boardId, _db.repoId, from, to, rel,
       DateTime.now().millisecondsSinceEpoch],
    );
  }

  static List<Map<String, Object?>> groups(String boardId) {
    final raw = _db.raw;
    if (raw == null) return const [];
    try {
      return raw
          .select(
              'SELECT * FROM canvas_groups WHERE board_id=? AND repo_id=? ORDER BY created_ts ASC',
              [boardId, _db.repoId])
          .map((r) => Map<String, Object?>.from(r))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  static String createGroup(String boardId, String name, List<String> nodeIds) {
    final raw = _db.raw!;
    final gid = _db.newId('grp');
    final now = DateTime.now().millisecondsSinceEpoch;
    raw.execute(
      'INSERT INTO canvas_groups(id, board_id, repo_id, name, created_ts) VALUES(?,?,?,?,?)',
      [gid, boardId, _db.repoId, name, now],
    );
    for (final id in nodeIds) {
      raw.execute(
          'UPDATE canvas_nodes SET group_id=? WHERE id=? AND board_id=?',
          [gid, id, boardId]);
    }
    return gid;
  }

  static void deleteGroup(String gid) {
    final raw = _db.raw;
    if (raw == null) return;
    raw.execute('UPDATE canvas_nodes SET group_id=NULL WHERE group_id=?', [gid]);
    raw.execute('DELETE FROM canvas_groups WHERE id=? AND repo_id=?',
        [gid, _db.repoId]);
  }

  static void renameGroup(String gid, String name) {
    final raw = _db.raw;
    if (raw == null) return;
    raw.execute('UPDATE canvas_groups SET name=? WHERE id=? AND repo_id=?',
        [name, gid, _db.repoId]);
  }

  /// 整板快照（用于撤销/重做）
  static Map<String, dynamic> snapshot(String boardId) {
    return {
      'nodes': nodes(boardId).map((e) => Map<String, Object?>.from(e)).toList(),
      'edges': edges(boardId).map((e) => Map<String, Object?>.from(e)).toList(),
      'groups': groups(boardId).map((e) => Map<String, Object?>.from(e)).toList(),
    };
  }

  static void restore(String boardId, Map<String, dynamic> snap) {
    final raw = _db.raw;
    if (raw == null) return;
    raw.execute('BEGIN IMMEDIATE');
    try {
      raw.execute('DELETE FROM canvas_edges WHERE board_id=?', [boardId]);
      raw.execute('DELETE FROM canvas_nodes WHERE board_id=?', [boardId]);
      raw.execute('DELETE FROM canvas_groups WHERE board_id=?', [boardId]);
      for (final n in (snap['nodes'] as List? ?? <dynamic>[])) {
        if (n is! Map) continue;
        raw.execute(
          'INSERT INTO canvas_nodes(id, board_id, repo_id, type, title, body, x, y, source_refs_json, group_id, created_ts, updated_ts) '
          'VALUES(?,?,?,?,?,?,?,?,?,?,?,?)',
          [n['id'], boardId, _db.repoId, n['type'], n['title'], n['body'],
           n['x'], n['y'], n['source_refs_json'], n['group_id'],
           n['created_ts'], n['updated_ts']],
        );
      }
      for (final e in (snap['edges'] as List? ?? <dynamic>[])) {
        if (e is! Map) continue;
        raw.execute(
          'INSERT INTO canvas_edges(id, board_id, repo_id, from_id, to_id, rel, created_ts) '
          'VALUES(?,?,?,?,?,?,?)',
          [e['id'], boardId, _db.repoId, e['from_id'], e['to_id'], e['rel'],
           e['created_ts']],
        );
      }
      for (final g in (snap['groups'] as List? ?? <dynamic>[])) {
        if (g is! Map) continue;
        raw.execute(
          'INSERT INTO canvas_groups(id, board_id, repo_id, name, created_ts) '
          'VALUES(?,?,?,?,?)',
          [g['id'], boardId, _db.repoId, g['name'], g['created_ts']],
        );
      }
      raw.execute('UPDATE boards SET updated_ts=? WHERE id=?',
          [DateTime.now().millisecondsSinceEpoch, boardId]);
      raw.execute('COMMIT');
    } catch (_) {
      raw.execute('ROLLBACK');
    }
  }

  static List<Map<String, Object?>> edgesForNode(String boardId, String nodeId) {
    final raw = _db.raw;
    if (raw == null) return const [];
    try {
      return raw
          .select(
              'SELECT * FROM canvas_edges WHERE board_id=? AND (from_id=? OR to_id=?)',
              [boardId, nodeId, nodeId])
          .map((r) => Map<String, Object?>.from(r))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  static void deleteEdge(String id) {
    final raw = _db.raw;
    if (raw == null) return;
    raw.execute('DELETE FROM canvas_edges WHERE id=?', [id]);
  }

  /// 从最近的记忆里导入素材卡，并提炼一个「主题」卡
  static int importFromMemories(String boardId) {
    final raw = _db.raw;
    if (raw == null) return 0;
    final existing = <String>{};
    for (final n in nodes(boardId)) {
      try {
        final l = jsonDecode('${n['source_refs_json'] ?? '[]'}');
        if (l is List) {
          for (final x in l) {
            if (x is Map && x['memory_id'] != null) {
              existing.add('${x['memory_id']}');
            }
          }
        }
      } catch (_) {}
    }
    final mems = raw
        .select(
            'SELECT id, title, body, source_event_id FROM memory_items '
            'WHERE repo_id=? AND status=? ORDER BY ts DESC LIMIT 8',
            [_db.repoId, 'active'])
        .map((r) => Map<String, Object?>.from(r))
        .toList();
    var added = 0;
    final materialIds = <String>[];
    final allRefs = <Map<String, dynamic>>[];
    final text = StringBuffer();
    for (final m in mems) {
      final mid = '${m['id']}';
      if (existing.contains(mid)) continue;
      final title = '${m['title'] ?? ''}'.trim().isEmpty
          ? '（无标题）'
          : '${m['title']}'.trim();
      final refs = <Map<String, dynamic>>[
        {
          'memory_id': mid,
          'title': title,
          'event_id': '${m['source_event_id'] ?? ''}',
        }
      ];
      allRefs.addAll(refs);
      text.write('$title ${m['body'] ?? ''} ');
      final nid = addNode(
        boardId: boardId,
        type: '素材',
        title: title,
        body: '${m['body'] ?? ''}',
        refs: refs,
      );
      materialIds.add(nid);
      added++;
    }
    if (added == 0) return 0;
    // 关键词提炼（本地二元组）→ 主题卡
    final stop = {
      '我们', '他们', '你们', '这个', '那个', '一个', '可以', '什么', '怎么',
      '因为', '所以', '如果', '然后', '就是', '没有', '自己', '不是', '还是',
      '以及', '或者', '但是', '已经', '可能', '需要', '时候', '现在', '这里',
    };
    final freq = <String, int>{};
    for (final m in RegExp(r'[\u4e00-\u9fa5]{2}').allMatches('$text')) {
      final w = m.group(0)!;
      if (stop.contains(w)) continue;
      freq[w] = (freq[w] ?? 0) + 1;
    }
    final top = freq.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final kws = top.take(3).map((e) => e.key).toList();
    final themeId = addNode(
      boardId: boardId,
      type: '主题',
      title: kws.isEmpty ? '最近的主题' : '主题：${kws.join(' · ')}',
      body: '从最近 $added 条记忆提炼（本地关键词，未调用模型）',
      x: 40,
      y: 40,
      refs: allRefs,
    );
    for (final mid in materialIds) {
      addEdge(boardId, themeId, mid, rel: '相关');
    }
    return added;
  }

  /// 融合多个节点：优先 AI 提炼，否则本地合并
  static Future<String> mergeNodes(String boardId, List<String> ids) async {
    final raw = _db.raw;
    if (raw == null || ids.length < 2) return '';
    final all = nodes(boardId);
    final selected = all.where((n) => ids.contains('${n['id']}')).toList();
    if (selected.length < 2) return '';
    final refs = <Map<String, dynamic>>[];
    final buf = StringBuffer();
    var sx = 0.0, sy = 0.0;
    for (final n in selected) {
      sx += (n['x'] as num?)?.toDouble() ?? 0;
      sy += (n['y'] as num?)?.toDouble() ?? 0;
      buf.writeln('【${n['type']}】${n['title']}：${n['body']}');
      try {
        final l = jsonDecode('${n['source_refs_json'] ?? '[]'}');
        if (l is List) {
          for (final x in l) {
            if (x is Map) refs.add(Map<String, dynamic>.from(x));
          }
        }
      } catch (_) {}
    }
    final nx = sx / selected.length + 260;
    final ny = sy / selected.length;

    String body;
    String title = '融合观点';
    final pid = ProviderService.firstId();
    if (pid != null) {
      try {
        body = await ProviderService.chat(
          providerId: pid,
          prompt: '请把以下${selected.length}个画布节点融合成一个新的观点，保留关键差异，'
              '不要编造，用中文写 3-6 句：\n${buf.toString()}',
          system: '你是知忆的画布助手，擅长把多个想法融合成一个清晰的新观点。',
        );
      } catch (_) {
        body = _localMerge(selected);
        title = '融合观点（本地合并）';
      }
    } else {
      body = _localMerge(selected);
      title = '融合观点（本地合并，未配置模型）';
    }
    final id = _db.newId('node');
    _insertNode(id, boardId, '结论', title, body, nx, ny, refs);
    for (final n in selected) {
      addEdge(boardId, '${n['id']}', id, rel: '融合');
    }
    return id;
  }

  static String _localMerge(List<Map<String, Object?>> selected) {
    final b = StringBuffer('（本地合并，未调用模型）\n');
    for (final n in selected) {
      b.writeln('· ${n['title']}：${n['body']}');
    }
    return b.toString().trim();
  }

  static void _insertNode(String id, String boardId, String type, String title,
      String body, double x, double y, List<Map<String, dynamic>> refs) {
    final raw = _db.raw!;
    final now = DateTime.now().millisecondsSinceEpoch;
    raw.execute(
      'INSERT INTO canvas_nodes(id, board_id, repo_id, type, title, body, x, y, source_refs_json, created_ts, updated_ts) '
      'VALUES(?,?,?,?,?,?,?,?,?,?,?)',
      [id, boardId, _db.repoId, type, title, body, x, y, jsonEncode(refs),
       now, now],
    );
  }
}
