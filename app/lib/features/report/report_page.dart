import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../core/db/zy_db.dart';
import '../../core/provider/provider_service.dart';
import '../../core/settings/app_settings.dart';
import '../../core/theme/zc.dart';
import '../../widgets/zc_widgets.dart';

/// 今日 / 本周简报：本地规则生成，可选 AI 总结
class ReportPage extends StatefulWidget {
  const ReportPage({super.key});

  @override
  State<ReportPage> createState() => _ReportPageState();
}

class _ReportPageState extends State<ReportPage> {
  bool _weekly = true;
  bool _busy = false;
  String? _aiText;

  String _sourceLabel(String s) {
    switch (s) {
      case 'notification':
        return '通知';
      case 'share':
        return '分享';
      case 'clipboard':
        return '剪贴板';
      case 'screenshot':
        return '截图';
      case 'voice':
        return '语音';
      case 'webclip':
        return '网页';
      case 'pdf':
        return 'PDF';
      case 'manual':
        return '手动';
      default:
        return s.isEmpty ? '其他' : s;
    }
  }

  Map<String, dynamic> _collect() {
    final raw = ZyDb.instance.raw;
    final repo = ZyDb.instance.repoId;
    if (raw == null) return {'md': '', 'title': '简报'};
    final now = DateTime.now();
    final start = _weekly
        ? now.subtract(const Duration(days: 7))
        : DateTime(now.year, now.month, now.day);
    final since = start.millisecondsSinceEpoch;
    int count(String table, String col) {
      try {
        final rs = raw.select(
            'SELECT COUNT(*) AS c FROM $table WHERE repo_id=? AND $col>=?',
            [repo, since]);
        return (rs.first['c'] as int?) ?? 0;
      } catch (_) {
        return 0;
      }
    }

    final events = count('events', 'ts');
    final memories = count('memory_items', 'ts');
    final todosAdded = count('todos', 'ts');
    int openTodos = 0;
    try {
      openTodos = (raw.select(
                  'SELECT COUNT(*) AS c FROM todos WHERE repo_id=? AND done=0',
                  [repo])
              .first['c'] as int?) ??
          0;
    } catch (_) {}

    final sources = <Map<String, Object?>>[];
    try {
      sources.addAll(raw
          .select(
              'SELECT source, COUNT(*) AS c FROM events WHERE repo_id=? AND ts>=? GROUP BY source ORDER BY c DESC',
              [repo, since])
          .map((r) => Map<String, Object?>.from(r)));
    } catch (_) {}

    final recent = <Map<String, Object?>>[];
    try {
      recent.addAll(raw
          .select(
              'SELECT title, ts, layer FROM memory_items WHERE repo_id=? AND status=? AND ts>=? ORDER BY ts DESC LIMIT 6',
              [repo, 'active', since])
          .map((r) => Map<String, Object?>.from(r)));
    } catch (_) {}

    final b = StringBuffer();
    final title = _weekly ? '本周简报' : '今日简报';
    b.writeln('# $title');
    b.writeln('');
    b.writeln('统计区间：${DateFormat('MM-dd').format(start)} ~ ${DateFormat('MM-dd').format(now)}');
    b.writeln('');
    b.writeln('- 新增事件：$events 条');
    b.writeln('- 新增记忆：$memories 条');
    b.writeln('- 新增待办：$todosAdded 条（当前未完成 $openTodos 条）');
    b.writeln('');
    if (sources.isNotEmpty) {
      b.writeln('## 来源分布');
      for (final s in sources) {
        b.writeln('- ${_sourceLabel('${s['source']}')}：${s['c']} 条');
      }
      b.writeln();
    }
    if (recent.isNotEmpty) {
      b.writeln('## 最近记忆');
      for (final m in recent) {
        b.writeln('- ${m['title'] ?? ''}');
      }
    }
    return {'md': b.toString().trim(), 'title': title};
  }

  Future<void> _aiSummary(String md) async {
    final pid = ProviderService.firstId();
    if (pid == null) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('还没有配置模型：我的 → 模型配置（BYOK）')));
      return;
    }
    setState(() => _busy = true);
    try {
      final r = await ProviderService.chat(
        providerId: pid,
        prompt: '请把下面这份本地统计整理成简短、好读的中文${_weekly ? '周报' : '今日简报'}，'
            '突出重点与下一步建议，不要编造数据：\n\n$md',
        system: '你是${AppSettings.instance.homeName}的简报助手。只依据给定数据，简洁、可执行。',
      );
      if (!mounted) return;
      setState(() {
        _aiText = r;
        _busy = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('AI 总结没成功，稍后再试')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = _collect();
    final md = '${data['md']}';
    final report = _aiText == null ? md : md + '\n\n---\n\n## AI 总结\n$_aiText';
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(title: const Text('简报与周报')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
        children: [
          Row(
            children: [
              ChoiceChip(
                label: const Text('今日'),
                selected: !_weekly,
                onSelected: (_) => setState(() {
                  _weekly = false;
                  _aiText = null;
                }),
              ),
              const SizedBox(width: 8),
              ChoiceChip(
                label: const Text('本周'),
                selected: _weekly,
                onSelected: (_) => setState(() {
                  _weekly = true;
                  _aiText = null;
                }),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ZcCard(
            child: SelectableText(report,
                style: const TextStyle(fontSize: 13, height: 1.75)),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: report));
                    if (!mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('已复制到剪贴板')));
                  },
                  icon: const Icon(Icons.copy_outlined, size: 17),
                  label: const Text('复制'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton.icon(
                  onPressed: _busy ? null : () => _aiSummary(md),
                  icon: _busy
                      ? const SizedBox(
                          width: 15,
                          height: 15,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.white))
                      : const Icon(Icons.auto_awesome, size: 17),
                  label: Text(_busy ? '生成中…' : 'AI 总结'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          const Text('本地统计由规则直接生成，不调用模型；AI 总结需配置模型，会先按你配置的模型发送统计文本。',
              style: TextStyle(fontSize: 11, color: Zc.text3)),
        ],
      ),
    );
  }
}
