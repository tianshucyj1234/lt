import 'package:flutter/material.dart';

import '../../core/memory/memory_service.dart';
import '../../core/undo/undo_service.dart';
import '../../core/theme/zc.dart';
import '../../widgets/zc_widgets.dart';

class OrganizePage extends StatefulWidget {
  const OrganizePage({super.key});
  @override
  State<OrganizePage> createState() => _OrganizePageState();
}

class _OrganizePageState extends State<OrganizePage> {
  List<Map<String, Object?>> _tags = const [];
  List<Map<String, Object?>> _projects = const [];

  @override
  void initState() {
    super.initState();
    _load();
    UndoService.instance.addListener(_load);
  }

  @override
  void dispose() {
    UndoService.instance.removeListener(_load);
    super.dispose();
  }

  void _load() {
    final t = MemoryOrganizeService.tags();
    final p = MemoryOrganizeService.projects();
    if (!mounted) return;
    setState(() {
      _tags = t;
      _projects = p;
    });
  }

  Future<String?> _name(String title, String hint) async {
    final c = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title, style: const TextStyle(fontSize: 15)),
        content: TextField(
          controller: c,
          autofocus: true,
          decoration: InputDecoration(hintText: hint),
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
    if (ok != true) return null;
    final t = c.text.trim();
    return t.isEmpty ? null : t;
  }

  Widget _section(String title, List<Map<String, Object?>> items, bool isTag) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          Expanded(
              child: Text(title,
                  style: const TextStyle(
                      fontSize: 14, fontWeight: FontWeight.w600))),
          OutlinedButton(
            onPressed: () async {
              final n = await _name(isTag ? '新建标签' : '新建项目',
                  isTag ? '标签名' : '项目名');
              if (n == null) return;
              if (isTag) {
                await MemoryOrganizeService.addTag(n);
              } else {
                await MemoryOrganizeService.addProject(n);
              }
              _load();
            },
            child: const Text('新建', style: TextStyle(fontSize: 12)),
          ),
        ]),
        const SizedBox(height: 6),
        if (items.isEmpty)
          const Text('还没有。新建后，可在记忆的「编辑」里勾选。',
              style: TextStyle(fontSize: 11.5, color: Zc.text3))
        else
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: items
                .map((x) => Chip(
                      label: Text('${x['name']}',
                          style: const TextStyle(fontSize: 12)),
                      deleteIcon: const Icon(Icons.close, size: 14),
                      onDeleted: () async {
                        if (isTag) {
                          await MemoryOrganizeService.deleteTag('${x['id']}');
                        } else {
                          await MemoryOrganizeService.deleteProject(
                              '${x['id']}');
                        }
                        _load();
                      },
                    ))
                .toList(),
          ),
        const SizedBox(height: 18),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(title: const Text('标签与项目')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
        children: [
          const Text('标签与项目用于整理记忆；在记忆卡片点「编辑」可勾选归属。',
              style: TextStyle(fontSize: 12, color: Zc.text2)),
          const SizedBox(height: 16),
          _section('标签', _tags, true),
          _section('项目', _projects, false),
        ],
      ),
    );
  }
}
