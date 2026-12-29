import 'package:flutter/material.dart';

import '../../core/db/zy_db.dart';
import '../../core/theme/zc.dart';
import '../../widgets/zc_widgets.dart';

class MePage extends StatefulWidget {
  const MePage({super.key});

  @override
  State<MePage> createState() => _MePageState();
}

class _MePageState extends State<MePage> {
  @override
  Widget build(BuildContext context) {
    final events = ZyDb.instance.countOf('events');
    final cards = ZyDb.instance.countOf('inbox_cards');
    final memories = ZyDb.instance.countOf('memory_items');
    final workflows = ZyDb.instance.countOf('workflow_defs');
    final plugins = ZyDb.instance.countOf('plugins');

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(title: const Text('我的')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 100),
        children: [
          ZcCard(
            padding: const EdgeInsets.all(20),
            child: Row(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: const LinearGradient(
                      colors: [Zc.accent, Zc.accent2],
                    ),
                    boxShadow: [
                      BoxShadow(
                          color: Zc.accent.withOpacity(0.35),
                          blurRadius: 18,
                          offset: const Offset(0, 6)),
                    ],
                  ),
                  child: const Icon(Icons.auto_awesome,
                      color: Colors.white, size: 24),
                ),
                const SizedBox(width: 16),
                const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('知忆',
                        style: TextStyle(
                            fontSize: 20, fontWeight: FontWeight.w700)),
                    SizedBox(height: 4),
                    Text('本地优先 · 第二大脑 + 自动化中枢',
                        style: TextStyle(fontSize: 12, color: Zc.text2)),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          ZcCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const ZcSectionTitle('本地数据'),
                _row('事件', '$events'),
                _row('收件箱', '$cards'),
                _row('记忆', '$memories'),
                _row('规则', '$workflows'),
                _row('插件', '$plugins'),
                const SizedBox(height: 6),
                const Text('全部数据仅存本机（应用私有目录）；默认不上传。',
                    style: TextStyle(fontSize: 11, color: Zc.text3)),
              ],
            ),
          ),
          const SizedBox(height: 18),
          ZcCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const ZcSectionTitle('即将接入'),
                const Text(
                  '模型配置（BYOK）、权限引导、多仓库、存储位置、备份导出、\n'
                  '主题切换（全息 / 极简）、命令面板。',
                  style: TextStyle(fontSize: 12, height: 1.7, color: Zc.text2),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          const Center(
            child: Text('知忆 v0.1.0 · 本地优先',
                style: TextStyle(fontSize: 11, color: Zc.text3)),
          ),
        ],
      ),
    );
  }

  Widget _row(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Expanded(
            child: Text(label,
                style: const TextStyle(fontSize: 13, color: Zc.text2)),
          ),
          Text(value,
              style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: Zc.text)),
        ],
      ),
    );
  }
}
