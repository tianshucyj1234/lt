import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/db/zy_db.dart';
import '../../core/theme/zc.dart';
import '../../widgets/zc_widgets.dart';

class InboxPage extends StatefulWidget {
  const InboxPage({super.key});

  @override
  State<InboxPage> createState() => _InboxPageState();
}

class _InboxPageState extends State<InboxPage> {
  List<Map<String, Object?>> _cards = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final list = ZyDb.instance.inboxCards();
    if (!mounted) return;
    setState(() {
      _cards = list;
      _loading = false;
    });
  }

  Future<void> _capture() async {
    final ctrl = TextEditingController();
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Zc.bg1,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return Padding(
          padding: EdgeInsets.fromLTRB(
              20, 18, 20, 20 + MediaQuery.of(ctx).viewInsets.bottom),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('记一条', style: TextStyle(
                  fontSize: 17, fontWeight: FontWeight.w600)),
              const SizedBox(height: 6),
              const Text('先丢进来，处理交给规则与 AI',
                  style: TextStyle(fontSize: 12, color: Zc.text2)),
              const SizedBox(height: 14),
              TextField(
                controller: ctrl,
                maxLines: 4,
                autofocus: true,
                style: const TextStyle(fontSize: 14, color: Zc.text),
                decoration: InputDecoration(
                  hintText: '想到什么、看到什么，先记下来…',
                  hintStyle: const TextStyle(color: Zc.text3),
                  filled: true,
                  fillColor: Colors.white.withOpacity(0.04),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(Zc.radiusBtn),
                    borderSide: const BorderSide(color: Zc.line),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(Zc.radiusBtn),
                    borderSide: const BorderSide(color: Zc.line),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: FilledButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('保存到收件箱'),
                ),
              ),
            ],
          ),
        );
      },
    );
    if (ok != true) return;
    final text = ctrl.text.trim();
    if (text.isEmpty) return;
    try {
      await ZyDb.instance.captureText(text);
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('已收进收件箱')));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('没保存成功，稍后再试')));
    }
  }

  void _guide(String name) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('$name · 即将接入'),
        content: const Text(
            '这个入口需要系统授权与平台通道（下一批接入）。\n\n现在可以先用「记一条」手动收录，体验收件箱与记忆流程。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('知道了'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: const Text('收件箱'),
        actions: [
          IconButton(
            tooltip: '刷新',
            onPressed: _load,
            icon: const Icon(Icons.refresh, size: 20, color: Zc.text2),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 100),
          children: [
            const Text('先收后理 · 极低摩擦捕获',
                style: TextStyle(fontSize: 12, color: Zc.text2)),
            const SizedBox(height: 16),
            ZcCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const ZcSectionTitle('快速捕获'),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      FilledButton.icon(
                        onPressed: _capture,
                        icon: const Icon(Icons.add, size: 18),
                        label: const Text('记一条'),
                      ),
                      _ghost('分享', Icons.ios_share_outlined),
                      _ghost('悬浮球', Icons.bubble_chart_outlined),
                      _ghost('通知监听', Icons.notifications_none),
                      _ghost('语音', Icons.mic_none_outlined),
                    ],
                  ),
                  const SizedBox(height: 10),
                  const Text('分享 / 悬浮球 / 通知监听 / 语音需要系统授权，下一批接入',
                      style: TextStyle(fontSize: 11, color: Zc.text3)),
                ],
              ),
            ),
            const SizedBox(height: 18),
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 30),
                child: Center(
                  child: SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
              )
            else if (_cards.isEmpty)
              const ZcEmptyState(
                icon: Icons.inbox_outlined,
                title: '收件箱还是空的',
                hint: '点「记一条」丢点东西进来\n以后可以用分享、悬浮球、通知监听、语音一键丢入',
              )
            else ...[
              ZcSectionTitle('收件箱', trailing: '${_cards.length} 条'),
              ..._cards.map(_card),
            ],
          ],
        ),
      ),
    );
  }

  Widget _ghost(String label, IconData icon) {
    return OutlinedButton.icon(
      onPressed: () => _guide(label),
      style: OutlinedButton.styleFrom(
        foregroundColor: Zc.text2,
        side: const BorderSide(color: Zc.lineHi),
      ),
      icon: Icon(icon, size: 18),
      label: Text(label),
    );
  }

  Widget _card(Map<String, Object?> c) {
    final state = '${c['state']}';
    final stateLabel = state == 'needs_review'
        ? '需要我看一眼'
        : state == 'processed'
            ? '已整理'
            : '待处理';
    final stateColor = state == 'needs_review'
        ? Zc.warn
        : state == 'processed'
            ? Zc.ok
            : Zc.accent;
    final body = '${c['original_text'] ?? ''}';
    final source = _sourceLabel('${c['source']}');
    final ts = c['created_ts'] as int?;
    final reason = c['reason_code'] == null ? '' : '原因：${c['reason_code']}';

    return ZcCard(
      margin: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ZcPill(source, color: Zc.cyan),
              const SizedBox(width: 8),
              ZcPill(stateLabel, color: stateColor),
              const Spacer(),
              Text(_fmt(ts),
                  style: const TextStyle(fontSize: 11, color: Zc.text3)),
            ],
          ),
          const SizedBox(height: 10),
          Text(body,
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                  fontSize: 14, height: 1.6, color: Zc.text)),
          if (reason.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(reason,
                style: const TextStyle(fontSize: 11, color: Zc.warn)),
          ],
        ],
      ),
    );
  }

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
      case 'manual':
        return '手动';
      default:
        return s.isEmpty ? '未知' : s;
    }
  }

  String _fmt(int? ms) {
    if (ms == null) return '';
    return DateFormat('MM-dd HH:mm')
        .format(DateTime.fromMillisecondsSinceEpoch(ms));
  }
}
