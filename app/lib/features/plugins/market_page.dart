import 'dart:io';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../core/db/zy_db.dart';
import '../../core/plugin/market_service.dart';
import '../../core/plugin/plugin_service.dart';
import '../../core/theme/zc.dart';
import '../../widgets/zc_widgets.dart';

class MarketPage extends StatefulWidget {
  const MarketPage({super.key});

  @override
  State<MarketPage> createState() => _MarketPageState();
}

class _MarketPageState extends State<MarketPage> {
  List<MarketPlugin> _items = const [];
  Map<String, String> _installed = const {};
  bool _loading = true;
  String? _error;
  String? _installing;
  String _q = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await MarketService.fetch();
      final installed = {for (final e in ZyDb.instance.installedPlugins()) '${e['plugin_key']}': '${e['version']}'};
      if (!mounted) return;
      setState(() {
        _items = list;
        _installed = installed;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '市场暂时打不开，稍后重试';
      });
    }
  }

  Future<void> _install(MarketPlugin plugin) async {
    if (_installing != null) return;
    setState(() => _installing = plugin.key);
    try {
      final resp = await http
          .get(Uri.parse(plugin.downloadUrl), headers: {'User-Agent': 'ZhiYi'})
          .timeout(const Duration(seconds: 40));
      if (resp.statusCode < 200 || resp.statusCode >= 300) {
        throw StateError('下载失败 ${resp.statusCode}');
      }
      final dir = await getTemporaryDirectory();
      final f = File(p.join(dir.path, '${plugin.key}_${plugin.version}.zip'));
      await f.writeAsBytes(resp.bodyBytes);
      final status = await PluginService.importZip(f.path);
      final installed = {for (final e in ZyDb.instance.installedPlugins()) '${e['plugin_key']}': '${e['version']}'};
      if (!mounted) return;
      setState(() {
        _installed = installed;
        _installing = null;
      });
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(status == 'verified'
              ? '「${plugin.name}」已安装 · 签名验证通过'
              : '「${plugin.name}」已安装 · 已做 sha256 校验')));
    } catch (e) {
      if (!mounted) return;
      setState(() => _installing = null);
      final msg = e is StateError ? e.message : '安装没成功，稍后再试';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final q = _q.trim().toLowerCase();
    final shown = _items
        .where((p) =>
            q.isEmpty ||
            p.name.toLowerCase().contains(q) ||
            p.description.toLowerCase().contains(q) ||
            p.author.toLowerCase().contains(q))
        .toList();
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: const Text('插件市场'),
        actions: [
          IconButton(
            tooltip: '刷新',
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh, size: 20, color: Zc.text2),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
            child: TextField(
              onChanged: (v) => setState(() => _q = v),
              style: const TextStyle(fontSize: 14, color: Zc.text),
              decoration: InputDecoration(
                hintText: '搜索插件…',
                hintStyle: const TextStyle(fontSize: 13, color: Zc.text3),
                prefixIcon: const Icon(Icons.search, size: 18, color: Zc.text3),
                filled: true,
                fillColor: Colors.white.withOpacity(0.04),
                contentPadding: const EdgeInsets.symmetric(vertical: 12),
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
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
                : _error != null
                    ? ZcEmptyState(
                        icon: Icons.cloud_off_outlined,
                        title: _error!,
                        hint: '市场索引还没发布，或网络不通\n可以先在插件页用「导入插件包（zip）」',
                      )
                    : _items.isEmpty
                        ? const ZcEmptyState(
                            icon: Icons.storefront_outlined,
                            title: '市场里还没有插件',
                            hint: '官方模板包已内置在插件页；社区插件上线后会出现',
                          )
                        : ListView(
                            padding: const EdgeInsets.fromLTRB(20, 0, 20, 100),
                            children: shown.map((p) {
                              final installedVersion = _installed[p.key];
                              final installed = installedVersion != null;
                              final hasUpgrade = installed && installedVersion != p.version;
                              return ZcCard(
                                margin: const EdgeInsets.only(bottom: 10),
                                padding: const EdgeInsets.all(14),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                  children: [
                                    Row(children: [
                                      Expanded(
                                        child: Text(p.name,
                                            style: const TextStyle(
                                                fontSize: 14,
                                                fontWeight: FontWeight.w600)),
                                      ),
                                      if (p.author == 'official')
                                        ZcPill('官方', color: Zc.accent2),
                                    ]),
                                    const SizedBox(height: 4),
                                    Text(p.description,
                                        style: const TextStyle(
                                            fontSize: 12,
                                            height: 1.5,
                                            color: Zc.text2)),
                                    const SizedBox(height: 6),
                                    Text(
                                        '${p.author} · v${p.version} · ${p.type}',
                                        style: const TextStyle(
                                            fontSize: 10.5, color: Zc.text3)),
                                    if (p.permissions.isNotEmpty) ...[
                                      const SizedBox(height: 6),
                                      Wrap(
                                        spacing: 6,
                                        runSpacing: 6,
                                        children: p.permissions
                                            .map((e) => ZcPill(e))
                                            .toList(),
                                      ),
                                    ],
                                    const SizedBox(height: 8),
                                    Align(
                                      alignment: Alignment.centerRight,
                                      child: FilledButton(
                                        onPressed: (installed && !hasUpgrade) ||
                                                _installing != null
                                            ? null
                                            : () => _install(p),
                                        child: Text(
                                          installed
                                              ? (hasUpgrade
                                                  ? '升级到 v${p.version}'
                                                  : '已安装')
                                              : _installing == p.key
                                                  ? '安装中…'
                                                  : '安装',
                                          style: const TextStyle(
                                              fontSize: 12.5),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            }).toList(),
                          ),
          ),
        ],
      ),
    );
  }
}
