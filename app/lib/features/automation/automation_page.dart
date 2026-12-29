import 'package:flutter/material.dart';

import '../../core/db/zy_db.dart';
import '../../core/theme/zc.dart';
import '../../core/undo/undo_service.dart';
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
    UndoService.instance.addListener(_load);
  }

  @override
  void dispose() {
    UndoService.instance.removeListener(_load);
    super.dispose();
  }

  void _load() {
    final list = ZyDb.instance.workflowDefs();
    if (!mounted) return;
    setState(() => _defs = list);
  }

  static const _templates = <String, String>{
    '验证码速取': 'builtin_verify_code',
    '截图报错诊断': 'builtin_screenshot',
    '语音纪要': 'builtin_voice_memo',
    '网页剪藏': 'builtin_webclip',
    'PDF 剪藏': 'builtin_pdf_clip',
    '账单 / 快递 / 日程': 'builtin_bill_express',
  };

  Future<String?> _askName(String title, String hint) async {
    final c = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title, style: const TextStyle(fontSize: 15)),
        content: TextField(
          controller: c,
          autofocus: true,
          decoration: InputDecoration(hintText: hint),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('取消')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('创建')),
        ],
      ),
    );
    if (ok != true) return null;
    final t = c.text.trim();
    return t.isEmpty ? null : t;
  }

  Future<void> _openCanvas(String id, String name) async {
    if (!mounted) return;
    await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => WorkflowCanvasPage(workflowId: id, name: name)));
    _load();
  }

  Future<void> _newRule() async {
    final name = await _askName('新建规则', '规则名字');
    if (name == null) return;
    try {
      final id = ZyDb.instance.createWorkflow(
        name: name,
        dagJson:
            '{"entry":"n1","nodes":[{"id":"n1","type":"extract","pattern":"(.+)","group":1,"as":"value","next":""}]}',
      );
      await UndoService.instance.push('新建规则：$name', [
        {
          'sql': 'DELETE FROM workflow_defs WHERE id=? AND repo_id=?',
          'args': [id, ZyDb.instance.repoId]
        }
      ]);
      await _openCanvas(id, name);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('新建规则没成功')));
    }
  }

  Future<void> _useTemplate(String label) async {
    final src = _templates[label];
    if (src == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('使用模板：$label', style: const TextStyle(fontSize: 15)),
        content: const Text('会复制一份内置模板作为你的新规则，之后可在画布里修改。',
            style: TextStyle(fontSize: 12.5, height: 1.6)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('取消')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('复制并使用')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      final name = '$label 副本';
      final id = ZyDb.instance.duplicateWorkflow(src, name);
      await UndoService.instance.push('从模板新建规则：$label', [
        {
          'sql': 'DELETE FROM workflow_defs WHERE id=? AND repo_id=?',
          'args': [id, ZyDb.instance.repoId]
        }
      ]);
      await _openCanvas(id, name);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('模板复制没成功')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: const Text('自动化'),
        actions: [
          IconButton(
            tooltip: '新建规则',
            onPressed: _newRule,
            icon: const Icon(Icons.add, size: 22, color: Zc.text),
          ),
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
                  const ZcSectionTitle('官方模板（点一下复制安装）'),
                  const Text('内置 6 个模板，离线可用；点一下复制成你的规则，再在画布里改。',
                      style: TextStyle(fontSize: 11, color: Zc.text3)),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _templates.keys
                        .map((t) => InkWell(
                              borderRadius: BorderRadius.circular(99),
                              onTap: () => _useTemplate(t),
                              child: ZcPill(t, color: Zc.accent),
                            ))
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
                hint: '点右上角 + 新建规则，或点上面的模板复制一份',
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
                          onChanged: (v) async {
                            final old = w['enabled'] == 1;
                            ZyDb.instance
                                .setWorkflowEnabled('${w['id']}', v);
                            await UndoService.instance.push(
                                '${v ? '启用' : '停用'}规则：${w['name'] ?? ''}',
                                [
                                  {
                                    'sql':
                                        'UPDATE workflow_defs SET enabled=? WHERE id=? AND repo_id=?',
                                    'args': [old ? 1 : 0, w['id'], ZyDb.instance.repoId]
                                  }
                                ]);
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
