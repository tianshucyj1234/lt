import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/canvas/canvas_service.dart';
import '../../core/provider/provider_service.dart';
import '../../core/theme/zc.dart';
import '../../widgets/zc_widgets.dart';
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
  double _w = 1200;
  double _h = 900;

  static const _types = ['主题', '观点', '素材', '结论'];

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    final n = CanvasService.nodes(widget.boardId);
    final e = CanvasService.edges(widget.boardId);
    var w = 1200.0, h = 900.0;
    for (final x in n) {
      w = math.max(w, ((x['x'] as num?)?.toDouble() ?? 0) + 260);
      h = math.max(h, ((x['y'] as num?)?.toDouble() ?? 0) + 200);
    }
    if (!mounted) return;
    setState(() {
      _nodes = n.map((e) => Map<String, Object?>.from(e)).toList();
      _edges = e.map((e) => Map<String, Object?>.from(e)).toList();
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

  Future<void> _newNode() async {
    final title = TextEditingController();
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
    if (ok != true || title.text.trim().isEmpty) return;
    CanvasService.addNode(
      boardId: widget.boardId,
      type: type,
      title: title.text.trim(),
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
      builder: (ctx) => ListView(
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
      ),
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
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              ZcPill('${n['type']}', color: _typeColor('${n['type']}')),
              const Spacer(),
              Text('${n['id']}',
                  style: const TextStyle(fontSize: 10, color: Zc.text3)),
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
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('大纲已复制'),
        content: SizedBox(
          height: 320,
          child: SingleChildScrollView(
            child: SelectableText(b.toString(),
                style: const TextStyle(fontSize: 12, height: 1.6)),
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

  void _manageEdges(Map n) {
    final id = '${n['id']}';
    final edges = CanvasService.edgesForNode(widget.boardId, id);
    final titles = {for (final x in _nodes) '${x['id']}': '${x['title']}'};
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Zc.bg1,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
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
                      CanvasService.deleteEdge('${e['id']}');
                      setSheet(() {});
                      _load();
                    },
                  ),
                ),
            ],
          );
        },
      ),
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
        system: '你是知忆的画布助手，负责把简短想法展开成具体内容。',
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
    final n = CanvasService.importFromMemories(widget.boardId);
    _load();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(n == 0
            ? '没有新的记忆可导入'
            : '已导入 $n 张素材卡，并生成主题卡（本地关键词）')));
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
    await CanvasService.mergeNodes(widget.boardId, selected.toList());
    _load();
  }

  Widget _nodeCard(Map n) {
    final color = _typeColor('${n['type']}');
    return Container(
      width: 190,
      padding: const EdgeInsets.fromLTRB(12, 9, 10, 9),
      decoration: BoxDecoration(
        color: Zc.surfHi.withOpacity(0.97),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withOpacity(0.45)),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withOpacity(0.3),
              blurRadius: 14,
              offset: const Offset(0, 6)),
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

  @override
  Widget build(BuildContext context) {
    final map = {for (final n in _nodes) '${n['id']}': n};
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: Text(widget.boardName),
        actions: [
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_horiz, color: Zc.text2),
            onSelected: (v) {
              if (v == 'import') _import();
              if (v == 'merge') _merge();
              if (v == 'layout') _autoLayout();
              if (v == 'export') _exportOutline();
              if (v == 'refresh') _load();
            },
            itemBuilder: (ctx) => const [
              PopupMenuItem(value: 'import', child: Text('从记忆导入（素材 + 主题）')),
              PopupMenuItem(value: 'merge', child: Text('融合选中节点')),
              PopupMenuItem(value: 'layout', child: Text('整理布局')),
              PopupMenuItem(value: 'export', child: Text('导出大纲（Markdown）')),
              PopupMenuItem(value: 'refresh', child: Text('刷新')),
            ],
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _newNode,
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
                : InteractiveViewer(
                    constrained: false,
                    minScale: 0.4,
                    maxScale: 2.0,
                    boundaryMargin: const EdgeInsets.all(240),
                    child: SizedBox(
                      width: _w,
                      height: _h,
                      child: Stack(
                        children: [
                          Positioned.fill(
                            child: CustomPaint(
                              painter: _CanvasEdgePainter(map, _edges),
                            ),
                          ),
                          for (final n in _nodes)
                            Positioned(
                              left: (n['x'] as num?)?.toDouble() ?? 0,
                              top: (n['y'] as num?)?.toDouble() ?? 0,
                              child: GestureDetector(
                                onTap: () => _nodeSheet(n),
                                onPanUpdate: (d) {
                                  setState(() {
                                    n['x'] = ((n['x'] as num?)?.toDouble() ?? 0) +
                                        d.delta.dx;
                                    n['y'] = ((n['y'] as num?)?.toDouble() ?? 0) +
                                        d.delta.dy;
                                  });
                                },
                                onPanEnd: (_) {
                                  CanvasService.updateNode(
                                    '${n['id']}',
                                    x: (n['x'] as num?)?.toDouble(),
                                    y: (n['y'] as num?)?.toDouble(),
                                  );
                                },
                                child: _nodeCard(n),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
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
