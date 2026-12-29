import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/db/zy_db.dart';
import '../../core/theme/zc.dart';
import '../../widgets/zc_widgets.dart';
import 'run_detail_page.dart';

class RunHistoryPage extends StatefulWidget {
  final String? workflowId;
  final String? workflowName;

  const RunHistoryPage({super.key, this.workflowId, this.workflowName});

  @override
  State<RunHistoryPage> createState() => _RunHistoryPageState();
}

class _RunHistoryPageState extends State<RunHistoryPage> {
  List<Map<String, Object?>> _runs = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    final l = ZyDb.instance.runs(workflowId: widget.workflowId);
    if (!mounted) return;
    setState(() => _runs = l);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: Text(widget.workflowName == null
            ? '运行历史'
            : '运行历史 · ${widget.workflowName}'),
        actions: [
          IconButton(
            tooltip: '刷新',
            onPressed: _load,
            icon: const Icon(Icons.refresh, size: 20, color: Zc.text2),
          ),
        ],
      ),
      body: _runs.isEmpty
          ? const ZcEmptyState(
              icon: Icons.history_outlined,
              title: '还没有运行记录',
              hint: '收起收件箱里的内容后，会自动记录每一次规则执行\n点开可看输入/输出/耗时/失败原因',
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
              children: [
                const Text('每次自动处理都可查、可重放',
                    style: TextStyle(fontSize: 12, color: Zc.text2)),
                const SizedBox(height: 14),
                ..._runs.map((r) {
                  final status = '${r['status']}';
                  final color = status == 'failed'
                      ? Zc.danger
                      : status == 'running'
                          ? Zc.warn
                          : Zc.ok;
                  final dur = (r['duration_ms'] as int?) ?? 0;
                  final started = (r['started'] as int?) ?? 0;
                  return ZcCard(
                    margin: const EdgeInsets.only(bottom: 10),
                    child: InkWell(
                      onTap: () {
                        Navigator.of(context)
                            .push(MaterialPageRoute(
                                builder: (_) => RunDetailPage(runId: '${r['id']}')))
                            .then((_) => _load());
                      },
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                    '${r['wf_name'] ?? r['workflow_id'] ?? ''}',
                                    style: const TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600)),
                                const SizedBox(height: 4),
                                Text(
                                  '${DateFormat('MM-dd HH:mm').format(DateTime.fromMillisecondsSinceEpoch(started))}'
                                  ' · ${dur}ms',
                                  style: const TextStyle(
                                      fontSize: 11, color: Zc.text3),
                                ),
                              ],
                            ),
                          ),
                          ZcPill(status, color: color),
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
