import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/db/zy_db.dart';
import '../../core/settings/app_settings.dart';
import '../../core/theme/zc.dart';
import '../../widgets/zc_widgets.dart';
import 'permissions_page.dart';

class PrivacyPage extends StatefulWidget {
  const PrivacyPage({super.key});

  @override
  State<PrivacyPage> createState() => _PrivacyPageState();
}

class _PrivacyPageState extends State<PrivacyPage> {
  @override
  Widget build(BuildContext context) {
    final settings = AppSettings.instance;
    final providers = ZyDb.instance.countOf('providers');
    final logs = ZyDb.instance.auditLogs(limit: 20);
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(title: const Text('隐私与默认')),
      body: ListenableBuilder(
        listenable: settings,
        builder: (context, _) {
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
            children: [
              const Text('默认本地，云端由你决定；可以随时一键断开。',
                  style: TextStyle(fontSize: 12, color: Zc.text2)),
              const SizedBox(height: 14),
              ZcCard(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(
                  children: [
                    SwitchListTile(
                      contentPadding:
                          const EdgeInsets.symmetric(horizontal: 12),
                      title: const Text('仅本地模式',
                          style: TextStyle(fontSize: 14)),
                      subtitle: const Text(
                          '禁止所有云端模型调用；规则、本地检索、本地 OCR/语音仍可用',
                          style: TextStyle(fontSize: 11, color: Zc.text2)),
                      value: settings.localOnly,
                      onChanged: (v) {
                        settings.setLocalOnly(v);
                      },
                    ),
                    const Divider(color: Zc.line, height: 1),
                    SwitchListTile(
                      contentPadding:
                          const EdgeInsets.symmetric(horizontal: 12),
                      title: const Text('极简主题',
                          style: TextStyle(fontSize: 14)),
                      subtitle: const Text('关闭深空渐变与光效，更省电',
                          style: TextStyle(fontSize: 11, color: Zc.text2)),
                      value: settings.minimalTheme,
                      onChanged: (v) {
                        settings.setMinimalTheme(v);
                      },
                    ),
                    const Divider(color: Zc.line, height: 1),
                    SwitchListTile(
                      contentPadding:
                          const EdgeInsets.symmetric(horizontal: 12),
                      title: const Text('云端向量检索（模型 embedding）',
                          style: TextStyle(fontSize: 14)),
                      subtitle: const Text(
                          '开启后会把记忆内容发给你配置的模型生成向量；默认关闭，失败自动回退本地向量',
                          style: TextStyle(fontSize: 11, color: Zc.text2)),
                      value: settings.remoteEmbedding,
                      onChanged: (v) {
                        settings.setRemoteEmbedding(v);
                      },
                    ),
                    const Divider(color: Zc.line, height: 1),
                    SwitchListTile(
                      contentPadding:
                          const EdgeInsets.symmetric(horizontal: 12),
                      title: const Text('每日简报通知（打开 App 时）',
                          style: TextStyle(fontSize: 14)),
                      subtitle: const Text(
                          '每天第一次打开 App 时发一条本地通知；周一发本周简报。需系统通知权限',
                          style: TextStyle(fontSize: 11, color: Zc.text2)),
                      value: settings.autoBrief,
                      onChanged: (v) {
                        settings.setAutoBrief(v);
                      },
                    ),
                    const Divider(color: Zc.line, height: 1),
                    SwitchListTile(
                      contentPadding:
                          const EdgeInsets.symmetric(horizontal: 12),
                      title: const Text('剪贴板监听（仅前台）',
                          style: TextStyle(fontSize: 14)),
                      subtitle: const Text(
                          'App 在前台时，自动把复制的新文字收进收件箱；不会读取后台剪贴板',
                          style: TextStyle(fontSize: 11, color: Zc.text2)),
                      value: settings.clipboardWatch,
                      onChanged: (v) {
                        settings.setClipboardWatch(v);
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              ZcSectionTitle('云端调用记录', trailing: '${logs.length} 条'),
              if (logs.isEmpty)
                const ZcCard(
                  child: Text('还没有云端模型调用。',
                      style: TextStyle(fontSize: 12, color: Zc.text3)),
                )
              else
                ...logs.map((l) {
                  final ok = '${l['status']}' == 'ok';
                  final ts = (l['ts'] as int?) ?? 0;
                  return ZcCard(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 10),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('${l['model'] ?? ''}',
                                  style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600)),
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
                                          fontSize: 11, color: Zc.warn)),
                                ),
                            ],
                          ),
                        ),
                        ZcPill(ok ? '成功' : '失败',
                            color: ok ? Zc.ok : Zc.danger),
                      ],
                    ),
                  );
                }),
              const SizedBox(height: 4),
              const Text('只记录模型与耗时，不记录你的密钥与原文。',
                  style: TextStyle(fontSize: 11, color: Zc.text3)),
              const SizedBox(height: 18),
              ZcCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const ZcSectionTitle('本地数据'),
                    _row('模型配置', '$providers 个'),
                    _row('数据位置', '应用私有目录'),
                    _row('密钥存储', 'Keystore 主密钥加密'),
                    _row('同步', '未开启'),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              ZcCard(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: ListTile(
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 12),
                  leading: const Icon(Icons.tune, color: Zc.accent2),
                  title: const Text('权限与入口', style: TextStyle(fontSize: 14)),
                  subtitle: const Text('分享 / 通知监听 / 悬浮球 / 语音',
                      style: TextStyle(fontSize: 11, color: Zc.text2)),
                  trailing: const Icon(Icons.chevron_right, color: Zc.text3),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => const PermissionsPage())),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _row(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Expanded(
            child:
                Text(label, style: const TextStyle(fontSize: 13, color: Zc.text2)),
          ),
          Text(value,
              style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: Zc.text)),
        ],
      ),
    );
  }
}
