import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/db/zy_db.dart';
import '../../core/theme/zc.dart';
import '../../widgets/zc_widgets.dart';

/// 费用与调用明细：来自 audit_logs（ai_chat / ai_embed）
class UsagePage extends StatefulWidget {
  const UsagePage({super.key});
  @override
  State<UsagePage> createState() => _UsagePageState();
}

class _UsagePageState extends State<UsagePage> {
  List<Map<String, Object?>> _logs = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    final chat = ZyDb.instance.auditLogs(action: 'ai_chat', limit: 50);
    final embed = ZyDb.instance.auditLogs(action: 'ai_embed', limit: 50);
    final all = [...chat, ...embed]
      ..sort((a, b) => ((b['ts'] as int?) ?? 0)
          .compareTo((a['ts'] as int?) ?? 0));
    if (!mounted) return;
    setState(() => _logs = all);
  }

  double _costOf(String detail) {
    final m = RegExp(r'参考费用≈¥([0-9.]+)').firstMatch(detail);
    return m == null ? 0 : (double.tryParse(m.group(1)!) ?? 0);
  }

  @override
  Widget build(BuildContext context) {
    var total = 0.0;
    for (final l in _logs) {
      total += _costOf('${l['detail'] ?? ''}');
    }
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: const Text('费用与调用明细'),
        actions: [
          IconButton(
            tooltip: '刷新',
            onPressed: _load,
            icon: const Icon(Icons.refresh, size: 20, color: Zc.text2),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
        children: [
          ZcCard(
            child: Row(
              children: [
                const Icon(Icons.payments_outlined, color: Zc.warn),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('参考累计费用（估算）',
                          style: TextStyle(fontSize: 12, color: Zc.text2)),
                      Text('¥${total.toStringAsFixed(5)}',
                          style: const TextStyle(
                              fontSize: 20, fontWeight: FontWeight.w700)),
                    ],
                  ),
                ),
                const Text('以官方账单为准',
                    style: TextStyle(fontSize: 10.5, color: Zc.text3)),
              ],
            ),
          ),
          const SizedBox(height: 14),
          if (_logs.isEmpty)
            const ZcEmptyState(
              icon: Icons.receipt_long_outlined,
              title: '还没有模型调用',
              hint: '问一句、规则里的 AI 节点或云端向量检索会记录在这里',
            )
          else
            ..._logs.map((l) {
              final ok = '${l['status']}' == 'ok';
              final ts = (l['ts'] as int?) ?? 0;
              final isEmbed = '${l['action']}' == 'ai_embed';
              return ZcCard(
                margin: const EdgeInsets.only(bottom: 10),
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                              '${isEmbed ? '向量' : '对话'} · ${l['model'] ?? ''}',
                              style: const TextStyle(
                                  fontSize: 13, fontWeight: FontWeight.w600)),
                          const SizedBox(height: 3),
                          Text(
                              '${DateFormat('MM-dd HH:mm').format(DateTime.fromMillisecondsSinceEpoch(ts))}'
                              ' · ${(l['duration_ms'] as int?) ?? 0}ms',
                              style: const TextStyle(
                                  fontSize: 11, color: Zc.text3)),
                          if ('${l['detail'] ?? ''}'.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 3),
                              child: Text('${l['detail']}',
                                  style: const TextStyle(
                                      fontSize: 11, color: Zc.text2)),
                            ),
                        ],
                      ),
                    ),
                    ZcPill(ok ? '成功' : '失败', color: ok ? Zc.ok : Zc.danger),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }
}
