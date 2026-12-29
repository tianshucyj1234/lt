import 'dart:io';

import 'package:flutter/material.dart';

import '../../core/db/zy_db.dart';
import '../../core/settings/app_settings.dart';
import '../../core/theme/zc.dart';
import '../../core/ui/exit_app.dart';
import '../../widgets/zc_widgets.dart';
import '../canvas/boards_page.dart';
import '../chat/chat_page.dart';
import '../settings/about_page.dart';
import '../settings/model_settings_page.dart';
import '../settings/permissions_page.dart';
import '../backup/backup_page.dart';
import '../repo/repos_page.dart';
import '../onboarding/onboarding_page.dart';
import '../flashcards/flashcard_page.dart';
import '../home/home_profile_sheet.dart';
import '../import/import_page.dart';
import '../report/report_page.dart';
import '../settings/privacy_page.dart';
import '../sources/sources_page.dart';
import '../timemachine/time_machine_page.dart';
import '../todo/todo_page.dart';

class MePage extends StatefulWidget {
  const MePage({super.key});

  @override
  State<MePage> createState() => _MePageState();
}

class _MePageState extends State<MePage> {
  @override
  void initState() {
    super.initState();
    AppSettings.instance.addListener(_onSettings);
  }

  @override
  void dispose() {
    AppSettings.instance.removeListener(_onSettings);
    super.dispose();
  }

  void _onSettings() {
    if (mounted) setState(() {});
  }

  Widget _avatar() {
    final path = AppSettings.instance.avatarPath;
    final has = path != null && path.isNotEmpty && File(path).existsSync();
    return Container(
      width: 52,
      height: 52,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white.withOpacity(0.85), width: 1.3),
        boxShadow: [
          BoxShadow(
              color: const Color(0xFF37525A).withOpacity(0.14),
              blurRadius: 14,
              offset: const Offset(0, 5)),
        ],
      ),
      child: ClipOval(
        child: has
            ? Image.file(File(path!),
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) =>
                    Image.asset('assets/app_icon.png', fit: BoxFit.cover))
            : Image.asset('assets/app_icon.png', fit: BoxFit.cover),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final events = ZyDb.instance.countOf('events');
    final cards = ZyDb.instance.countOf('inbox_cards');
    final memories = ZyDb.instance.countOf('memory_items');
    final workflows = ZyDb.instance.countOf('workflow_defs');
    final plugins = ZyDb.instance.countOf('plugins');
    final todos = ZyDb.instance.countOf('todos');

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: const Text('我的'),
        actions: [
          IconButton(
            tooltip: '退出应用',
            onPressed: () => confirmExitApp(context),
            icon: const Icon(Icons.power_settings_new, color: Zc.text2),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 100),
        children: [
          ZcCard(
            padding: const EdgeInsets.all(20),
            child: Row(
              children: [
                _avatar(),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(AppSettings.instance.homeName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 20, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 4),
                      Text(AppSettings.instance.homeSlogan,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 12, color: Zc.text2)),
                    ],
                  ),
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
                _row('待办', '$todos'),
                _row('插件', '$plugins'),
                const SizedBox(height: 6),
                const Text('全部数据仅存本机（应用私有目录）；默认不上传。',
                    style: TextStyle(fontSize: 11, color: Zc.text3)),
              ],
            ),
          ),
          const SizedBox(height: 18),
          ZcCard(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Column(
              children: [
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.checklist_outlined, color: Zc.accent),
                  title: const Text('待办', style: TextStyle(fontSize: 14)),
                  trailing: const Icon(Icons.chevron_right, color: Zc.text3),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => const TodoPage())),
                ),
                const Divider(color: Zc.line, height: 1),
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.forum_outlined, color: Zc.cyan),
                  title: const Text('问一句（可溯源）', style: TextStyle(fontSize: 14)),
                  trailing: const Icon(Icons.chevron_right, color: Zc.text3),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => const ChatPage())),
                ),
                const Divider(color: Zc.line, height: 1),
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.tune, color: Zc.accent2),
                  title: const Text('权限与入口', style: TextStyle(fontSize: 14)),
                  subtitle: const Text('分享 / 通知监听 / 悬浮球 / 语音',
                      style: TextStyle(fontSize: 11, color: Zc.text2)),
                  trailing: const Icon(Icons.chevron_right, color: Zc.text3),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => const PermissionsPage())),
                ),
                const Divider(color: Zc.line, height: 1),
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.privacy_tip_outlined, color: Zc.ok),
                  title: const Text('隐私与默认', style: TextStyle(fontSize: 14)),
                  subtitle: const Text('仅本地模式 / 极简主题 / 云端调用记录',
                      style: TextStyle(fontSize: 11, color: Zc.text2)),
                  trailing: const Icon(Icons.chevron_right, color: Zc.text3),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => const PrivacyPage())),
                ),
                const Divider(color: Zc.line, height: 1),
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.folder_outlined, color: Zc.accent),
                  title: const Text('仓库与存储', style: TextStyle(fontSize: 14)),
                  subtitle: const Text('多仓库 / 独立数据库 / 切换',
                      style: TextStyle(fontSize: 11, color: Zc.text2)),
                  trailing: const Icon(Icons.chevron_right, color: Zc.text3),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => const ReposPage())),
                ),
                const Divider(color: Zc.line, height: 1),
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.inventory_2_outlined, color: Zc.warn),
                  title: const Text('备份与恢复', style: TextStyle(fontSize: 14)),
                  subtitle: const Text('导出 JSON / 从备份恢复（不含 Key）',
                      style: TextStyle(fontSize: 11, color: Zc.text2)),
                  trailing: const Icon(Icons.chevron_right, color: Zc.text3),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => const BackupPage())),
                ),
                const Divider(color: Zc.line, height: 1),
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.summarize_outlined, color: Zc.accent),
                  title: const Text('简报与周报', style: TextStyle(fontSize: 14)),
                  subtitle: const Text('今日 / 本周统计，可 AI 总结',
                      style: TextStyle(fontSize: 11, color: Zc.text2)),
                  trailing: const Icon(Icons.chevron_right, color: Zc.text3),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => const ReportPage())),
                ),
                const Divider(color: Zc.line, height: 1),
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.dashboard_customize_outlined,
                      color: Zc.cyan),
                  title: const Text('主题画布', style: TextStyle(fontSize: 14)),
                  subtitle: const Text('主题 / 观点 / 素材：拖动、融合、关联',
                      style: TextStyle(fontSize: 11, color: Zc.text2)),
                  trailing: const Icon(Icons.chevron_right, color: Zc.text3),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => const BoardsPage())),
                ),
                const Divider(color: Zc.line, height: 1),
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.auto_stories_outlined,
                      color: Zc.accent2),
                  title: const Text('使用引导', style: TextStyle(fontSize: 14)),
                  subtitle: const Text('重看 3 步上手引导',
                      style: TextStyle(fontSize: 11, color: Zc.text2)),
                  trailing: const Icon(Icons.chevron_right, color: Zc.text3),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => const OnboardingPage())),
                ),
                const Divider(color: Zc.line, height: 1),
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.rss_feed, color: Zc.warn),
                  title: const Text('订阅与入口', style: TextStyle(fontSize: 14)),
                  subtitle: const Text('RSS / Webhook / NFC / 桌面组件',
                      style: TextStyle(fontSize: 11, color: Zc.text2)),
                  trailing: const Icon(Icons.chevron_right, color: Zc.text3),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => const SourcesPage())),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          ZcCard(
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.key_outlined, color: Zc.accent),
              title: const Text('模型配置（BYOK）',
                  style: TextStyle(fontSize: 14)),
              subtitle: const Text('用你自己的 Key 接入模型；Key 只存本机',
                  style: TextStyle(fontSize: 11, color: Zc.text2)),
              trailing: const Icon(Icons.chevron_right, color: Zc.text3),
              onTap: () => Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => const ModelSettingsPage())),
            ),
          ),
          const SizedBox(height: 18),
          ZcCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const ZcSectionTitle('更多工具'),
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.tune, color: Zc.accent),
                  title: const Text('主页外观与名称',
                      style: TextStyle(fontSize: 14)),
                  subtitle: const Text('头像 / 背景 / 名字 / 标语',
                      style: TextStyle(fontSize: 11, color: Zc.text2)),
                  trailing: const Icon(Icons.chevron_right, color: Zc.text3),
                  onTap: () => showModalBottomSheet<void>(
                    context: context,
                    isScrollControlled: true,
                    backgroundColor: Colors.transparent,
                    builder: (_) => const HomeProfileSheet(),
                  ),
                ),
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.style_outlined, color: Zc.accent),
                  title: const Text('闪卡复习', style: TextStyle(fontSize: 14)),
                  subtitle: const Text('记忆变卡片，间隔重复',
                      style: TextStyle(fontSize: 11, color: Zc.text2)),
                  trailing: const Icon(Icons.chevron_right, color: Zc.text3),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => const FlashcardPage())),
                ),
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.history_toggle_off, color: Zc.warn),
                  title: const Text('时间机器', style: TextStyle(fontSize: 14)),
                  subtitle: const Text('按备份快照多步回滚',
                      style: TextStyle(fontSize: 11, color: Zc.text2)),
                  trailing: const Icon(Icons.chevron_right, color: Zc.text3),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => const TimeMachinePage())),
                ),
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.file_open_outlined, color: Zc.accent2),
                  title: const Text('导入向导', style: TextStyle(fontSize: 14)),
                  subtitle: const Text('Obsidian / Notion Markdown',
                      style: TextStyle(fontSize: 11, color: Zc.text2)),
                  trailing: const Icon(Icons.chevron_right, color: Zc.text3),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => const ImportPage())),
                ),
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.info_outline, color: Zc.text2),
                  title: const Text('关于与更新', style: TextStyle(fontSize: 14)),
                  subtitle: const Text('版本、隐私说明、检查更新',
                      style: TextStyle(fontSize: 11, color: Zc.text2)),
                  trailing: const Icon(Icons.chevron_right, color: Zc.text3),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => const AboutPage())),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          ZcCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const ZcSectionTitle('开发进度'),
                const Text(
                  '功能已全部接入；当前进行最后的 UI 升级与真机回归验收。',
                  style: TextStyle(fontSize: 12, height: 1.7, color: Zc.text2),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          Center(
            child: Text('${AppSettings.instance.homeName} v0.1.0 · 本地优先',
                style: const TextStyle(fontSize: 11, color: Zc.text3)),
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
