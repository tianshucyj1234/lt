import 'package:flutter/material.dart';

import '../../core/db/zy_db.dart';
import '../../core/theme/zc.dart';
import '../../core/ui/exit_app.dart';
import '../../widgets/zc_widgets.dart';
import '../automation/workflow_canvas_page.dart';
import '../backup/backup_page.dart';
import '../canvas/boards_page.dart';
import '../chat/chat_page.dart';
import '../event/event_detail_page.dart';
import '../repo/repos_page.dart';
import '../runs/run_history_page.dart';
import '../settings/model_settings_page.dart';
import '../settings/permissions_page.dart';
import '../settings/privacy_page.dart';
import '../todo/todo_page.dart';

/// 命令面板：搜索记忆 / 规则 + 快捷动作
class CommandPalettePage extends StatefulWidget {
  const CommandPalettePage({super.key});

  @override
  State<CommandPalettePage> createState() => _CommandPalettePageState();
}

class _CommandPalettePageState extends State<CommandPalettePage> {
  final _c = TextEditingController();
  String _q = '';

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _showMemory(Map m) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Zc.bg1,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => ZySheetClose(child: Padding(
        padding: const EdgeInsets.all(20),
        child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${m['title'] ?? ''}',
                style: const TextStyle(
                    fontSize: 16, fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            Text('${m['body'] ?? ''}',
                style: const TextStyle(
                    fontSize: 13, height: 1.6, color: Zc.text2)),
            const SizedBox(height: 12),
            if ('${m['source_event_id'] ?? ''}'.isNotEmpty)
              OutlinedButton(
                onPressed: () {
                  Navigator.pop(ctx);
                  Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => EventDetailPage(
                          eventId: '${m['source_event_id']}')));
                },
                child: const Text('看原文'),
              ),
          ],
        ),
        ),
      )),
    );
  }

  List<Map<String, Object?>> _actions() => const [
        {'title': '待办', 'page': 'todo', 'icon': Icons.checklist_outlined},
        {'title': '问一句（可溯源）', 'page': 'chat', 'icon': Icons.forum_outlined},
        {'title': '主题画布', 'page': 'canvas', 'icon': Icons.dashboard_customize_outlined},
        {'title': '运行历史', 'page': 'runs', 'icon': Icons.history},
        {'title': '模型配置（BYOK）', 'page': 'model', 'icon': Icons.key_outlined},
        {'title': '权限与入口', 'page': 'perm', 'icon': Icons.tune},
        {'title': '隐私与默认', 'page': 'privacy', 'icon': Icons.privacy_tip_outlined},
        {'title': '仓库与存储', 'page': 'repos', 'icon': Icons.folder_outlined},
        {'title': '备份与恢复', 'page': 'backup', 'icon': Icons.inventory_2_outlined},
      ];

  void _go(String page) {
    Widget w;
    switch (page) {
      case 'todo':
        w = const TodoPage();
        break;
      case 'chat':
        w = const ChatPage();
        break;
      case 'canvas':
        w = const BoardsPage();
        break;
      case 'runs':
        w = const RunHistoryPage();
        break;
      case 'model':
        w = const ModelSettingsPage();
        break;
      case 'perm':
        w = const PermissionsPage();
        break;
      case 'privacy':
        w = const PrivacyPage();
        break;
      case 'repos':
        w = const ReposPage();
        break;
      default:
        w = const BackupPage();
    }
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => w));
  }

  @override
  Widget build(BuildContext context) {
    final q = _q.trim();
    final memories =
        q.isEmpty ? const <Map<String, Object?>>[] : ZyDb.instance.retrieveMemories(q, limit: 8);
    final workflows = ZyDb.instance
        .workflowDefs()
        .where((w) => q.isNotEmpty && '${w['name']}'.toLowerCase().contains(q.toLowerCase()))
        .toList();
    final actions = _actions()
        .where((a) => q.isEmpty || '${a['title']}'.contains(q))
        .toList();
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(title: const Text('搜索 / 命令')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
            child: TextField(
              controller: _c,
              autofocus: true,
              onChanged: (v) => setState(() => _q = v),
              style: const TextStyle(fontSize: 14, color: Zc.text),
              decoration: InputDecoration(
                hintText: '搜记忆、规则、快捷动作…',
                hintStyle: const TextStyle(fontSize: 13, color: Zc.text3),
                prefixIcon: const Icon(Icons.search, size: 18, color: Zc.text3),
                filled: true,
                fillColor: Zc.inputFill,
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
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 100),
              children: [
                if (memories.isNotEmpty) ...[
                  const ZcSectionTitle('记忆'),
                  ...memories.map((m) => ZcCard(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                        child: InkWell(
                          onTap: () => _showMemory(m),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('${m['title'] ?? ''}',
                                  style: const TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w600)),
                              const SizedBox(height: 4),
                              Text('${m['body'] ?? ''}',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      fontSize: 11.5, color: Zc.text2)),
                            ],
                          ),
                        ),
                      )),
                ],
                if (workflows.isNotEmpty) ...[
                  const ZcSectionTitle('规则'),
                  ...workflows.map((w) => ZcCard(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
                        child: ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: Text('${w['name']}',
                              style: const TextStyle(fontSize: 13.5)),
                          trailing: const Icon(Icons.chevron_right,
                              size: 18, color: Zc.text3),
                          onTap: () => Navigator.of(context).push(
                              MaterialPageRoute(
                                  builder: (_) => WorkflowCanvasPage(
                                      workflowId: '${w['id']}',
                                      name: '${w['name']}'))),
                        ),
                      )),
                ],
                if (actions.isNotEmpty) ...[
                  ZcSectionTitle(q.isEmpty ? '快捷动作' : '动作'),
                  ...actions.map((a) => ZcCard(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
                        child: ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(a['icon'] as IconData,
                              size: 20, color: Zc.accent),
                          title: Text('${a['title']}',
                              style: const TextStyle(fontSize: 13.5)),
                          trailing: const Icon(Icons.chevron_right,
                              size: 18, color: Zc.text3),
                          onTap: () => _go('${a['page']}'),
                        ),
                      )),
                ],
                if (q.isNotEmpty &&
                    memories.isEmpty &&
                    workflows.isEmpty &&
                    actions.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 40),
                    child: ZcEmptyState(
                      icon: Icons.search_off_outlined,
                      title: '没有找到',
                      hint: '换个关键词，或去记忆页搜索',
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
