import 'package:flutter/material.dart';

import '../../core/sources/rss_service.dart';
import '../../core/sources/webhook_service.dart';
import '../../core/theme/zc.dart';
import '../../widgets/zc_widgets.dart';

class SourcesPage extends StatefulWidget {
  const SourcesPage({super.key});

  @override
  State<SourcesPage> createState() => _SourcesPageState();
}

class _SourcesPageState extends State<SourcesPage> {
  List<Map<String, String>> _feeds = const [];
  final _url = TextEditingController();
  bool _busy = false;
  bool _webhookOn = false;
  String _webhookAddr = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _url.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final l = await RssService.feeds();
    final on = WebhookService.instance.running;
    final addr = on ? await WebhookService.instance.localAddress() : '';
    if (!mounted) return;
    setState(() {
      _feeds = l;
      _webhookOn = on;
      _webhookAddr = addr;
    });
  }

  Future<void> _add() async {
    final u = _url.text.trim();
    if (u.isEmpty) return;
    await RssService.addFeed(u);
    _url.clear();
    await _load();
  }

  Future<void> _fetchAll() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final n = await RssService.fetchAll();
      if (!mounted) return;
      setState(() => _busy = false);
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('抓取完成，新增 $n 条')));
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('抓取没成功，检查订阅源')));
    }
  }

  Future<void> _toggleWebhook() async {
    if (_webhookOn) {
      await WebhookService.instance.stop();
      await _load();
      return;
    }
    final ok = await WebhookService.instance.start();
    await _load();
    if (!mounted) return;
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('启动失败：8790 端口被占用？')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(title: const Text('订阅与入口')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
        children: [
          const Text('RSS 与 Webhook 都直接把内容收进收件箱，再由规则整理。',
              style: TextStyle(fontSize: 12, color: Zc.text2)),
          const SizedBox(height: 16),
          ZcSectionTitle('RSS / Atom 订阅', trailing: '${_feeds.length} 个'),
          Row(children: [
            Expanded(
              child: TextField(
                controller: _url,
                style: const TextStyle(fontSize: 13, color: Zc.text),
                decoration: InputDecoration(
                  hintText: 'https://example.com/feed.xml',
                  hintStyle: const TextStyle(fontSize: 12, color: Zc.text3),
                  filled: true,
                  fillColor: Colors.white.withOpacity(0.04),
                  contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12, vertical: 10),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: Zc.line),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: Zc.line),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filled(
              onPressed: _add,
              icon: const Icon(Icons.add, size: 18),
            ),
          ]),
          const SizedBox(height: 8),
          Row(children: [
            OutlinedButton.icon(
              onPressed: _busy || _feeds.isEmpty ? null : _fetchAll,
              icon: const Icon(Icons.rss_feed, size: 16),
              label: Text(_busy ? '抓取中…' : '全部抓取'),
            ),
            const SizedBox(width: 10),
            const Expanded(
              child: Text('每次只收没见过的条目，最多留 300 条去重记录',
                  style: TextStyle(fontSize: 10.5, color: Zc.text3)),
            ),
          ]),
          const SizedBox(height: 12),
          if (_feeds.isEmpty)
            const ZcCard(
              child: Text('还没有订阅源。加一个 RSS / Atom 地址试试。',
                  style: TextStyle(fontSize: 12, color: Zc.text3)),
            )
          else
            ..._feeds.map((f) => ZcCard(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text((f['title'] ?? '').isEmpty ? f['url']! : f['title']!,
                                style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600)),
                            const SizedBox(height: 2),
                            Text(f['url'] ?? '',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontSize: 10.5, color: Zc.text3)),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: '抓取这个源',
                        onPressed: _busy
                            ? null
                            : () async {
                                setState(() => _busy = true);
                                try {
                                  await RssService.fetchFeed(f['url']!,
                                      f['title'] ?? '');
                                } catch (_) {}
                                if (!mounted) return;
                                setState(() => _busy = false);
                                await _load();
                              },
                        icon: const Icon(Icons.download_outlined,
                            size: 18, color: Zc.accent),
                      ),
                      IconButton(
                        tooltip: '删除订阅',
                        onPressed: () async {
                          await RssService.removeFeed(f['url']!);
                          await _load();
                        },
                        icon: const Icon(Icons.delete_outline,
                            size: 18, color: Zc.text3),
                      ),
                    ],
                  ),
                )),
          const SizedBox(height: 18),
          ZcSectionTitle('本地 Webhook'),
          ZcCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Expanded(
                    child: Text('POST 到手机上的本地地址',
                        style: const TextStyle(
                            fontSize: 13.5, fontWeight: FontWeight.w600)),
                  ),
                  ZcPill(_webhookOn ? '运行中' : '已停止',
                      color: _webhookOn ? Zc.ok : Zc.text3),
                ]),
                const SizedBox(height: 6),
                Text(
                    _webhookOn
                        ? '$_webhookAddr\n支持纯文本或 JSON {"text":"..."}；App 需在前台。'
                        : '启动后，同一 Wi-Fi 的任意设备/脚本可把内容 POST 进来。App 需在前台。',
                    style: const TextStyle(
                        fontSize: 11.5, height: 1.6, color: Zc.text2)),
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: _toggleWebhook,
                  child: Text(_webhookOn ? '停止 Webhook' : '启动 Webhook',
                      style: const TextStyle(fontSize: 12.5)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          const ZcCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('NFC · 桌面组件',
                    style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
                SizedBox(height: 6),
                Text(
                    'NFC：在系统分享面板里把文字标签分享给知忆，或在系统 NFC 设置中写入文本标签。\n桌面组件：长按桌面 → 添加组件 → 知忆，点一下打开应用记一条。',
                    style: TextStyle(fontSize: 11.5, height: 1.6, color: Zc.text2)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
