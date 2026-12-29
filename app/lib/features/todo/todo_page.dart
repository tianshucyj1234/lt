import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/db/zy_db.dart';
import '../../core/theme/zc.dart';
import '../../widgets/zc_widgets.dart';

class TodoPage extends StatefulWidget {
  const TodoPage({super.key});

  @override
  State<TodoPage> createState() => _TodoPageState();
}

class _TodoPageState extends State<TodoPage> {
  List<Map<String, Object?>> _items = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    final l = ZyDb.instance.todos();
    if (!mounted) return;
    setState(() => _items = l);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(title: const Text('待办')),
      body: _items.isEmpty
          ? const ZcEmptyState(
              icon: Icons.checklist_outlined,
              title: '还没有待办',
              hint: '规则命中后会在这里生成待办\n（例如「跟进快递」）',
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
              children: [
                const Text('规则与 AI 生成的待办，可勾选完成',
                    style: TextStyle(fontSize: 12, color: Zc.text2)),
                const SizedBox(height: 14),
                ..._items.map((t) {
                  final done = t['done'] == 1;
                  final due = t['due'] as int?;
                  return ZcCard(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 8, vertical: 6),
                    child: Row(
                      children: [
                        Checkbox(
                          value: done,
                          onChanged: (v) {
                            ZyDb.instance
                                .setTodoDone('${t['id']}', v ?? false);
                            _load();
                          },
                        ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('${t['title'] ?? ''}',
                                  style: TextStyle(
                                    fontSize: 14,
                                    color: done ? Zc.text3 : Zc.text,
                                    decoration: done
                                        ? TextDecoration.lineThrough
                                        : null,
                                  )),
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
                        IconButton(
                          tooltip: '删除',
                          onPressed: () {
                            ZyDb.instance.deleteTodo('${t['id']}');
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
