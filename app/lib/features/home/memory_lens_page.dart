import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/db/zy_db.dart';
import '../../core/settings/app_settings.dart';
import '../../core/theme/zc.dart';
import '../../core/ui/exit_app.dart';
import '../../core/ui/holo_panel.dart';
import '../../widgets/zc_widgets.dart';
import '../event/event_detail_page.dart';

/// 首页四卡的落地页：今日记忆 / 温暖瞬间（全部来自真实库数据）
class MemoryLensPage extends StatefulWidget {
  final String mode; // today | warm
  final String title;
  const MemoryLensPage({super.key, required this.mode, required this.title});

  @override
  State<MemoryLensPage> createState() => _MemoryLensPageState();
}

class _MemoryLensPageState extends State<MemoryLensPage> {
  List<Map<String, Object?>> _items = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    final raw = ZyDb.instance.raw;
    var list = <Map<String, Object?>>[];
    if (raw != null) {
      try {
        final now = DateTime.now();
        final start = DateTime(now.year, now.month, now.day)
            .millisecondsSinceEpoch;
        final sql = widget.mode == 'today'
            ? "SELECT id, layer, title, body, ts, source_event_id FROM memory_items WHERE repo_id=? AND status='active' AND ts>=? ORDER BY ts DESC LIMIT 80"
            : "SELECT id, layer, title, body, ts, source_event_id FROM memory_items WHERE repo_id=? AND status='active' AND layer='episodic' ORDER BY ts DESC LIMIT 80";
        final args = widget.mode == 'today'
            ? [ZyDb.instance.repoId, start]
            : [ZyDb.instance.repoId];
        list = raw
            .select(sql, args)
            .map((r) => Map<String, Object?>.from(r))
            .toList();
      } catch (_) {}
    }
    if (!mounted) return;
    setState(() {
      _items = list;
      _loading = false;
    });
  }

  void _open(Map<String, Object?> m) {
    final eid = '${m['source_event_id'] ?? ''}';
    if (eid.isNotEmpty) {
      Navigator.of(context).push(MaterialPageRoute(
          builder: (_) => EventDetailPage(eventId: eid)));
      return;
    }
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => ZySheetClose(child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: HoloPanel(
            padding: const EdgeInsets.all(20),
            child: SizedBox(
              height: 320,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${m['title'] ?? ''}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 17, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 10),
                  const Text('温暖瞬间',
                      style: TextStyle(fontSize: 11, color: Zc.gold)),
                  const SizedBox(height: 8),
                  Expanded(
                    child: SingleChildScrollView(
                      child: Text('${m['body'] ?? ''}',
                          style: const TextStyle(
                              fontSize: 13, height: 1.7, color: Zc.text2)),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      )),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(title: Text(widget.title)),
      body: _loading
          ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
          : _items.isEmpty
              ? ZcEmptyState(
                  icon: widget.mode == 'today'
                      ? Icons.today_outlined
                      : Icons.favorite_border,
                  title: widget.mode == 'today' ? '今天还没有记忆' : '还没有温暖瞬间',
                  hint: widget.mode == 'today'
                      ? '在首页输入一句话，${AppSettings.instance.homeName}会替你记住'
                      : '日常对话、速记和规则产生的片段会出现在这里',
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(18, 8, 18, 110),
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Text('共 ${_items.length} 条 · 本地记忆',
                          style: const TextStyle(
                              fontSize: 11, color: Zc.text3)),
                    ),
                    ..._items.map((m) {
                      final ts = (m['ts'] as int?) ?? 0;
                      return ZcCard(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(14),
                        child: InkWell(
                          onTap: () => _open(m),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(children: [
                                ZcPill(widget.mode == 'warm' ? '温暖瞬间' : '今日',
                                    color: widget.mode == 'warm'
                                        ? Zc.gold
                                        : Zc.accent),
                                const Spacer(),
                                Text(
                                  DateFormat('MM-dd HH:mm').format(
                                      DateTime.fromMillisecondsSinceEpoch(ts)),
                                  style: const TextStyle(
                                      fontSize: 10.5, color: Zc.text3),
                                ),
                              ]),
                              const SizedBox(height: 8),
                              Text('${m['title'] ?? ''}',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600)),
                              const SizedBox(height: 5),
                              Text('${m['body'] ?? ''}',
                                  maxLines: 3,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      fontSize: 12,
                                      height: 1.6,
                                      color: Zc.text2)),
                            ],
                          ),
                        ),
                      );
                    }),
                  ],
                ),
    );
  }
}
