import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/db/zy_db.dart';
import '../../core/event/zy_event.dart';
import '../../core/theme/zc.dart';
import '../../widgets/zc_widgets.dart';

/// 原文（原始层，只读）：可溯源问答的落点
class EventDetailPage extends StatefulWidget {
  final String eventId;

  const EventDetailPage({super.key, required this.eventId});

  @override
  State<EventDetailPage> createState() => _EventDetailPageState();
}

class _EventDetailPageState extends State<EventDetailPage> {
  ZyEvent? _event;

  @override
  void initState() {
    super.initState();
    final m = ZyDb.instance.eventById(widget.eventId);
    if (m != null) _event = ZyEvent.fromMap(m);
  }

  @override
  Widget build(BuildContext context) {
    final ev = _event;
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(title: const Text('原文')),
      body: ev == null
          ? const ZcEmptyState(
              icon: Icons.description_outlined,
              title: '找不到这条原文',
              hint: '可能已被清理，或事件已不存在',
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
              children: [
                ZcCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          ZcPill(ZyEvent.sourceLabel(ev.source),
                              color: Zc.cyan),
                          const SizedBox(width: 8),
                          ZcPill('原始记录 · 只读', color: Zc.text3),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        DateFormat('yyyy-MM-dd HH:mm:ss').format(
                            DateTime.fromMillisecondsSinceEpoch(ev.ts)),
                        style: const TextStyle(
                            fontSize: 12, color: Zc.text3),
                      ),
                      const SizedBox(height: 14),
                      if (ev.title.isNotEmpty) ...[
                        Text(ev.title,
                            style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600)),
                        const SizedBox(height: 8),
                      ],
                      SelectableText(
                        ev.originalText,
                        style: const TextStyle(
                            fontSize: 14, height: 1.75, color: Zc.text),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                const Text('原文是原始层，不会被编辑覆盖；处理结果作为派生层单独保存。',
                    style: TextStyle(fontSize: 11, color: Zc.text3)),
              ],
            ),
    );
  }
}
