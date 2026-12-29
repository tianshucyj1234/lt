import 'package:flutter/material.dart';

import '../../core/db/zy_db.dart';
import '../../core/theme/zc.dart';
import '../../widgets/zc_widgets.dart';
import '../runs/run_history_page.dart';
import 'workflow_canvas_page.dart';

class AutomationPage extends StatefulWidget {
  const AutomationPage({super.key});

  @override
  State<AutomationPage> createState() => _AutomationPageState();
}

class _AutomationPageState extends State<AutomationPage> {
  List<Map<String, Object?>> _defs = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    final list = ZyDb.instance.workflowDefs();
    if (!mounted) return;
    setState(() => _defs = list);
  }

  static const _templates = <String>[
    '验证码速取',
    '截图报错诊断',
    '语音纪要',
    '网页 / PDF 剪藏',
    '账单 · 快递 · 日程',
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: const Text('自动化'),
        actions: [
          IconButton(
            tooltip: '运行历史',
            onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const RunHistoryPage())),
            icon: const Icon(Icons.history, size: 20, color: Zc.text2),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async { _load(); },
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 100),
          children: [
            const Text('规则引擎 · 确定性优先，AI 兜底',
                style: TextStyle(fontSize: 12, color: Zc.text2)),
            const SizedBox(height: 16),
            ZcCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const ZcSectionTitle('官方模板包 · 5 个模板 / 6 个场景'),
                  const Text('首批内置在本地，离线可用（接入后自动出现在这里）',
                      style: TextStyle(fontSize: 11, color: Zc.text3)),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _templates
                        .map((t) => ZcPill(t, color: Zc.accent))
                        .toList(),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            if (_defs.isEmpty)
              const ZcEmptyState(
                icon: Icons.auto_fix_high_outlined,
                title: '还没有规则',
                hint: '规则引擎（DAG）与可视化画布将在下一批接入\n届时会用模板 + 表单 + 试跑帮你搭第一条自动化',
              )
            else ...[
              ZcSectionTitle('我的规则', trailing: '${_defs.length} 条'),
              ..._defs.map((w) => ZcCard(
                    margin: const EdgeInsets.only(bottom: 12),
                    child: Row(
                      children: [
                        Expanded(
                          child: InkWell(
                            onTap: () => Navigator.of(context).push(
                                MaterialPageRoute(
                                    builder: (_) => WorkflowCanvasPage(
                                        workflowId: '${w['id']}',
                                        name: '${w['name']}'))),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                  vertical: 8),
                              child: Text('${w['name']}',
                                  style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600)),
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: '该规则的运行历史',
                          onPressed: () => Navigator.of(context).push(
                              MaterialPageRoute(
                                  builder: (_) => RunHistoryPage(
                                      workflowId: '${w['id']}',
                                      workflowName: '${w['name']}'))),
                          icon: const Icon(Icons.history,
                              size: 18, color: Zc.text3),
                        ),
                        Switch(
                          value: w['enabled'] == 1,
                          onChanged: (v) {
                            ZyDb.instance
                                .setWorkflowEnabled('${w['id']}', v);
                            _load();
                          },
                        ),
                      ],
                    ),
                  )),
            ],
          ],
        ),
      ),
    );
  }
}
