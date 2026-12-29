import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/db/zy_db.dart';
import '../../core/theme/zc.dart';
import '../../core/undo/undo_service.dart';
import '../../widgets/zc_widgets.dart';

class TodoPage extends StatefulWidget {
  const TodoPage({super.key});

  @override
  State<TodoPage> createState() => _TodoPageState();
}

class _TodoPageState extends State<TodoPage> {
  static const _categories = ['', '工作', '生活', '学习', '其他'];
  List<Map<String, Object?>> _items = const [];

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
    final l = ZyDb.instance.todos();
    if (!mounted) return;
    setState(() => _items = l);
  }

  Future<void> _edit([Map<String, Object?>? t]) async {
    final title = TextEditingController(text: '${t?['title'] ?? ''}');
    final note = TextEditingController(text: '${t?['note'] ?? ''}');
    String category = '${t?['category'] ?? ''}';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => AlertDialog(
          title: Text(t == null ? '新建待办' : '编辑待办',
              style: const TextStyle(fontSize: 15)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                    controller: title,
                    autofocus: true,
                    decoration: const InputDecoration(hintText: '要做什么')),
                const SizedBox(height: 8),
                TextField(
                    controller: note,
                    maxLines: 2,
                    decoration: const InputDecoration(hintText: '备注（可选）')),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  value: category,
                  items: _categories
                      .map((c) => DropdownMenuItem(
                          value: c,
                          child: Text(c.isEmpty ? '未分类' : c,
                              style: const TextStyle(fontSize: 13))))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setSheet(() => category = v);
                  },
                ),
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
      ),
    );
    if (ok != true || title.text.trim().isEmpty) return;
    if (t == null) {
      final id = ZyDb.instance.insertTodo(
        title: title.text.trim(),
        due: DateTime.now().add(const Duration(hours: 24)).millisecondsSinceEpoch,
        note: note.text.trim(),
        category: category.isEmpty ? null : category,
      );
      await UndoService.instance.push('新建待办：${title.text.trim()}', [
        {
          'sql': 'DELETE FROM todos WHERE id=? AND repo_id=?',
          'args': [id, ZyDb.instance.repoId]
        }
      ]);
    } else {
      ZyDb.instance.updateTodo('${t['id']}',
          title: title.text.trim(),
          note: note.text.trim(),
          category: category.isEmpty ? null : category);
      await UndoService.instance.push('编辑待办：${t['title'] ?? ''}', [
        {
          'sql':
              'UPDATE todos SET title=?, note=?, category=?, due=?, done=? WHERE id=? AND repo_id=?',
          'args': [
            t['title'], t['note'], t['category'], t['due'], t['done'],
            t['id'], ZyDb.instance.repoId
          ]
        }
      ]);
    }
    _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: const Text('待办'),
        actions: [
          IconButton(
            tooltip: '新建待办',
            onPressed: _edit,
            icon: const Icon(Icons.add, size: 22, color: Zc.text),
          ),
        ],
      ),
      body: _items.isEmpty
          ? const ZcEmptyState(
              icon: Icons.checklist_outlined,
              title: '还没有待办',
              hint: '点右上角 + 新建，或等规则命中后自动生成\n例如「跟进快递」',
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
              children: [
                const Text('点待办可编辑；勾选表示完成',
                    style: TextStyle(fontSize: 12, color: Zc.text2)),
                const SizedBox(height: 14),
                ..._items.map((t) {
                  final done = t['done'] == 1;
                  final due = t['due'] as int?;
                  final cat = '${t['category'] ?? ''}';
                  return ZcCard(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 8, vertical: 6),
                    child: Row(
                      children: [
                        Checkbox(
                          value: done,
                          onChanged: (v) async {
                            final old = done ? 1 : 0;
                            ZyDb.instance
                                .setTodoDone('${t['id']}', v ?? false);
                            await UndoService.instance.push(
                                '${v == true ? '完成' : '取消完成'}待办：${t['title'] ?? ''}',
                                [
                                  {
                                    'sql':
                                        'UPDATE todos SET done=? WHERE id=? AND repo_id=?',
                                    'args': [old, t['id'], ZyDb.instance.repoId]
                                  }
                                ]);
                            _load();
                          },
                        ),
                        Expanded(
                          child: InkWell(
                            onTap: () => _edit(t),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 6),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(children: [
                                    if (cat.isNotEmpty) ...[
                                      ZcPill(cat, color: Zc.accent2),
                                      const SizedBox(width: 6),
                                    ],
                                    Expanded(
                                      child: Text('${t['title'] ?? ''}',
                                          style: TextStyle(
                                            fontSize: 14,
                                            color: done ? Zc.text3 : Zc.text,
                                            decoration: done
                                                ? TextDecoration.lineThrough
                                                : null,
                                          )),
                                    ),
                                  ]),
                                  if ('${t['note'] ?? ''}'.isNotEmpty)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 4),
                                      child: Text('${t['note']}',
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                              fontSize: 11, color: Zc.text2)),
                                    ),
                                  if (due != null)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 3),
                                      child: Text(
                                        '截止 ${DateFormat('MM-dd HH:mm').format(DateTime.fromMillisecondsSinceEpoch(due))}',
                                        style: const TextStyle(
                                            fontSize: 11, color: Zc.text3),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: '删除',
                          onPressed: () async {
                            ZyDb.instance.deleteTodo('${t['id']}');
                            await UndoService.instance.push(
                                '删除待办：${t['title'] ?? ''}',
                                [
                                  {
                                    'sql':
                                        'INSERT OR REPLACE INTO todos(id, repo_id, title, note, due, done, source_memory, ts, category) VALUES(?,?,?,?,?,?,?,?,?)',
                                    'args': [
                                      t['id'], ZyDb.instance.repoId, t['title'],
                                      t['note'], t['due'], t['done'],
                                      t['source_memory'], t['ts'], t['category']
                                    ]
                                  }
                                ]);
                            _load();
                          },
                          icon: const Icon(Icons.close,
                              size: 18, color: Zc.text3),
                        ),
                      ],
                    ),
                  );
                }),
              ],
            ),
    );
  }
}
