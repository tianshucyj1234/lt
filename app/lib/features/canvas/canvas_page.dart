import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/ai/ai_draft.dart';
import '../../core/canvas/canvas_service.dart';
import '../../core/provider/provider_service.dart';
import '../../core/settings/app_settings.dart';
import '../../core/theme/zc.dart';
import '../../core/ui/exit_app.dart';
import '../../widgets/zc_widgets.dart';
import '../ai/ai_workspace_page.dart';
import '../event/event_detail_page.dart';

/// 主题 / 观点画布（自由拖动 + 融合 + 关联 + 来源）
class CanvasPage extends StatefulWidget {
  final String boardId;
  final String boardName;

  const CanvasPage({super.key, required this.boardId, required this.boardName});

  @override
  State<CanvasPage> createState() => _CanvasPageState();
}

class _CanvasPageState extends State<CanvasPage> {
  List<Map<String, Object?>> _nodes = const [];
  List<Map<String, Object?>> _edges = const [];
  List<Map<String, Object?>> _groups = const [];
  double _w = 1200;
  double _h = 900;
  final GlobalKey _canvasKey = GlobalKey();
  String? _linkFrom;
  Offset? _linkEnd;
  final List<Map<String, dynamic>> _undoStack = [];
  final List<Map<String, dynamic>> _redoStack = [];
  double _scale = 1.0;
  Offset _offset = Offset.zero;
  Size _viewSize = Size.zero;
  String? _dragNode;
  Offset? _scaleStartFocal;
  Offset? _scaleStartOffset;
  double _scaleStartScale = 1.0;

  static const _types = ['主题', '观点', '素材', '结论'];

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    final n = CanvasService.nodes(widget.boardId);
    final e = CanvasService.edges(widget.boardId);
    final g = CanvasService.groups(widget.boardId);
    var w = 1200.0, h = 900.0;
    for (final x in n) {
      w = math.max(w, ((x['x'] as num?)?.toDouble() ?? 0) + 260);
      h = math.max(h, ((x['y'] as num?)?.toDouble() ?? 0) + 200);
    }
    if (!mounted) return;
    setState(() {
      _nodes = n.map((e) => Map<String, Object?>.from(e)).toList();
      _edges = e.map((e) => Map<String, Object?>.from(e)).toList();
      _groups = g.map((e) => Map<String, Object?>.from(e)).toList();
      _w = w;
      _h = h;
    });
  }

  Color _typeColor(String type) {
    switch (type) {
      case '主题':
        return Zc.cyan;
      case '观点':
        return Zc.accent;
      case '素材':
        return Zc.accent2;
      case '结论':
        return Zc.ok;
      default:
        return Zc.text3;
    }
  }

  void _snapshot() {
    _undoStack.add(CanvasService.snapshot(widget.boardId));
    if (_undoStack.length > 30) _undoStack.removeAt(0);
    _redoStack.clear();
  }

  void _undo() {
    if (_undoStack.isEmpty) return;
    _redoStack.add(CanvasService.snapshot(widget.boardId));
    CanvasService.restore(widget.boardId, _undoStack.removeLast());
    _load();
  }

  void _redo() {
    if (_redoStack.isEmpty) return;
    _undoStack.add(CanvasService.snapshot(widget.boardId));
    CanvasService.restore(widget.boardId, _redoStack.removeLast());
    _load();
  }

  Future<void> _createGroup() async {
    if (_nodes.length < 2) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('至少需要两个节点才能分组')));
      return;
    }
    final nameC = TextEditingController(text: '分组 ${_groups.length + 1}');
    final selected = <String>{};
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => AlertDialog(
          title: const Text('新建分组'),
          content: SizedBox(
            width: double.maxFinite,
            height: 380,
            child: Column(
              children: [
                TextField(
                    controller: nameC,
                    decoration: const InputDecoration(hintText: '分组名')),
                const SizedBox(height: 8),
                Expanded(
                  child: ListView(
                    children: _nodes
                        .map((n) => CheckboxListTile(
                              dense: true,
                              value: selected.contains('${n['id']}'),
                              title: Text('${n['title']}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 13)),
                              onChanged: (v) {
                                setSheet(() {
                                  if (v == true) {
                                    selected.add('${n['id']}');
                                  } else {
                                    selected.remove('${n['id']}');
                                  }
                                });
                              },
                            ))
                        .toList(),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('取消')),
            FilledButton(
                onPressed: selected.isEmpty
                    ? null
                    : () => Navigator.pop(ctx, true),
                child: const Text('创建')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    _snapshot();
    final name = nameC.text.trim();
    CanvasService.createGroup(
        widget.boardId, name.isEmpty ? '分组' : name, selected.toList());
    _load();
  }

  Future<void> _manageGroups() async {
    if (_groups.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('还没有分组，先点「新建分组」')));
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Zc.bg1,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => ZySheetClose(child: StatefulBuilder(
        builder: (ctx, setSheet) {
          final gs = CanvasService.groups(widget.boardId);
          return ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.all(16),
            children: [
              const Padding(
                padding: EdgeInsets.only(bottom: 8),
                child: Text('管理分组',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
              ),
              if (gs.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 20),
                  child: Text('还没有分组',
                      style: TextStyle(fontSize: 12, color: Zc.text3)),
                ),
              for (final g in gs)
                ListTile(
                  dense: true,
                  title: Text('${g['name']}',
                      style: const TextStyle(fontSize: 13)),
                  trailing: IconButton(
                    tooltip: '删除分组',
                    icon: const Icon(Icons.delete_outline,
                        size: 18, color: Zc.danger),
                    onPressed: () {
                      _snapshot();
                      CanvasService.deleteGroup('${g['id']}');
                      setSheet(() {});
                      _load();
                    },
                  ),
                ),
            ],
          );
        },
      )),
    );
  }

  Future<void> _newNode() async {
    final title = TextEditingController(text: '新节点');
    final body = TextEditingController();
    String type = '主题';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => AlertDialog(
          title: const Text('新建节点'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  value: type,
                  items: _types
                      .map((t) => DropdownMenuItem(
                          value: t,
                          child: Text(t, style: const TextStyle(fontSize: 13))))
                      .toList(),
                  onChanged: (v) {
                    if (v == null) return;
                    setSheet(() => type = v);
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                    controller: title,
                    decoration: const InputDecoration(hintText: '标题')),
                const SizedBox(height: 10),
                TextField(
                    controller: body,
                    maxLines: 4,
                    decoration: const InputDecoration(hintText: '内容（观点/素材）')),
              ],
            ),
          ),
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
    _snapshot();
    CanvasService.addNode(
      boardId: widget.boardId,
      type: type,
      title: title.text.trim().isEmpty ? '新节点' : title.text.trim(),
      body: body.text.trim(),
    );
    _load();
  }

  Future<void> _editNode(Map n) async {
    final title = TextEditingController(text: '${n['title'] ?? ''}');
    final body = TextEditingController(text: '${n['body'] ?? ''}');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('编辑节点'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                  controller: title,
                  decoration: const InputDecoration(hintText: '标题')),
              const SizedBox(height: 10),
              TextField(
                  controller: body,
                  maxLines: 6,
                  decoration: const InputDecoration(hintText: '内容')),
            ],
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
    _snapshot();
    CanvasService.updateNode('${n['id']}',
        title: title.text.trim(), body: body.text.trim());
    _load();
  }

  Future<void> _relate(Map n) async {
    final others = _nodes.where((x) => '${x['id']}' != '${n['id']}').toList();
    if (others.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('画布上还没有其他节点')));
      return;
    }
    String target = '${others.first['id']}';
    String rel = '相关';
    const rels = ['相关', '支撑', '矛盾', '融合'];
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => AlertDialog(
          title: const Text('建立关联'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                value: target,
                items: others
                    .map((o) => DropdownMenuItem(
                        value: '${o['id']}',
                        child: Text('${o['title']}',
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 13))))
                    .toList(),
                onChanged: (v) {
                  if (v != null) setSheet(() => target = v);
                },
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                value: rel,
                items: rels
                    .map((r) => DropdownMenuItem(
                        value: r,
                        child: Text(r, style: const TextStyle(fontSize: 13))))
                    .toList(),
                onChanged: (v) {
                  if (v != null) setSheet(() => rel = v);
                },
              ),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('取消')),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('关联')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    _snapshot();
    CanvasService.addEdge(widget.boardId, '${n['id']}', target, rel: rel);
    _load();
  }

  Future<void> _deleteNode(Map n) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除节点'),
        content: Text('确定删除「${n['title']}」？相关连线也会删除。'),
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
    _snapshot();
    CanvasService.deleteNode('${n['id']}');
    _load();
  }

  void _sources(Map n) {
    List refs = const [];
    try {
      final l = jsonDecode('${n['source_refs_json'] ?? '[]'}');
      if (l is List) refs = l;
    } catch (_) {}
    if (refs.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('这个节点没有来源引用')));
      return;
    }
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Zc.bg1,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => ZySheetClose(child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.all(16),
        children: [
          const Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: Text('来源引用', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
          ),
          ...refs.map((r) {
            final eid = r is Map ? '${r['event_id'] ?? ''}' : '';
            final title = r is Map ? '${r['title'] ?? '来源'}' : '$r';
            return ListTile(
              dense: true,
              title: Text(title, style: const TextStyle(fontSize: 13)),
              subtitle: Text(eid.isEmpty ? '记忆引用' : '点击查看原文',
                  style: const TextStyle(fontSize: 11, color: Zc.text3)),
              trailing: eid.isEmpty
                  ? null
                  : const Icon(Icons.chevron_right, color: Zc.text3),
              onTap: eid.isEmpty
                  ? null
                  : () {
                      Navigator.pop(ctx);
                      Navigator.of(context).push(MaterialPageRoute(
                          builder: (_) => EventDetailPage(eventId: eid)));
                    },
            );
          }),
        ],
      )),
    );
  }

  void _nodeSheet(Map n) {
    final refs = _refsCount(n);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Zc.bg1,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => SafeArea(child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
        child: SingleChildScrollView(child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              ZcPill('${n['type']}', color: _typeColor('${n['type']}')),
              const SizedBox(width: 8),
              Expanded(
                child: Text('${n['id']}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 10, color: Zc.text3)),
              ),
              IconButton(
                tooltip: '关闭',
                onPressed: () => Navigator.pop(ctx),
                icon: const Icon(Icons.close, size: 19, color: Zc.text2),
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints.tightFor(width: 40, height: 40),
                padding: EdgeInsets.zero,
              ),
            ]),
            const SizedBox(height: 10),
            Text('${n['title']}',
                style: const TextStyle(
                    fontSize: 17, fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            Text('${n['body'] ?? ''}',
                style: const TextStyle(
                    fontSize: 13, height: 1.6, color: Zc.text2)),
            const SizedBox(height: 14),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                OutlinedButton(
                    onPressed: () {
                      Navigator.pop(ctx);
                      _editNode(n);
                    },
                    child: const Text('编辑', style: TextStyle(fontSize: 12.5))),
                OutlinedButton(
                    onPressed: () {
                      Navigator.pop(ctx);
                      _expand(n);
                    },
                    child: const Text('AI 扩写', style: TextStyle(fontSize: 12.5))),
                OutlinedButton(
                    onPressed: () {
                      Navigator.pop(ctx);
                      _relate(n);
                    },
                    child: const Text('建立关联', style: TextStyle(fontSize: 12.5))),
                OutlinedButton(
                    onPressed: () {
                      Navigator.pop(ctx);
                      _manageEdges(n);
                    },
                    child: const Text('关联管理', style: TextStyle(fontSize: 12.5))),
                OutlinedButton(
                    onPressed: () {
                      Navigator.pop(ctx);
                      _sources(n);
                    },
                    child: Text('来源 $refs',
                        style: const TextStyle(fontSize: 12.5))),
                OutlinedButton(
                    onPressed: () {
                      Navigator.pop(ctx);
                      _deleteNode(n);
                    },
                    child: const Text('删除',
                        style: TextStyle(fontSize: 12.5, color: Zc.danger))),
              ],
            ),
          ],
        ),
          ),
        ),
      ),
    );
  }

  int _refsCount(Map n) {
    try {
      final l = jsonDecode('${n['source_refs_json'] ?? '[]'}');
      if (l is List) return l.length;
    } catch (_) {}
    return 0;
  }

  void _autoLayout() {
    _snapshot();
    final nodes = List<Map<String, Object?>>.from(_nodes);
    for (var i = 0; i < nodes.length; i++) {
      final x = 40.0 + (i % 4) * 237.0;
      final y = 40.0 + (i ~/ 4) * 180.0;
      nodes[i]['x'] = x;
      nodes[i]['y'] = y;
      CanvasService.updateNode('${nodes[i]['id']}', x: x, y: y);
    }
    _load();
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('布局已整理')));
  }

  Future<void> _exportOutline() async {
    final byType = <String, List<Map<String, Object?>>>{};
    for (final n in _nodes) {
      final t = '${n['type']}';
      byType.putIfAbsent(t, () => []).add(n);
    }
    final titles = {for (final n in _nodes) '${n['id']}': '${n['title']}'};
    final b = StringBuffer('# 画布：${widget.boardName}\n\n');
    for (final t in const ['主题', '观点', '素材', '结论']) {
      final l = byType[t];
      if (l == null || l.isEmpty) continue;
      b.writeln('## $t');
      for (final n in l) {
        b.writeln('- **${n['title']}**：${n['body'] ?? ''}');
      }
      b.writeln();
    }
    if (_edges.isNotEmpty) {
      b.writeln('## 关系');
      for (final e in _edges) {
        b.writeln(
            '- ${titles['${e['from_id']}'] ?? e['from_id']} —[${e['rel'] ?? '相关'}]→ ${titles['${e['to_id']}'] ?? e['to_id']}');
      }
    }
    await Clipboard.setData(ClipboardData(text: b.toString()));
    String? saved;
    try {
      final base = await getExternalStorageDirectory() ??
          await getApplicationDocumentsDirectory();
      final dir = Directory(p.join(base.path, 'zhiyi_canvas'));
      await dir.create(recursive: true);
      final f = File(p.join(dir.path,
          'canvas_${DateTime.now().millisecondsSinceEpoch}.md'));
      await f.writeAsString(b.toString());
      saved = f.path;
    } catch (_) {}
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(saved == null ? '大纲已复制' : '大纲已复制并保存'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (saved != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text('文件：$saved',
                    style: const TextStyle(fontSize: 11, color: Zc.text3)),
              ),
            SizedBox(
              height: 300,
              child: SingleChildScrollView(
                child: SelectableText(b.toString(),
                    style: const TextStyle(fontSize: 12, height: 1.6)),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('关闭')),
        ],
      ),
    );
  }

  void _manageEdges(Map n) {
    final id = '${n['id']}';
    final edges = CanvasService.edgesForNode(widget.boardId, id);
    final titles = {for (final x in _nodes) '${x['id']}': '${x['title']}'};
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Zc.bg1,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => ZySheetClose(child: StatefulBuilder(
        builder: (ctx, setSheet) {
          final list = CanvasService.edgesForNode(widget.boardId, id);
          return ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.all(16),
            children: [
              const Padding(
                padding: EdgeInsets.only(bottom: 8),
                child: Text('关联管理', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
              ),
              if (list.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 20),
                  child: Text('还没有关联',
                      style: TextStyle(fontSize: 12, color: Zc.text3)),
                ),
              for (final e in list)
                ListTile(
                  dense: true,
                  title: Text(
                      '${titles['${e['from_id']}'] ?? '?'} —[${e['rel'] ?? '相关'}]→ ${titles['${e['to_id']}'] ?? '?'}',
                      style: const TextStyle(fontSize: 12.5)),
                  trailing: IconButton(
                    tooltip: '删除关联',
                    icon: const Icon(Icons.link_off, size: 18, color: Zc.danger),
                    onPressed: () {
                      _snapshot();
                      CanvasService.deleteEdge('${e['id']}');
                      setSheet(() {});
                      _load();
                    },
                  ),
                ),
            ],
          );
        },
      )),
    );
  }

  Future<void> _expand(Map n) async {
    final pid = ProviderService.firstId();
    if (pid == null) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('还没有配置模型：我的 → 模型配置（BYOK）')));
      return;
    }
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('正在扩写…')));
    try {
      final out = await ProviderService.chat(
        providerId: pid,
        prompt: '请把这个画布节点的内容扩写成更完整、清晰的版本，保持原意，中文 3-6 句：'
            '\n标题：${n['title']}\n内容：${n['body'] ?? ''}',
        system: '你是${AppSettings.instance.homeName}的画布助手，负责把简短想法展开成具体内容。',
      );
      CanvasService.updateNode('${n['id']}', body: out);
      _load();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('AI 扩写没成功，稍后再试')));
    }
  }

  Future<void> _import() async {
    _snapshot();
    final n = CanvasService.importFromMemories(widget.boardId);
    _load();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(n == 0
            ? '没有新的记忆可导入'
            : '已导入 $n 张素材卡，并生成主题卡（本地关键词）')));
  }

  Future<void> _aiNextStep() async {
    if (_nodes.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('画布为空：先放入观点或让对话同步节点')));
      return;
    }
    final selected = <String>{};
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => AlertDialog(
          title: const Text('AI 下一步（生成提示词）'),
          content: SizedBox(
            width: double.maxFinite,
            height: 380,
            child: ListView(
              children: _nodes
                  .map((n) => CheckboxListTile(
                        dense: true,
                        value: selected.contains('${n['id']}'),
                        title: Text('${n['title']}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 13)),
                        subtitle: Text('${n['type']}',
                            style: const TextStyle(
                                fontSize: 11, color: Zc.text3)),
                        onChanged: (v) {
                          setSheet(() {
                            if (v == true) {
                              selected.add('${n['id']}');
                            } else {
                              selected.remove('${n['id']}');
                            }
                          });
                        },
                      ))
                  .toList(),
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('取消')),
            FilledButton(
                onPressed: selected.isEmpty
                    ? null
                    : () => Navigator.pop(ctx, true),
                child: const Text('生成提示词')),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    final chosen =
        _nodes.where((n) => selected.contains('${n['id']}')).toList();
    final material = chosen
        .map((n) => '【${n['type']}】${n['title']}：${n['body'] ?? ''}')
        .join('\n');
    final localPrompt = chosen.length >= 2
        ? '请融合以下 ${chosen.length} 个观点，找出共同点与分歧，保留关键差异，并给出下一步最重要的 3 个可执行行动：\n$material'
        : '请继续深化以下观点，找出可以马上推进的下一步行动：\n$material';
    var prompt = localPrompt;
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('正在生成提示词…')));
    try {
      var pid = ProviderService.firstId();
      try {
        final sp = await SharedPreferences.getInstance();
        final saved = sp.getString('zy_ai_workbench_provider');
        if (saved != null &&
            ProviderService.list().any((p) => p.id == saved)) {
          pid = saved;
        }
      } catch (_) {}
      if (pid != null) {
        final out = await ProviderService.chat(
          providerId: pid,
          prompt: '请基于以下画布内容，生成一段用户可以直接粘贴发送给 AI 的中文提示词。'
              '如果内容里有多个观点，要明确要求 AI 融合它们并给出下一步行动；'
              '只输出提示词本身，不要解释，不要 markdown 代码块。\n$material',
          system: '你是${AppSettings.instance.homeName}的画布协作助手，擅长把零散观点整理成下一步可执行的 AI 提示词。',
        );
        if (out.trim().isNotEmpty) prompt = out.trim();
      }
    } catch (_) {}
    AiDraft.set(prompt, boardId: widget.boardId);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('提示词已填入 AI 工作台输入框；确认后由你发送')));
    await Navigator.of(context, rootNavigator: true).push(
        MaterialPageRoute(builder: (_) => const AiWorkspacePage()));
  }

  Future<void> _merge() async {
    if (_nodes.length < 2) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('至少需要两个节点才能融合')));
      return;
    }
    final selected = <String>{};
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => AlertDialog(
          title: const Text('融合节点'),
          content: SizedBox(
            width: double.maxFinite,
            height: 360,
            child: ListView(
              children: _nodes
                  .map((n) => CheckboxListTile(
                        dense: true,
                        value: selected.contains('${n['id']}'),
                        title: Text('${n['title']}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 13)),
                        subtitle: Text('${n['type']}',
                            style: const TextStyle(fontSize: 11, color: Zc.text3)),
                        onChanged: (v) {
                          setSheet(() {
                            if (v == true) {
                              selected.add('${n['id']}');
                            } else {
                              selected.remove('${n['id']}');
                            }
                          });
                        },
                      ))
                  .toList(),
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('取消')),
            FilledButton(
                onPressed: selected.length < 2
                    ? null
                    : () => Navigator.pop(ctx, true),
                child: const Text('融合选中')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('正在融合…')));
    _snapshot();
    await CanvasService.mergeNodes(widget.boardId, selected.toList());
    _load();
  }

  Widget _nodeCard(Map n) {
    final color = _typeColor('${n['type']}');
    return Container(
      width: 190,
      padding: const EdgeInsets.fromLTRB(12, 9, 10, 9),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [color.withOpacity(0.18), Zc.surfHi.withOpacity(0.96)],
          stops: const [0.0, 0.55],
        ),
        border: Border.all(color: color.withOpacity(0.55)),
        boxShadow: [
          BoxShadow(
              color: color.withOpacity(0.18),
              blurRadius: 18,
              spreadRadius: -4,
              offset: const Offset(0, 4)),
          BoxShadow(
              color: const Color(0xFF37525A).withOpacity(0.18),
              blurRadius: 16,
              offset: const Offset(0, 8)),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            ZcPill('${n['type']}', color: color),
            const Spacer(),
            if (_refsCount(n) > 0)
              Text('来源 ${_refsCount(n)}',
                  style: const TextStyle(fontSize: 9.5, color: Zc.text3)),
          ]),
          const SizedBox(height: 6),
          Text('${n['title']}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                  fontSize: 13, fontWeight: FontWeight.w600, height: 1.3)),
          const SizedBox(height: 4),
          Text('${n['body'] ?? ''}',
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                  fontSize: 10.5, height: 1.45, color: Zc.text2)),
        ],
      ),
    );
  }

  bool _hitNode(Offset pos) {
    for (final n in _nodes) {
      final x = (n['x'] as num?)?.toDouble() ?? 0;
      final y = (n['y'] as num?)?.toDouble() ?? 0;
      if (pos.dx >= x && pos.dx <= x + 190 && pos.dy >= y && pos.dy <= y + 134) {
        return true;
      }
    }
    return false;
  }

  String? _hitNodeId(Offset pos) {
    for (final n in _nodes) {
      final x = (n['x'] as num?)?.toDouble() ?? 0;
      final y = (n['y'] as num?)?.toDouble() ?? 0;
      if (pos.dx >= x && pos.dx <= x + 190 && pos.dy >= y && pos.dy <= y + 110) {
        return '${n['id']}';
      }
    }
    return null;
  }

  Offset _toCanvas(Offset global) {
    final box = _canvasKey.currentContext?.findRenderObject();
    if (box is RenderBox) return box.globalToLocal(global);
    return global;
  }

  void _finishLink() {
    final from = _linkFrom;
    final end = _linkEnd;
    final target = end == null ? null : _hitNodeId(end);
    setState(() {
      _linkFrom = null;
      _linkEnd = null;
    });
    if (from != null && target != null && target != from) {
      CanvasService.addEdge(widget.boardId, from, target, rel: '相关');
      _load();
    }
  }

    Map<String, Object?>? _nodeById(String id) {
    for (final n in _nodes) {
      if ('${n['id']}' == id) return n;
    }
    return null;
  }

  void _zoomBy(double factor) {
    final center = Offset(_viewSize.width / 2, _viewSize.height / 2);
    final contentPoint = (center - _offset) / _scale;
    final ns = (_scale * factor).clamp(0.35, 2.5).toDouble();
    setState(() {
      _scale = ns;
      _offset = center - contentPoint * ns;
    });
  }

  void _fitAll() {
    if (_nodes.isEmpty || _viewSize.isEmpty) return;
    var minX = double.infinity, minY = double.infinity;
    var maxX = -double.infinity, maxY = -double.infinity;
    for (final n in _nodes) {
      final x = (n['x'] as num?)?.toDouble() ?? 0;
      final y = (n['y'] as num?)?.toDouble() ?? 0;
      minX = math.min(minX, x);
      minY = math.min(minY, y);
      maxX = math.max(maxX, x + 190);
      maxY = math.max(maxY, y + 134);
    }
    const pad = 48.0;
    final sx = (_viewSize.width - pad * 2) / math.max(1, maxX - minX);
    final sy = (_viewSize.height - pad * 2) / math.max(1, maxY - minY);
    final ns = math.min(sx, sy).clamp(0.35, 2.0).toDouble();
    final contentCenter = Offset((minX + maxX) / 2, (minY + maxY) / 2);
    setState(() {
      _scale = ns;
      _offset = Offset(_viewSize.width / 2, _viewSize.height / 2) -
          contentCenter * ns;
    });
  }

  void _resetView() {
    setState(() {
      _scale = 1.0;
      _offset = Offset.zero;
    });
  }

  Future<void> _quickAddNode() async {
    final center = _viewSize.isEmpty
        ? const Offset(120, 120)
        : (_viewSize.center(Offset.zero) - _offset) / _scale;
    _snapshot();
    try {
      final id = CanvasService.addNode(
        boardId: widget.boardId,
        type: '主题',
        title: '新节点',
        body: '',
        x: center.dx - 95,
        y: center.dy - 55,
      );
      _load();
      final added = _nodeById(id);
      if (added != null) _nodeSheet(added);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('新建节点失败，请稍后再试')));
      }
    }
  }

  Widget _zoomBar() {
    Widget btn(IconData icon, String tip, VoidCallback onTap) => IconButton(
          tooltip: tip,
          onPressed: onTap,
          icon: Icon(icon, size: 18, color: Zc.text2),
          visualDensity: VisualDensity.compact,
          constraints: const BoxConstraints.tightFor(width: 38, height: 36),
          padding: EdgeInsets.zero,
        );
    return Container(
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.68),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withOpacity(0.9)),
        boxShadow: [
          BoxShadow(
              color: const Color(0xFF37525A).withOpacity(0.14),
              blurRadius: 16,
              offset: const Offset(0, 6)),
        ],
      ),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        btn(Icons.add, '放大', () => _zoomBy(1.18)),
        btn(Icons.remove, '缩小', () => _zoomBy(0.85)),
        btn(Icons.fit_screen, '适应画布', _fitAll),
        btn(Icons.center_focus_strong, '复位', _resetView),
      ]),
    );
  }

Widget _nodeWithHandle(Map n) => Positioned(
        left: (n['x'] as num?)?.toDouble() ?? 0,
        top: (n['y'] as num?)?.toDouble() ?? 0,
        child: _nodeCard(n),
      );

  List<Widget> _groupBoxes() {
    final out = <Widget>[];
    for (final g in _groups) {
      final gid = '${g['id']}';
      final members = _nodes.where((n) => '${n['group_id']}' == gid).toList();
      if (members.isEmpty) continue;
      var minX = 1e9, minY = 1e9, maxX = -1e9, maxY = -1e9;
      for (final n in members) {
        final x = (n['x'] as num?)?.toDouble() ?? 0;
        final y = (n['y'] as num?)?.toDouble() ?? 0;
        if (x < minX) minX = x;
        if (y < minY) minY = y;
        if (x > maxX) maxX = x;
        if (y > maxY) maxY = y;
      }
      out.add(Positioned(
        left: minX - 12,
        top: minY - 30,
        width: (maxX - minX) + 214,
        height: (maxY - minY) + 150,
        child: IgnorePointer(
          child: Container(
            decoration: BoxDecoration(
              color: Zc.accent2.withOpacity(0.05),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: Zc.accent2.withOpacity(0.35)),
            ),
            padding: const EdgeInsets.all(6),
            child: Align(
              alignment: Alignment.topLeft,
              child: Text('${g['name']}',
                  style: const TextStyle(fontSize: 10.5, color: Zc.accent2)),
            ),
          ),
        ),
      ));
    }
    return out;
  }

  Widget _minimap(Map<String, Map<String, Object?>> map) {
    if (_nodes.isEmpty) return const SizedBox.shrink();
    return Positioned(
      right: 10,
      bottom: 10,
      child: IgnorePointer(
        child: Container(
          width: 150,
          height: 96,
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.62),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: Colors.white.withOpacity(0.86)),
          ),
          child: CustomPaint(painter: _MiniPainter(map, _w, _h)),
        ),
      ),
    );
  }

  Widget _canvasView(Map<String, Map<String, Object?>> map) {
    return LayoutBuilder(builder: (context, c) {
      _viewSize = Size(c.maxWidth, c.maxHeight);
      return Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapUp: (d) {
                final id = _hitNodeId(
                    (d.localPosition - _offset) / _scale);
                if (id != null) {
                  final n = _nodeById(id);
                  if (n != null) _nodeSheet(n);
                }
              },
              onScaleStart: (d) {
                _scaleStartFocal = d.localFocalPoint;
                _scaleStartOffset = _offset;
                _scaleStartScale = _scale;
                if (d.pointerCount == 1) {
                  final id = _hitNodeId(
                      (d.localFocalPoint - _offset) / _scale);
                  if (id != null) {
                    _dragNode = id;
                    _snapshot();
                  }
                }
              },
              onScaleUpdate: (d) {
                if (_dragNode != null && d.pointerCount <= 1) {
                  final n = _nodeById(_dragNode!);
                  if (n != null) {
                    setState(() {
                      n['x'] = ((n['x'] as num?)?.toDouble() ?? 0) +
                          d.focalPointDelta.dx / _scale;
                      n['y'] = ((n['y'] as num?)?.toDouble() ?? 0) +
                          d.focalPointDelta.dy / _scale;
                    });
                  }
                  return;
                }
                final startFocal = _scaleStartFocal ?? d.localFocalPoint;
                final startOffset = _scaleStartOffset ?? _offset;
                final startScale = _scaleStartScale;
                final newScale =
                    (startScale * d.scale).clamp(0.35, 2.5).toDouble();
                final contentPoint =
                    (startFocal - startOffset) / startScale;
                final newOffset =
                    d.localFocalPoint - contentPoint * newScale;
                setState(() {
                  _scale = newScale;
                  _offset = newOffset;
                });
              },
              onScaleEnd: (d) {
                if (_dragNode != null) {
                  final n = _nodeById(_dragNode!);
                  if (n != null) {
                    CanvasService.updateNode(
                      '${n['id']}',
                      x: (n['x'] as num?)?.toDouble(),
                      y: (n['y'] as num?)?.toDouble(),
                    );
                  }
                  _dragNode = null;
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
                            clipBehavior: Clip.none,
                            children: [
                              Positioned.fill(
                                child: IgnorePointer(
                                  child: CustomPaint(
                                      painter: _CanvasGridPainter()),
                                ),
                              ),
                              ..._groupBoxes(),
                              Positioned.fill(
                                child: IgnorePointer(
                                  child: CustomPaint(
                                    painter:
                                        _CanvasEdgePainter(map, _edges),
                                  ),
                                ),
                              ),
                              for (final n in _nodes) _nodeWithHandle(n),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Positioned(right: 10, top: 10, child: _zoomBar()),
          _minimap(map),
        ],
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final map = {for (final n in _nodes) '${n['id']}': n};
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: Text(widget.boardName, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            tooltip: '撤销',
            onPressed: _undoStack.isEmpty ? null : _undo,
            icon: const Icon(Icons.undo, size: 20, color: Zc.text2),
          ),
          IconButton(
            tooltip: '重做',
            onPressed: _redoStack.isEmpty ? null : _redo,
            icon: const Icon(Icons.redo, size: 20, color: Zc.text2),
          ),
          IconButton(
            tooltip: 'AI 下一步（生成提示词）',
            onPressed: _aiNextStep,
            icon: const Icon(Icons.auto_awesome, size: 20, color: Zc.accent),
          ),
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_horiz, color: Zc.text2),
            onSelected: (v) {
              if (v == 'import') _import();
              if (v == 'merge') _merge();
              if (v == 'ai_next') _aiNextStep();
              if (v == 'layout') _autoLayout();
              if (v == 'group') _createGroup();
              if (v == 'groups') _manageGroups();
              if (v == 'export') _exportOutline();
              if (v == 'refresh') _load();
            },
            itemBuilder: (ctx) => const [
              PopupMenuItem(value: 'import', child: Text('从记忆导入（素材 + 主题）')),
              PopupMenuItem(value: 'merge', child: Text('融合选中节点')),
              PopupMenuItem(value: 'ai_next', child: Text('AI 下一步（生成提示词）')),
              PopupMenuItem(value: 'layout', child: Text('整理布局')),
              PopupMenuItem(value: 'group', child: Text('新建分组')),
              PopupMenuItem(value: 'groups', child: Text('管理分组')),
              PopupMenuItem(value: 'export', child: Text('导出大纲（Markdown 文件）')),
              PopupMenuItem(value: 'refresh', child: Text('刷新')),
            ],
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _quickAddNode,
        icon: const Icon(Icons.add, size: 18),
        label: const Text('新节点'),
      ),
      body: Column(
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 4, 20, 6),
            child: Text('双指缩放 · 单指拖动节点 · 点节点可编辑/关联/看来源 · 右上角可融合',
                style: TextStyle(fontSize: 11, color: Zc.text3)),
          ),
          Expanded(
            child: _nodes.isEmpty
                ? const ZcEmptyState(
                    icon: Icons.dashboard_customize_outlined,
                    title: '画布还是空的',
                    hint: '点「新节点」或右上角「从记忆导入」\n把主题、观点、素材放到画布上',
                  )
                : _canvasView(map),
          ),
        ],
      ),
    );
  }
}

class _CanvasEdgePainter extends CustomPainter {
  final Map<String, Map<String, Object?>> nodes;
  final List<Map<String, Object?>> edges;

  _CanvasEdgePainter(this.nodes, this.edges);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Zc.accent2.withOpacity(0.5)
      ..strokeWidth = 1.4
      ..style = PaintingStyle.stroke;
    for (final e in edges) {
      final from = nodes['${e['from_id']}'];
      final to = nodes['${e['to_id']}'];
      if (from == null || to == null) continue;
      final a = Offset(
          ((from['x'] as num?)?.toDouble() ?? 0) + 190,
          ((from['y'] as num?)?.toDouble() ?? 0) + 40);
      final b = Offset(
          (to['x'] as num?)?.toDouble() ?? 0,
          ((to['y'] as num?)?.toDouble() ?? 0) + 40);
      final midX = (a.dx + b.dx) / 2;
      final path = Path()
        ..moveTo(a.dx, a.dy)
        ..cubicTo(midX, a.dy, midX, b.dy, b.dx, b.dy);
      canvas.drawPath(path, paint);
      canvas.drawCircle(b, 2.4, Paint()..color = Zc.accent2);
      final rel = '${e['rel'] ?? ''}';
      if (rel.isNotEmpty) {
        final tp = TextPainter(
          text: TextSpan(
              text: rel,
              style: const TextStyle(fontSize: 9, color: Zc.text3)),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, Offset(midX - tp.width / 2, (a.dy + b.dy) / 2 - 12));
      }
    }
  }

  @override
  bool shouldRepaint(_CanvasEdgePainter old) => true;
}


class _LinkPainter extends CustomPainter {
  final String from;
  final Map<String, Map<String, Object?>> nodes;
  final Offset end;

  _LinkPainter(this.from, this.nodes, this.end);

  @override
  void paint(Canvas canvas, Size size) {
    final n = nodes[from];
    if (n == null) return;
    final a = Offset(
        ((n['x'] as num?)?.toDouble() ?? 0) + 190,
        ((n['y'] as num?)?.toDouble() ?? 0) + 40);
    final paint = Paint()
      ..color = Zc.cyan.withOpacity(0.8)
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    canvas.drawLine(a, end, paint);
    canvas.drawCircle(end, 4, Paint()..color = Zc.cyan);
  }

  @override
  bool shouldRepaint(_LinkPainter old) =>
      old.end != end || old.from != from;
}

class _MiniPainter extends CustomPainter {
  final Map<String, Map<String, Object?>> nodes;
  final double w;
  final double h;

  _MiniPainter(this.nodes, this.w, this.h);

  @override
  void paint(Canvas canvas, Size size) {
    final scale = math.min(size.width / w, size.height / h);
    final ox = (size.width - w * scale) / 2;
    final oy = (size.height - h * scale) / 2;
    final p = Paint()..color = Zc.accent.withOpacity(0.55);
    for (final n in nodes.values) {
      final x = ((n['x'] as num?)?.toDouble() ?? 0) * scale + ox;
      final y = ((n['y'] as num?)?.toDouble() ?? 0) * scale + oy;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromLTWH(x, y, 190 * scale, 70 * scale),
            const Radius.circular(2)),
        p,
      );
    }
  }

  @override
  bool shouldRepaint(_MiniPainter old) => true;
}


/// 主题画布的点阵底纹（电影级构图）
class _CanvasGridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = Zc.text3.withOpacity(0.18);
    const step = 38.0;
    for (double y = 0; y < size.height; y += step) {
      for (double x = 0; x < size.width; x += step) {
        canvas.drawCircle(Offset(x, y), 0.7, p);
      }
    }
  }

  @override
  bool shouldRepaint(_CanvasGridPainter old) => false;
}
