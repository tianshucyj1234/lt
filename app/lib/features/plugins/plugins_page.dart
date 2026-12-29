import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';

import '../../core/db/zy_db.dart';
import '../../core/plugin/official_packs.dart';
import '../../core/plugin/plugin_service.dart';
import 'market_page.dart';
import '../../core/theme/zc.dart';
import '../../widgets/zc_widgets.dart';

class PluginsPage extends StatefulWidget {
  const PluginsPage({super.key});

  @override
  State<PluginsPage> createState() => _PluginsPageState();
}

class _PluginsPageState extends State<PluginsPage> {
  List<Map<String, Object?>> _plugins = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    final list = ZyDb.instance.installedPlugins();
    if (!mounted) return;
    setState(() => _plugins = list);
  }

  Future<void> _importZip() async {
    try {
      final res = await FilePicker.platform
          .pickFiles(type: FileType.custom, allowedExtensions: ['zip']);
      final path = res?.files.single.path;
      if (path == null) return;
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('正在校验插件包…')));
      final status = await PluginService.importZip(path);
      _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(status == 'verified'
              ? '插件已安装 · 签名验证通过'
              : '插件已安装 · 未签名（已做 sha256 校验）')));
    } on StateError catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('导入失败：${e.message}')));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('插件导入没成功，检查 manifest 与 zip')));
    }
  }

  void _showManifest(OfficialPack p) {
    final json = const JsonEncoder.withIndent('  ').convert(p.manifest());
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Zc.bg1,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.7,
        maxChildSize: 0.92,
        builder: (ctx, controller) => ListView(
          controller: controller,
          padding: const EdgeInsets.all(20),
          children: [
            Text(p.name, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            Text('${p.type} · v${p.version} · 官方内置',
                style: const TextStyle(fontSize: 12, color: Zc.text2)),
            const SizedBox(height: 12),
            Text('完整性：sha256 ${p.sha256Hex}',
                style: const TextStyle(fontSize: 10, color: Zc.text3)),
            const SizedBox(height: 10),
            Wrap(spacing: 8, runSpacing: 8, children: p.permissions
                .map((e) => ZcPill(e, color: Zc.accent))
                .toList()),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.04),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Zc.line),
              ),
              child: SelectableText(json,
                  style: const TextStyle(
                      fontSize: 11, height: 1.5, color: Zc.text2,
                      fontFamily: 'monospace')),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: const Text('插件'),
        actions: [
          IconButton(
            tooltip: '插件市场',
            onPressed: () async {
              await Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => const MarketPage()));
              _load();
            },
            icon: const Icon(Icons.storefront_outlined, size: 20, color: Zc.text2),
          ),
          IconButton(
            tooltip: '导入插件包（zip）',
            onPressed: _importZip,
            icon: const Icon(Icons.file_upload_outlined, size: 20, color: Zc.text2),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 100),
        children: [
          const Text('插件中心 · 官方优先 · 签名校验（本地导入与市场在下一批）',
              style: TextStyle(fontSize: 12, color: Zc.text2)),
          const SizedBox(height: 16),
          ZcSectionTitle('官方模板包', trailing: '${officialPacks.length} 个'),
          ...officialPacks.map((p) => ZcCard(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(14),
                child: InkWell(
                  onTap: () => _showManifest(p),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(p.name,
                                style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600)),
                          ),
                          ZcPill('官方', color: Zc.accent2),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(p.description,
                          style: const TextStyle(
                              fontSize: 12, height: 1.5, color: Zc.text2)),
                      const SizedBox(height: 6),
                      Text('v${p.version} · ${p.type} · sha256 ${p.shortHash}',
                          style: const TextStyle(
                              fontSize: 10.5, color: Zc.text3)),
                    ],
                  ),
                ),
              )),
          const SizedBox(height: 6),
          ZcSectionTitle('已装第三方插件', trailing: '${_plugins.length} 个'),
          if (_plugins.isEmpty)
            const ZcCard(
              child: Text('还没有第三方插件。本地插件包的导入与签名校验在下一批接入。',
                  style: TextStyle(fontSize: 12, color: Zc.text3)),
            )
          else
            ..._plugins.map((p) => ZcCard(
                  margin: const EdgeInsets.only(bottom: 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('${p['name'] ?? ''}',
                                style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600)),
                            const SizedBox(height: 4),
                            Text('${p['plugin_key']} · v${p['version'] ?? ''}',
                                style: const TextStyle(
                                    fontSize: 11, color: Zc.text3)),
                          ],
                        ),
                      ),
                      Switch(
                        value: p['enabled'] == 1,
                        onChanged: (v) {
                          PluginService.setEnabled('${p['plugin_key']}', v);
                          _load();
                        },
                      ),
                      IconButton(
                        tooltip: '卸载',
                        onPressed: () async {
                          final ok = await showDialog<bool>(
                            context: context,
                            builder: (ctx) => AlertDialog(
                              title: const Text('卸载插件'),
                              content: Text(
                                  '确定卸载「${p['name']}」？它带来的模板规则会被移除。'),
                              actions: [
                                TextButton(
                                    onPressed: () =>
                                        Navigator.pop(ctx, false),
                                    child: const Text('取消')),
                                FilledButton(
                                    onPressed: () =>
                                        Navigator.pop(ctx, true),
                                    child: const Text('卸载')),
                              ],
                            ),
                          );
                          if (ok == true) {
                            await PluginService.uninstall(
                                '${p['plugin_key']}');
                            _load();
                          }
                        },
                        icon: const Icon(Icons.delete_outline,
                            size: 18, color: Zc.text3),
                      ),
                    ],
                  ),
                )),
        ],
      ),
    );
  }
}
