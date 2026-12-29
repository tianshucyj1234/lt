import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/db/zy_db.dart';
import '../../core/rule/rule_engine.dart';
import '../../core/theme/zc.dart';
import '../../widgets/zc_widgets.dart';
import '../event/event_detail_page.dart';

class RunDetailPage extends StatefulWidget {
  final String runId;

  const RunDetailPage({super.key, required this.runId});

  @override
  State<RunDetailPage> createState() => _RunDetailPageState();
}

class _RunDetailPageState extends State<RunDetailPage> {
  Map<String, Object?>? _run;
  List<Map<String, Object?>> _steps = const [];
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    final r = ZyDb.instance.runById(widget.runId);
    final s = ZyDb.instance.stepsForRun(widget.runId);
    if (!mounted) return;
    setState(() {
      _run = r;
      _steps = s;
    });
  }

  Future<void> _rerun() async {
    final evt = '${_run?['trigger_event_id'] ?? ''}';
    if (evt.isEmpty) return;
    setState(() => _busy = true);
    try {
      final r = await RuleEngine.processEvent(evt);
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(r.produced
              ? '已重跑：${r.summary.isEmpty ? '处理完成' : r.summary}'
              : '已重跑：规则没命中，仍需人工看一眼')));
      _load();
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('重跑失败，稍后再试')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final run = _run;
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: const Text('运行详情'),
        actions: [
          IconButton(
            tooltip: '刷新',
            onPressed: _load,
            icon: const Icon(Icons.refresh, size: 20, color: Zc.text2),
          ),
        ],
      ),
      body: run == null
          ? const ZcEmptyState(
              icon: Icons.history_outlined,
              title: '找不到这次运行',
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
                          Expanded(
                            child: Text(
                                '${run['wf_name'] ?? run['workflow_id'] ?? ''}',
                                style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600)),
                          ),
                          ZcPill('${run['status']}',
                              color: '${run['status']}' == 'failed'
                                  ? Zc.danger
                                  : '${run['status']}' == 'running'
                                      ? Zc.warn
                                      : Zc.ok),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                          '开始：${DateFormat('MM-dd HH:mm:ss').format(DateTime.fromMillisecondsSinceEpoch((run['started'] as int?) ?? 0))}',
                          style: const TextStyle(
                              fontSize: 11, color: Zc.text3)),
                      const SizedBox(height: 4),
                      Text('耗时：${(run['duration_ms'] as int?) ?? 0} ms',
                          style: const TextStyle(
                              fontSize: 11, color: Zc.text3)),
                      if ('${run['error_msg'] ?? ''}'.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text('失败原因：${run['error_msg']}',
                            style: const TextStyle(
                                fontSize: 12, color: Zc.warn)),
                      ],
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 10,
                        runSpacing: 8,
                        children: [
                          if ('${run['trigger_event_id'] ?? ''}'.isNotEmpty)
                            OutlinedButton(
                              onPressed: _busy ? null : _rerun,
                              child: Text(_busy ? '重跑中…' : '重跑',
                                  style: const TextStyle(fontSize: 12.5)),
                            ),
                          if ('${run['trigger_event_id'] ?? ''}'.isNotEmpty)
                            OutlinedButton(
                              onPressed: () => Navigator.of(context).push(
                                  MaterialPageRoute(
                                      builder: (_) => EventDetailPage(
                                          eventId: '${run['trigger_event_id']}'))),
                              child: const Text('看触发原文',
                                  style: TextStyle(fontSize: 12.5)),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                ZcSectionTitle('步骤', trailing: '${_steps.length} 步'),
                if (_steps.isEmpty)
                  const ZcCard(
                    child: Text('没有步骤记录',
                        style: TextStyle(fontSize: 12, color: Zc.text3)),
                  )
                else
                  ..._steps.map((s) {
                    final dur = (s['duration_ms'] as int?) ?? 0;
                    return ZcCard(
                      margin: const EdgeInsets.only(bottom: 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              ZcPill('${s['node_type'] ?? ''}',
                                  color: Zc.accent2),
                              const SizedBox(width: 8),
                              Text('${s['node_id'] ?? ''}',
                                  style: const TextStyle(
                                      fontSize: 12, color: Zc.text2)),
                              const Spacer(),
                              Text('${dur}ms',
                                  style: const TextStyle(
                                      fontSize: 11, color: Zc.text3)),
                            ],
                          ),
                          if ('${s['error'] ?? ''}'.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Text('${s['error']}',
                                style: const TextStyle(
                                    fontSize: 11, color: Zc.warn)),
                          ],
                        ],
                      ),
                    );
                  }),
              ],
            ),
    );
  }
}
