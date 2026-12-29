import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/db/zy_db.dart';
import '../../core/theme/zc.dart';
import '../../widgets/zc_widgets.dart';

class MemoryPage extends StatefulWidget {
  const MemoryPage({super.key});

  @override
  State<MemoryPage> createState() => _MemoryPageState();
}

class _MemoryPageState extends State<MemoryPage> {
  List<Map<String, Object?>> _items = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    final list = ZyDb.instance.memoryItems();
    if (!mounted) return;
    setState(() {
      _items = list;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: const Text('记忆'),
        actions: [
          IconButton(
            tooltip: '刷新',
            onPressed: _load,
            icon: const Icon(Icons.refresh, size: 20, color: Zc.text2),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
          : _items.isEmpty
              ? const ZcEmptyState(
                  icon: Icons.stacked_line_chart_outlined,
                  title: '还没有记忆',
                  hint: '收件箱里的内容经过规则与 AI 处理后会沉淀到这里\n可按 情景 / 语义 / 程序 / 工作 四层查看',
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 100),
                  children: [
                    const Text('四层记忆 · 可溯源',
                        style: TextStyle(fontSize: 12, color: Zc.text2)),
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
    );
  }
}
