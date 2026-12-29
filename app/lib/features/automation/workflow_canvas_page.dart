import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/db/zy_db.dart';
import '../../core/rule/rule_engine.dart';
import '../../core/undo/undo_service.dart';
import '../../core/theme/zc.dart';
import '../../core/ui/exit_app.dart';
import '../runs/run_history_page.dart';

/// 工作流画布：查看节点与连线、双指缩放、拖动节点（位置保存）
class WorkflowCanvasPage extends StatefulWidget {
  final String workflowId;
  final String name;

  const WorkflowCanvasPage(
      {super.key, required this.workflowId, required this.name});

  @override
  State<WorkflowCanvasPage> createState() => _WorkflowCanvasPageState();
}

class _WorkflowCanvasPageState extends State<WorkflowCanvasPage> {
  Map<String, dynamic>? _dag;
  final Map<String, dynamic> _nodes = {};
  final Map<String, Offset> _pos = {};
  double _w = 900;
  double _h = 600;
  String? _lastSavedDag;
  double _scale = 1.0;
  Offset _offset = Offset.zero;
  Size _viewSize = Size.zero;
  String? _dragId;
  Offset? _scaleStartFocal;
  Offset? _scaleStartOffset;
  double _scaleStartScale = 1.0;

  static const nodeTypes = [
    'extract', 'condition', 'memory', 'summary', 'todo', 'ai',
    'diagnose', 'todosFromText', 'notify', 'http', 'confirm', 'file',
    'calendar', 'script', 'shizuku', 'autoFill', 'stop'
  ];

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _zoom(double factor) {
    final center = Offset(_viewSize.width / 2, _viewSize.height / 2);
    final contentPoint = (center - _offset) / _scale;
    final ns = (_scale * factor).clamp(0.4, 2.0).toDouble();
    setState(() {
      _scale = ns;
      _offset = center - contentPoint * ns;
    });
  }

  void _resetView() {
    setState(() {
      _scale = 1.0;
      _offset = Offset.zero;
    });
  }

  void _fitAll() {
    if (_pos.isEmpty || _viewSize.isEmpty) return;
    var minX = double.infinity, minY = double.infinity;
    var maxX = -double.infinity, maxY = -double.infinity;
    for (final p in _pos.values) {
      minX = math.min(minX, p.dx);
      minY = math.min(minY, p.dy);
      maxX = math.max(maxX, p.dx + 166);
      maxY = math.max(maxY, p.dy + 68);
    }
    const pad = 48.0;
    final sx = (_viewSize.width - pad * 2) / math.max(1, maxX - minX);
    final sy = (_viewSize.height - pad * 2) / math.max(1, maxY - minY);
    final ns = math.min(sx, sy).clamp(0.4, 2.0).toDouble();
    final contentCenter = Offset((minX + maxX) / 2, (minY + maxY) / 2);
    setState(() {
      _scale = ns;
      _offset = Offset(_viewSize.width / 2, _viewSize.height / 2) -
          contentCenter * ns;
    });
  }

  String? _nodeAt(Offset canvas, double scale) {
    for (final e in _pos.entries) {
      final p = e.value;
      if (canvas.dx >= p.dx &&
          canvas.dx <= p.dx + 166 &&
          canvas.dy >= p.dy &&
          canvas.dy <= p.dy + 68) {
        return e.key;
      }
    }
    return null;
  }

  void _autoLayout() {
    final nodes = _nodes;
    if (nodes.isEmpty) return;
    final depth = <String, int>{};
    final entry = '${_dag?['entry'] ?? ''}';
    final queue = <String>[];
    if (nodes.containsKey(entry)) {
      depth[entry] = 0;
      queue.add(entry);
    }
    while (queue.isNotEmpty) {
      final cur = queue.removeAt(0);
      final node = nodes[cur] as Map;
      for (final k in ['next', 'onTrue', 'onFalse', 'onError']) {
        final t = node[k];
        if (t is String && nodes.containsKey(t) && !depth.containsKey(t)) {
          depth[t] = (depth[cur] ?? 0) + 1;
          queue.add(t);
        }
      }
    }
    for (final id in nodes.keys) {
      depth.putIfAbsent(id, () => 0);
    }
    final rows = <int, int>{};
    var maxX = 900.0, maxY = 600.0;
    setState(() {
      for (final id in nodes.keys) {
        final d = depth[id] ?? 0;
        final r = rows[d] ?? 0;
        rows[d] = r + 1;
        final p = Offset(40 + d * 210.0, 36 + r * 112.0);
        _pos[id] = p;
        maxX = p.dx > maxX ? p.dx + 220 : maxX;
        maxY = p.dy > maxY ? p.dy + 120 : maxY;
      }
      _w = maxX.clamp(900, 2800).toDouble();
      _h = maxY.clamp(600, 2000).toDouble();
      final list = _dagNodes();
      for (final n in list) {
        final p = _pos['${n['id']}'];
        if (p != null) n['pos'] = [p.dx, p.dy];
      }
      if (_dag != null) _dag!['nodes'] = list;
    });
    _savePositions();
  }

  Widget _tool(IconData icon, String label, VoidCallback onTap) {
    return TextButton.icon(
      onPressed: onTap,
      icon: Icon(icon, size: 15, color: Zc.text2),
      label: Text(label, style: const TextStyle(fontSize: 11, color: Zc.text2)),
      style: TextButton.styleFrom(
        visualDensity: VisualDensity.compact,
        padding: const EdgeInsets.symmetric(horizontal: 8),
      ),
    );
  }

  void _load() {
    final def = ZyDb.instance.workflowDefById(widget.workflowId);
    if (def == null) return;
    try {
      final dag = Map<String, dynamic>.from(
          jsonDecode('${def['dag_json']}') as Map);
      final nodes = <String, dynamic>{};
      for (final n in (dag['nodes'] as List? ?? <dynamic>[])) {
        if (n is Map) nodes['${n['id']}'] = n;
      }
      final depth = <String, int>{};
      final entry = '${dag['entry'] ?? ''}';
      if (nodes.containsKey(entry)) {
        final queue = <String>[entry];
        depth[entry] = 0;
        while (queue.isNotEmpty) {
          final cur = queue.removeAt(0);
          final node = nodes[cur] as Map;
          for (final k in ['next', 'onTrue', 'onFalse', 'onError']) {
            final t = node[k];
            if (t is String &&
                nodes.containsKey(t) &&
                !depth.containsKey(t)) {
              depth[t] = (depth[cur] ?? 0) + 1;
              queue.add(t);
            }
          }
        }
      }
      final pos = <String, Offset>{};
      final rows = <int, int>{};
      for (final id in nodes.keys) {
        final n = nodes[id] as Map;
        final p = n['pos'];
        if (p is List &&
            p.length == 2 &&
            p[0] is num &&
            p[1] is num) {
          pos[id] = Offset((p[0] as num).toDouble(), (p[1] as num).toDouble());
          continue;
        }
        final d = depth[id] ?? 0;
        final row = rows[d] ?? 0;
        rows[d] = row + 1;
        pos[id] = Offset(40 + d * 200.0, 30 + row * 100.0);
      }
      var w = 900.0, h = 600.0;
      for (final p in pos.values) {
        w = math.max(w, p.dx + 220);
        h = math.max(h, p.dy + 160);
      }
      if (!mounted) return;
      setState(() {
        _dag = dag;
        _nodes
          ..clear()
          ..addAll(nodes);
        _pos
          ..clear()
          ..addAll(pos);
        _w = w;
        _h = h;
        _lastSavedDag = jsonEncode(dag);
      });
    } catch (_) {}
  }

  void _savePositions() {
    final dag = _dag;
    if (dag == null) return;
    final nodes = (dag['nodes'] as List? ?? <dynamic>[]);
    for (final n in nodes) {
      if (n is Map) {
        final p = _pos['${n['id']}'];
        if (p != null) n['pos'] = [p.dx, p.dy];
      }
    }
    ZyDb.instance.saveWorkflowDag(widget.workflowId, jsonEncode(dag));
  }

  void _showNode(Map node) {
    final json = const JsonEncoder.withIndent('  ').convert(node);
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Zc.bg1,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => ZySheetClose(child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('节点 · ${node['type'] ?? ''}',
                style: const TextStyle(
                    fontSize: 16, fontWeight: FontWeight.w600)),
            const SizedBox(height: 10),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 280),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Zc.inputFill,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Zc.line),
                ),
                child: SingleChildScrollView(
                  child: SelectableText(json,
                      style: const TextStyle(
                          fontSize: 11,
                          height: 1.55,
                          color: Zc.text2,
                          fontFamily: 'monospace')),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () {
                    Navigator.pop(ctx);
                    _editNodeJson(node);
                  },
                  child: const Text('编辑 JSON', style: TextStyle(fontSize: 12.5)),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton(
                  onPressed: () {
                    Navigator.pop(ctx);
                    _deleteNode(node);
                  },
                  child: const Text('删除节点',
                      style: TextStyle(fontSize: 12.5, color: Zc.danger)),
                ),
              ),
            ]),
          ],
        ),
      )),
    );
  }

  Future<void> _dryRunDialog() async {
    final c = TextEditingController(text: '测试通知：您的验证码是 123456');
    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('试跑（不落库）'),
        content: TextField(
          controller: c,
          maxLines: 3,
          autofocus: true,
          decoration: const InputDecoration(hintText: '输入一条测试文本'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('取消')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('开始试跑')),
        ],
      ),
    );
    if (go != true) return;
    final trace = await RuleEngine.dryRun(widget.workflowId, c.text.trim());
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('试跑结果（未落库 / 未真正发送）'),
        content: SizedBox(
          width: double.maxFinite,
          height: 320,
          child: trace.isEmpty
              ? const Center(
                  child: Text('这条规则没有可执行节点，或起点为空',
                      style: TextStyle(fontSize: 12, color: Zc.text3)))
              : ListView(
                  children: trace
                      .map((t) => ListTile(
                            dense: true,
                            title: Text('${t['node'] ?? ''}  ·  ${t['type'] ?? ''}',
                                style: const TextStyle(fontSize: 13)),
                            subtitle: Text('→ ${t['next'] ?? ''}  ${t['status'] ?? ''}',
                                style: const TextStyle(fontSize: 11)),
                            trailing: Text('${t['duration_ms'] ?? 0}ms',
                                style: const TextStyle(fontSize: 10.5, color: Zc.text3)),
                          ))
                      .toList(),
                ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('关闭')),
        ],
      ),
    );
  }

  void _saveDag() {
    final dag = _dag;
    if (dag == null) return;
    final old = _lastSavedDag;
    final cyc = RuleEngine.findCycle(dag);
    ZyDb.instance.saveWorkflowDag(widget.workflowId, jsonEncode(dag));
    if (old != null) {
      UndoService.instance.push('编辑规则：${widget.name}', [
        {
          'sql':
              'UPDATE workflow_defs SET dag_json=? WHERE id=? AND repo_id=?',
          'args': [old, widget.workflowId, ZyDb.instance.repoId]
        }
      ]);
    }
    _load();
    if (cyc.isNotEmpty) {
      try {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('提示：规则有环路（${cyc.join(' → ')}），运行时会直接判失败')));
      } catch (_) {}
    }
  }

  List<Map<String, dynamic>> _dagNodes() {
    final dag = _dag;
    if (dag == null) return <Map<String, dynamic>>[];
    final list = dag['nodes'];
    if (list is! List) return <Map<String, dynamic>>[];
    return list
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  Map<String, dynamic> _defaultNode(String type, String id) {
    switch (type) {
      case 'extract':
        return {'id': id, 'type': 'extract', 'pattern': '(.+)', 'group': 1, 'as': 'value', 'next': ''};
      case 'condition':
        return {'id': id, 'type': 'condition', 'field': 'value', 'op': 'exists', 'onTrue': '', 'onFalse': ''};
      case 'memory':
        return {'id': id, 'type': 'memory', 'layer': 'episodic', 'title': '', 'body': '{{event.original_text}}', 'next': ''};
      case 'summary':
        return {'id': id, 'type': 'summary', 'text': '', 'next': ''};
      case 'todo':
        return {'id': id, 'type': 'todo', 'title': '', 'dueHours': 24, 'next': ''};
      case 'ai':
        return {'id': id, 'type': 'ai', 'prompt': '', 'as': 'ai', 'next': '', 'onError': ''};
      case 'diagnose':
        return {'id': id, 'type': 'diagnose', 'next': '', 'onError': ''};
      case 'todosFromText':
        return {'id': id, 'type': 'todosFromText', 'field': 'ai', 'next': ''};
      case 'notify':
        return {'id': id, 'type': 'notify', 'title': '知忆提醒',
                'body': '{{event.original_text}}', 'next': ''};
      case 'http':
        return {'id': id, 'type': 'http', 'url': '', 'method': 'GET',
                'headers': {}, 'body': '', 'as': 'http', 'next': '', 'onError': ''};
      case 'confirm':
        return {'id': id, 'type': 'confirm', 'text': '需要你确认', 'next': ''};
      case 'file':
        return {'id': id, 'type': 'file', 'name': 'note.txt',
                'content': '{{event.original_text}}', 'next': ''};
      case 'calendar':
        return {'id': id, 'type': 'calendar',
                'title': '日程：{{event.original_text}}', 'dueHours': 24,
                'next': ''};
      case 'script':
        return {'id': id, 'type': 'script',
                'template': '{{event.original_text}}', 'as': 'script',
                'next': ''};
      case 'shizuku':
        return {'id': id, 'type': 'shizuku', 'command': '',
                'as': 'shizuku_out', 'next': '', 'onError': ''};
      case 'autoFill':
        return {'id': id, 'type': 'autoFill', 'text': '{{value}}',
                'next': '', 'onError': ''};
      default:
        return {'id': id, 'type': 'stop'};
    }
  }

  Future<void> _addNode() async {
    final idc = TextEditingController(
        text: 'n_${DateTime.now().millisecondsSinceEpoch % 100000}');
    String type = 'extract';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => AlertDialog(
          title: const Text('添加节点'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            DropdownButtonFormField<String>(
              value: type,
              items: nodeTypes
                  .map((t) => DropdownMenuItem(
                      value: t, child: Text(t, style: const TextStyle(fontSize: 13))))
                  .toList(),
              onChanged: (v) {
                if (v != null) setSheet(() => type = v);
              },
            ),
            const SizedBox(height: 10),
            TextField(
                controller: idc,
                decoration: const InputDecoration(hintText: '节点 ID')),
          ]),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('取消')),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('添加')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    final id = idc.text.trim();
    if (id.isEmpty) return;
    final list = _dagNodes();
    if (list.any((n) => '${n['id']}' == id)) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('节点 ID 已存在')));
      return;
    }
    list.add(_defaultNode(type, id));
    final dag = _dag;
    if (dag != null) {
      dag['nodes'] = list;
    }
    _saveDag();
  }

  Future<void> _connect() async {
    final list = _dagNodes();
    if (list.length < 2) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('至少需要两个节点才能连线')));
      return;
    }
    String from = '${list.first['id']}';
    String to = '${list[1]['id']}';
    String field = 'next';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => AlertDialog(
          title: const Text('连线'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            DropdownButtonFormField<String>(
              value: from,
              items: list
                  .map((n) => DropdownMenuItem(
                      value: '${n['id']}',
                      child: Text('${n['id']} (${n['type']})',
                          style: const TextStyle(fontSize: 12))))
                  .toList(),
              onChanged: (v) {
                if (v != null) setSheet(() => from = v);
              },
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              value: field,
              items: const ['next', 'onTrue', 'onFalse', 'onError']
                  .map((f) => DropdownMenuItem(
                      value: f, child: Text(f, style: const TextStyle(fontSize: 13))))
                  .toList(),
              onChanged: (v) {
                if (v != null) setSheet(() => field = v);
              },
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              value: to,
              items: list
                  .map((n) => DropdownMenuItem(
                      value: '${n['id']}',
                      child: Text('${n['id']} (${n['type']})',
                          style: const TextStyle(fontSize: 12))))
                  .toList(),
              onChanged: (v) {
                if (v != null) setSheet(() => to = v);
              },
            ),
          ]),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('取消')),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('连接')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    if (from == to) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('不能连自己')));
      return;
    }
    for (final n in list) {
      if ('${n['id']}' == from) n[field] = to;
    }
    final dag = _dag;
    if (dag != null) {
      dag['nodes'] = list;
    }
    _saveDag();
  }

  Future<void> _editNodeJson(Map node) async {
    final c = TextEditingController(
        text: const JsonEncoder.withIndent('  ').convert(node));
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('编辑节点 JSON'),
        content: SizedBox(
          width: double.maxFinite,
          height: 320,
          child: TextField(
            controller: c,
            maxLines: null,
            expands: true,
            style: const TextStyle(fontSize: 12, fontFamily: 'monospace'),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('取消')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('保存')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      final m = jsonDecode(c.text);
      if (m is! Map || '${m['id']}' != '${node['id']}') {
        throw const FormatException();
      }
      final list = _dagNodes();
      for (var i = 0; i < list.length; i++) {
        if ('${list[i]['id']}' == '${node['id']}') {
          list[i] = Map<String, dynamic>.from(m);
        }
      }
      final dag = _dag;
    if (dag != null) {
      dag['nodes'] = list;
    }
      _saveDag();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('JSON 不合法，或节点 id 被改动')));
    }
  }

  Future<void> _deleteNode(Map node) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除节点'),
        content: Text('确定删除节点「${node['id']}」？'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('取消')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('删除')),
        ],
      ),
    );
    if (ok != true) return;
    final id = '${node['id']}';
    final list = _dagNodes().where((n) => '${n['id']}' != id).toList();
    for (final n in list) {
      for (final k in ['next', 'onTrue', 'onFalse', 'onError']) {
        if ('${n[k]}' == id) n[k] = '';
      }
    }
    final dag = _dag;
    if (dag != null) {
      dag['nodes'] = list;
      if ('${dag['entry']}' == id) {
        dag['entry'] = list.isEmpty ? '' : '${list.first['id']}';
      }
    }
    _saveDag();
  }

  IconData _typeIcon(String type) {
    switch (type) {
      case 'extract': return Icons.filter_alt_outlined;
      case 'condition': return Icons.call_split;
      case 'diagnose': return Icons.biotech_outlined;
      case 'memory': return Icons.psychology_outlined;
      case 'summary': return Icons.summarize_outlined;
      case 'todo': return Icons.checklist_outlined;
      case 'todosFromText': return Icons.playlist_add_check;
      case 'ai': return Icons.auto_awesome;
      case 'notify': return Icons.notifications_active_outlined;
      case 'http': return Icons.http;
      case 'confirm': return Icons.help_outline;
      case 'file': return Icons.insert_drive_file_outlined;
      case 'calendar': return Icons.event_outlined;
      case 'script': return Icons.code;
      case 'shizuku': return Icons.terminal;
      case 'autoFill': return Icons.keyboard_outlined;
      case 'stop': return Icons.stop_circle_outlined;
      default: return Icons.widgets_outlined;
    }
  }

  Color _typeColor(String type) {
    switch (type) {
      case 'extract':
      case 'condition':
      case 'diagnose':
        return Zc.cyan;
      case 'memory':
      case 'summary':
        return Zc.accent2;
      case 'todo':
      case 'todosFromText':
        return Zc.ok;
      case 'ai':
        return Zc.warn;
      default:
        return Zc.text3;
    }
  }

  Widget _nodeCard(String id, Map node) {
    final color = _typeColor('${node['type']}');
    return Container(
      width: 166,
      padding: const EdgeInsets.fromLTRB(12, 8, 10, 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [color.withOpacity(0.20), Zc.surfHi.withOpacity(0.96)],
          stops: const [0.0, 0.55],
        ),
        border: Border.all(color: color.withOpacity(0.55)),
        boxShadow: [
          BoxShadow(
              color: color.withOpacity(0.22),
              blurRadius: 18,
              spreadRadius: -4,
              offset: const Offset(0, 4)),
          BoxShadow(
              color: const Color(0xFF37525A).withOpacity(0.18),
              blurRadius: 16,
              offset: const Offset(0, 8)),
        ],
      ),
      child: Row(
        children: [
          Container(
              width: 4,
              height: 34,
              decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(2))),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(children: [
                  Icon(_typeIcon('${node['type']}'), size: 14, color: color),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text('${node['type']}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: color)),
                  ),
                ]),
                const SizedBox(height: 2),
                Text(id,
                    style: const TextStyle(fontSize: 10.5, color: Zc.text3)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: Text(widget.name, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert, color: Zc.text2),
            onSelected: (v) {
              if (v == 'add') _addNode();
              if (v == 'link') _connect();
              if (v == 'dry') _dryRunDialog();
            },
            itemBuilder: (ctx) => const [
              PopupMenuItem(value: 'add', child: Text('添加节点')),
              PopupMenuItem(value: 'link', child: Text('连线')),
              PopupMenuItem(value: 'dry', child: Text('试跑（不落库）')),
            ],
          ),
          IconButton(
            tooltip: '运行历史',
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => RunHistoryPage(
                    workflowId: widget.workflowId,
                    workflowName: widget.name))),
            icon: const Icon(Icons.history, size: 20, color: Zc.text2),
          ),
        ],
      ),
      body: _dag == null
          ? const Center(
              child: Text('这条规则没有可显示的画布',
                  style: TextStyle(fontSize: 12, color: Zc.text3)))
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 2, 12, 6),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(children: [
                      _tool(Icons.add, '节点', _addNode),
                      _tool(Icons.link, '连线', _connect),
                      _tool(Icons.auto_awesome_motion, '自动布局', _autoLayout),
                      _tool(Icons.zoom_in, '放大', () => _zoom(1.2)),
                      _tool(Icons.zoom_out, '缩小', () => _zoom(0.84)),
                      _tool(Icons.fit_screen, '适应画布', _fitAll),
                      _tool(Icons.center_focus_strong, '复位', _resetView),
                      _tool(Icons.play_circle_outline, '试跑', _dryRunDialog),
                      const SizedBox(width: 6),
                      const Text('双指缩放 · 拖动节点即保存 · 点节点看配置',
                          style: TextStyle(fontSize: 10, color: Zc.text3)),
                    ]),
                  ),
                ),
                Expanded(
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: LayoutBuilder(builder: (context, c) {
                          _viewSize = Size(c.maxWidth, c.maxHeight);
                          return GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTapUp: (d) {
                              final id = _nodeAt(
                                  (d.localPosition - _offset) / _scale, _scale);
                              if (id != null) {
                                _showNode(_nodes[id] as Map);
                              }
                            },
                            onScaleStart: (d) {
                              _scaleStartFocal = d.localFocalPoint;
                              _scaleStartOffset = _offset;
                              _scaleStartScale = _scale;
                              if (d.pointerCount == 1) {
                                final id = _nodeAt(
                                    (d.localFocalPoint - _offset) / _scale,
                                    _scale);
                                if (id != null) _dragId = id;
                              }
                            },
                            onScaleUpdate: (d) {
                              if (_dragId != null && d.pointerCount <= 1) {
                                final p = _pos[_dragId!];
                                if (p != null) {
                                  setState(() {
                                    _pos[_dragId!] = p +
                                        d.focalPointDelta / _scale;
                                  });
                                }
                                return;
                              }
                              final startFocal =
                                  _scaleStartFocal ?? d.localFocalPoint;
                              final startOffset = _scaleStartOffset ?? _offset;
                              final startScale = _scaleStartScale;
                              final ns = (startScale * d.scale)
                                  .clamp(0.4, 2.0)
                                  .toDouble();
                              final contentPoint =
                                  (startFocal - startOffset) / startScale;
                              setState(() {
                                _scale = ns;
                                _offset =
                                    d.localFocalPoint - contentPoint * ns;
                              });
                            },
                            onScaleEnd: (d) {
                              if (_dragId != null) {
                                _dragId = null;
                                _savePositions();
                              }
                              _scaleStartFocal = null;
                              _scaleStartOffset = null;
                            },
                            child: ClipRect(
                              child: Stack(
                                children: [
                                  Positioned(
                                    left: _offset.dx,
                                    top: _offset.dy,
                                    child: Transform.scale(
                                      scale: _scale,
                                      alignment: Alignment.topLeft,
                                      child: SizedBox(
                                        width: _w,
                                        height: _h,
                                        child: Stack(
                                          children: [
                                            Positioned.fill(
                                              child: IgnorePointer(
                                                child: CustomPaint(
                                                    painter: _WfGridPainter()),
                                              ),
                                            ),
                                            Positioned.fill(
                                              child: CustomPaint(
                                                painter: _EdgePainter(
                                                    _nodes, _pos),
                                              ),
                                            ),
                                            for (final id in _nodes.keys)
                                              if (_pos[id] != null)
                                                Positioned(
                                                  left: _pos[id]!.dx,
                                                  top: _pos[id]!.dy,
                                                  child: _nodeCard(
                                                      id, _nodes[id] as Map),
                                                ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        }),
                      ),
                      Positioned(
                        right: 12,
                        bottom: 12,
                        child: _WfMinimap(
                          nodes: _nodes,
                          pos: _pos,
                          canvasW: _w,
                          canvasH: _h,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}

class _EdgePainter extends CustomPainter {
  final Map<String, dynamic> nodes;
  final Map<String, Offset> pos;

  _EdgePainter(this.nodes, this.pos);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Zc.accent.withOpacity(0.55)
      ..strokeWidth = 1.4
      ..style = PaintingStyle.stroke;
    final glow = Paint()
      ..color = Zc.accent.withOpacity(0.16)
      ..strokeWidth = 4.5
      ..style = PaintingStyle.stroke
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5);
    for (final entry in nodes.entries) {
      final from = pos[entry.key];
      if (from == null) continue;
      final node = entry.value as Map;
      for (final k in ['next', 'onTrue', 'onFalse', 'onError']) {
        final t = node[k];
        if (t is! String) continue;
        final to = pos[t];
        if (to == null) continue;
        final a = Offset(from.dx + 166, from.dy + 30);
        final b = Offset(to.dx, to.dy + 30);
        final midX = (a.dx + b.dx) / 2;
        final path = Path()
          ..moveTo(a.dx, a.dy)
          ..cubicTo(midX, a.dy, midX, b.dy, b.dx, b.dy);
        canvas.drawPath(path, glow);
        canvas.drawPath(path, paint);
        canvas.drawCircle(b, 2.4, Paint()..color = Zc.accent);
        canvas.drawCircle(
            b,
            5,
            Paint()
              ..color = Zc.accent.withOpacity(0.18)
              ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4));
        final label = k == 'onTrue'
            ? '是'
            : (k == 'onFalse' ? '否' : (k == 'onError' ? '异常' : ''));
        if (label.isNotEmpty) {
          final tp = TextPainter(
            text: TextSpan(
                text: label,
                style: const TextStyle(fontSize: 8.5, color: Zc.text2)),
            textDirection: TextDirection.ltr,
          )..layout();
          final mid = Offset((a.dx + b.dx) / 2, (a.dy + b.dy) / 2);
          final r = RRect.fromRectAndRadius(
            Rect.fromCenter(
                center: mid, width: tp.width + 10, height: tp.height + 5),
            const Radius.circular(6),
          );
          canvas.drawRRect(
              r, Paint()..color = Zc.bg1.withOpacity(0.88));
          tp.paint(canvas, Offset(mid.dx - tp.width / 2, mid.dy - tp.height / 2));
        }
      }
    }
  }

  @override
  bool shouldRepaint(_EdgePainter old) => true;
}


class _WfGridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = Zc.text3.withOpacity(0.18);
    const step = 40.0;
    for (double y = 0; y < size.height; y += step) {
      for (double x = 0; x < size.width; x += step) {
        canvas.drawCircle(Offset(x, y), 0.7, p);
      }
    }
  }

  @override
  bool shouldRepaint(_WfGridPainter old) => false;
}


/// 规则画布小地图：节点/连线缩略图（装饰+定位，不拦截手势）
class _WfMinimap extends StatelessWidget {
  final Map<String, dynamic> nodes;
  final Map<String, Offset> pos;
  final double canvasW;
  final double canvasH;
  const _WfMinimap({
    required this.nodes,
    required this.pos,
    required this.canvasW,
    required this.canvasH,
  });

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        width: 154,
        height: 96,
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.68),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.white.withOpacity(0.85)),
          boxShadow: [
            BoxShadow(
                color: const Color(0xFF37525A).withOpacity(0.16),
                blurRadius: 16,
                offset: const Offset(0, 6))
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: CustomPaint(
            painter: _WfMinimapPainter(
              nodes: nodes,
              pos: pos,
              canvasW: canvasW,
              canvasH: canvasH,
            ),
          ),
        ),
      ),
    );
  }
}

class _WfMinimapPainter extends CustomPainter {
  final Map<String, dynamic> nodes;
  final Map<String, Offset> pos;
  final double canvasW;
  final double canvasH;
  _WfMinimapPainter({
    required this.nodes,
    required this.pos,
    required this.canvasW,
    required this.canvasH,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (canvasW <= 0 || canvasH <= 0) return;
    final scale = math.min((size.width - 12) / canvasW,
        (size.height - 12) / canvasH);
    final dx = (size.width - canvasW * scale) / 2;
    final dy = (size.height - canvasH * scale) / 2;
    Offset map(Offset p) => Offset(dx + p.dx * scale, dy + p.dy * scale);
    if (scale <= 0) return;
    final line = Paint()
      ..color = Zc.accent.withOpacity(0.22)
      ..strokeWidth = 0.6;
    for (final entry in nodes.entries) {
      final from = pos[entry.key];
      if (from == null) continue;
      final node = entry.value as Map;
      for (final k in ['next', 'onTrue', 'onFalse', 'onError']) {
        final t = node[k];
        if (t is! String) continue;
        final to = pos[t];
        if (to == null) continue;
        canvas.drawLine(
            map(Offset(from.dx + 166, from.dy + 30)),
            map(Offset(to.dx, to.dy + 30)),
            line);
      }
    }
    for (final entry in nodes.entries) {
      final p = pos[entry.key];
      if (p == null) continue;
      final r = RRect.fromRectAndRadius(
        Rect.fromLTWH(
            map(p).dx, map(p).dy, 166 * scale, 50 * scale),
        Radius.circular(2),
      );
      canvas.drawRRect(r, Paint()..color = Zc.accent.withOpacity(0.42));
      canvas.drawRRect(
          r,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.5
            ..color = Colors.white.withOpacity(0.7));
    }
  }

  @override
  bool shouldRepaint(_WfMinimapPainter old) => true;
}
