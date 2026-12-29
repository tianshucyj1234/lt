import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/db/zy_db.dart';
import '../../core/memory/memory_service.dart';
import '../../core/undo/undo_service.dart';
import '../../core/theme/zc.dart';
import '../../widgets/zc_widgets.dart';
import 'organize_page.dart';
import 'retrieval_debug_page.dart';
import 'trash_page.dart';

class MemoryPage extends StatefulWidget {
  const MemoryPage({super.key});

  @override
  State<MemoryPage> createState() => _MemoryPageState();
}

class _MemoryPageState extends State<MemoryPage> {
  List<Map<String, Object?>> _items = const [];
  bool _loading = true;
  final _q = TextEditingController();
  String _query = '';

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
    final list = _query.isEmpty
        ? ZyDb.instance.memoryItems()
        : ZyDb.instance.searchMemories(_query);
    if (!mounted) return;
    setState(() {
      _items = list;
      _loading = false;
    });
  }

  void _search(String q) {
    _query = q.trim();
    _load();
  }

  Future<void> _editMemory(Map m) async {
    final id = '${m['id']}';
    final oldTitle = '${m['title'] ?? ''}';
    final oldBody = '${m['body'] ?? ''}';
    var oldRels = <Map<String, Object?>>[];
    try {
      final raw = ZyDb.instance.raw;
      if (raw != null) {
        oldRels = raw
            .select(
                "SELECT id, from_type, from_id, to_type, to_id, rel, weight, ts FROM relations WHERE repo_id=? AND from_type='memory' AND from_id=? AND to_type IN ('tag','project')",
                [ZyDb.instance.repoId, id])
            .map((r) => Map<String, Object?>.from(r))
            .toList();
      }
    } catch (_) {}
    final title = TextEditingController(text: '${m['title'] ?? ''}');
    final body = TextEditingController(text: '${m['body'] ?? ''}');
    final tags = MemoryOrganizeService.tags();
    final projects = MemoryOrganizeService.projects();
    final selTags = MemoryOrganizeService.memoryOrgIds(id, 'tag').toSet();
    final selProjects = MemoryOrganizeService.memoryOrgIds(id, 'project').toSet();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => AlertDialog(
          title: const Text('编辑记忆', style: TextStyle(fontSize: 15)),
          content: SizedBox(
            width: double.maxFinite,
            height: 420,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                      controller: title,
                      decoration: const InputDecoration(hintText: '标题')),
                  const SizedBox(height: 8),
                  TextField(
                      controller: body,
                      maxLines: 4,
                      decoration: const InputDecoration(hintText: '内容')),
                  if (tags.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    const Text('标签',
                        style: TextStyle(fontSize: 12, color: Zc.text2)),
                    const SizedBox(height: 4),
                    Wrap(spacing: 6, runSpacing: 6, children: [
                      for (final t in tags)
                        FilterChip(
                          label: Text('${t['name']}',
                              style: const TextStyle(fontSize: 11.5)),
                          selected: selTags.contains('${t['id']}'),
                          onSelected: (v) {
                            setSheet(() {
                              if (v) {
                                selTags.add('${t['id']}');
                              } else {
                                selTags.remove('${t['id']}');
                              }
                            });
                          },
                        ),
                    ]),
                  ],
                  if (projects.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    const Text('项目',
                        style: TextStyle(fontSize: 12, color: Zc.text2)),
                    const SizedBox(height: 4),
                    Wrap(spacing: 6, runSpacing: 6, children: [
                      for (final t in projects)
                        FilterChip(
                          label: Text('${t['name']}',
                              style: const TextStyle(fontSize: 11.5)),
                          selected: selProjects.contains('${t['id']}'),
                          onSelected: (v) {
                            setSheet(() {
                              if (v) {
                                selProjects.add('${t['id']}');
                              } else {
                                selProjects.remove('${t['id']}');
                              }
                            });
                          },
                        ),
                    ]),
                  ],
                ],
              ),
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
      ),
    );
    if (ok != true) return;
    await MemoryOrganizeService.updateMemory(id,
        title: title.text.trim(), body: body.text.trim());
    await MemoryOrganizeService.setMemoryOrgs(id,
        tagIds: selTags.toList(), projectIds: selProjects.toList());
    final ops = <Map<String, dynamic>>[
      {
        'sql':
            'UPDATE memory_items SET title=?, body=? WHERE id=? AND repo_id=?',
        'args': [oldTitle, oldBody, id, ZyDb.instance.repoId]
      },
      {
        'sql':
            "DELETE FROM relations WHERE repo_id=? AND from_type='memory' AND from_id=? AND to_type IN ('tag','project')",
        'args': [ZyDb.instance.repoId, id]
      },
      for (final r in oldRels)
        {
          'sql':
              'INSERT OR REPLACE INTO relations(id, repo_id, from_type, from_id, to_type, to_id, rel, weight, ts) VALUES(?,?,?,?,?,?,?,?,?)',
          'args': [
            r['id'], ZyDb.instance.repoId, r['from_type'], r['from_id'],
            r['to_type'], r['to_id'], r['rel'], r['weight'], r['ts']
          ]
        }
    ];
    await UndoService.instance.push('编辑记忆：$oldTitle', ops);
    _load();
  }

  Future<void> _deleteMemory(Map m) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('移到回收站'),
        content: Text('把「${m['title'] ?? ''}」移到回收站？30 天内可恢复。'),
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
    await MemoryOrganizeService.trashMemory('${m['id']}');
    await UndoService.instance.push('移入回收站：${m['title'] ?? ''}', [
      {
        'sql':
            "UPDATE memory_items SET status='active' WHERE id=? AND repo_id=?",
        'args': [m['id'], ZyDb.instance.repoId]
      },
      {
        'sql':
            "DELETE FROM trash WHERE kind='memory' AND ref=? AND repo_id=?",
        'args': [m['id'], ZyDb.instance.repoId]
      }
    ]);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: const Text('记忆'),
        actions: [
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert, color: Zc.text2),
            onSelected: (v) {
              if (v == 'trash') {
                Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => const TrashPage()));
              }
              if (v == 'org') {
                Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => const OrganizePage()));
              }
              if (v == 'debug') {
                Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => const RetrievalDebugPage()));
              }
            },
            itemBuilder: (ctx) => const [
              PopupMenuItem(value: 'trash', child: Text('回收站')),
              PopupMenuItem(value: 'org', child: Text('标签与项目')),
              PopupMenuItem(value: 'debug', child: Text('检索调试')),
            ],
          ),
          IconButton(
            tooltip: '刷新',
            onPressed: _load,
            icon: const Icon(Icons.refresh, size: 20, color: Zc.text2),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
            child: TextField(
              controller: _q,
              onSubmitted: _search,
              onChanged: (_) {},
              style: const TextStyle(fontSize: 14, color: Zc.text),
              decoration: InputDecoration(
                hintText: '搜索记忆（支持任意子串）',
                hintStyle: const TextStyle(fontSize: 13, color: Zc.text3),
                prefixIcon: const Icon(Icons.search, size: 18, color: Zc.text3),
                suffixIcon: IconButton(
                  icon: const Icon(Icons.arrow_forward, size: 18, color: Zc.text3),
                  onPressed: () => _search(_q.text),
                ),
                filled: true,
                fillColor: Colors.white.withOpacity(0.04),
                contentPadding: const EdgeInsets.symmetric(vertical: 12),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(Zc.radiusBtn),
                  borderSide: const BorderSide(color: Zc.line),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(Zc.radiusBtn),
                  borderSide: const BorderSide(color: Zc.line),
                ),
              ),
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(
                    child: CircularProgressIndicator(strokeWidth: 2))
                : _items.isEmpty
                    ? ZcEmptyState(
                        icon: Icons.stacked_line_chart_outlined,
                        title: _query.isEmpty ? '还没有记忆' : '没有找到匹配的记忆',
                        hint: _query.isEmpty
                            ? '收件箱里的内容经过规则与 AI 处理后会沉淀到这里\n可按 情景 / 语义 / 程序 / 工作 四层查看'
                            : '换一个关键词试试',
                      )
                    : ListView(
                        padding: const EdgeInsets.fromLTRB(20, 4, 20, 100),
                        children: [
                          const Text('四层记忆 · 可溯源',
                              style: TextStyle(
                                  fontSize: 12, color: Zc.text2)),
                          const SizedBox(height: 16),
                    ..._items.map((m) => ZcCard(
                          margin: const EdgeInsets.only(bottom: 12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(children: [
                                ZcPill('${m['layer']}', color: Zc.accent2),
                                const Spacer(),
                                Text(
                                    DateFormat('MM-dd HH:mm').format(
                                        DateTime.fromMillisecondsSinceEpoch(
                                            (m['ts'] as int?) ?? 0)),
                                    style: const TextStyle(
                                        fontSize: 11, color: Zc.text3)),
                                PopupMenuButton<String>(
                                  padding: EdgeInsets.zero,
                                  icon: const Icon(Icons.more_horiz,
                                      size: 18, color: Zc.text3),
                                  onSelected: (v) {
                                    if (v == 'edit') _editMemory(m);
                                    if (v == 'delete') _deleteMemory(m);
                                  },
                                  itemBuilder: (ctx) => const [
                                    PopupMenuItem(
                                        value: 'edit', child: Text('编辑')),
                                    PopupMenuItem(
                                        value: 'delete', child: Text('删除')),
                                  ],
                                ),
                              ]),
                              const SizedBox(height: 10),
                              Text('${m['title'] ?? ''}',
                                  style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600)),
                              if ('${m['body'] ?? ''}'.isNotEmpty) ...[
                                const SizedBox(height: 6),
                                Text('${m['body']}',
                                    maxLines: 4,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        fontSize: 12, color: Zc.text2)),
                              ],
                            ],
                          ),
                        )),
                        ],
                      ),
          ),
        ],
      ),
    );
  }
}
