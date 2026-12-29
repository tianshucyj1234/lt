import 'package:flutter/material.dart';

import '../../core/db/zy_db.dart';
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(title: const Text('插件')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 100),
        children: [
          const Text('插件中心 · 官方优先 · 签名校验',
              style: TextStyle(fontSize: 12, color: Zc.text2)),
          const SizedBox(height: 16),
          const ZcCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ZcSectionTitle('生态约定'),
                Text(
                  '插件分五类：触发器 / 处理器 / 动作 / 视图 / 模板包。\n'
                  '每个插件都必须带 manifest、权限声明、sha256 与签名，\n'
                  '在受限沙箱中运行；市场为静态索引（P2 接入）。',
                  style: TextStyle(fontSize: 12, height: 1.7, color: Zc.text2),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          if (_plugins.isEmpty)
            const ZcEmptyState(
              icon: Icons.extension_outlined,
              title: '还没有安装插件',
              hint: '官方模板包与插件包将在首批内置\n导入本地插件与启用/禁用随后接入',
            )
          else
            ..._plugins.map((p) => ZcCard(
                  margin: const EdgeInsets.only(bottom: 12),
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
                      ZcPill('${p['enabled'] == 1 ? '已启用' : '未启用'}',
                          color: p['enabled'] == 1 ? Zc.ok : Zc.text3),
                    ],
                  ),
                )),
        ],
      ),
    );
  }
}
