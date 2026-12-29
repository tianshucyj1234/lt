import 'package:flutter/material.dart';

import '../../core/memory/memory_service.dart';
import '../../core/undo/undo_service.dart';
import '../../core/theme/zc.dart';
import '../../widgets/zc_widgets.dart';

class TrashPage extends StatefulWidget {
  const TrashPage({super.key});
  @override
  State<TrashPage> createState() => _TrashPageState();
}

class _TrashPageState extends State<TrashPage> {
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
    final l = MemoryOrganizeService.trashItems();
    if (!mounted) return;
    setState(() => _items = l);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(title: const Text('回收站')),
      body: _items.isEmpty
          ? const ZcEmptyState(
              icon: Icons.delete_outline,
              title: '回收站是空的',
              hint: '删除的记忆会先到这里，30 天内可恢复',
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
              children: [
                const Text('删除的记忆保留 30 天；永久删除后不可恢复。',
                    style: TextStyle(fontSize: 12, color: Zc.text2)),
                const SizedBox(height: 12),
                ..._items.map((m) => ZcCard(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('${m['title'] ?? ''}',
                                    style: const TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w600)),
                                const SizedBox(height: 3),
                                Text('${m['body'] ?? ''}',
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        fontSize: 11, color: Zc.text2)),
                              ],
                            ),
                          ),
                          TextButton(
                            onPressed: () async {
                              await MemoryOrganizeService.restoreMemory(
                                  '${m['id']}');
                              _load();
                            },
                            child: const Text('恢复',
                                style: TextStyle(fontSize: 12)),
                          ),
                          IconButton(
                            tooltip: '永久删除',
                            icon: const Icon(Icons.delete_forever,
                                size: 18, color: Zc.danger),
                            onPressed: () async {
                              final ok = await showDialog<bool>(
                                context: context,
                                builder: (ctx) => AlertDialog(
                                  title: const Text('永久删除'),
                                  content: const Text('永久删除后不能恢复，确定吗？'),
                                  actions: [
                                    TextButton(
                                        onPressed: () =>
                                            Navigator.pop(ctx, false),
                                        child: const Text('取消')),
                                    FilledButton(
                                        onPressed: () =>
                                            Navigator.pop(ctx, true),
                                        child: const Text('永久删除')),
                                  ],
                                ),
                              );
                              if (ok == true) {
                                await MemoryOrganizeService.deleteMemoryForever(
                                    '${m['id']}');
                                _load();
                              }
                            },
                          ),
                        ],
                      ),
                    )),
              ],
            ),
    );
  }
}
