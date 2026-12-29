import 'package:flutter/material.dart';

import '../../core/canvas/canvas_service.dart';
import '../../core/theme/zc.dart';
import '../../widgets/zc_widgets.dart';
import 'canvas_page.dart';

/// 画布列表：一个主题 / 观点画布
class BoardsPage extends StatefulWidget {
  const BoardsPage({super.key});

  @override
  State<BoardsPage> createState() => _BoardsPageState();
}

class _BoardsPageState extends State<BoardsPage> {
  List<Map<String, Object?>> _boards = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    final l = CanvasService.boards();
    if (!mounted) return;
    setState(() => _boards = l);
  }

  Future<void> _open(String id, String name) async {
    await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => CanvasPage(boardId: id, boardName: name)));
    _load();
  }

  Future<String?> _askName(String initial) async {
    final c = TextEditingController(text: initial);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('画布名字'),
        content: TextField(
          controller: c,
          autofocus: true,
          decoration: const InputDecoration(hintText: '比如：新视频选题'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('取消')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('保存')),
        ],
      ),
    );
    if (ok != true) return null;
    final t = c.text.trim();
    return t.isEmpty ? null : t;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: const Text('主题画布'),
        actions: [
          IconButton(
            tooltip: '新建画布',
            onPressed: () async {
              final n = await _askName('');
              if (n == null) return;
              CanvasService.createBoard(n);
              _load();
              if (!mounted) return;
              ScaffoldMessenger.of(context)
                  .showSnackBar(const SnackBar(content: Text('画布已创建')));
            },
            icon: const Icon(Icons.add, size: 22, color: Zc.text),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
        children: [
          const Text('把项目/工作台里的主题、观点、素材放到画布上，拖一拖、融一融，形成新想法。',
              style: TextStyle(fontSize: 12, color: Zc.text2)),
          const SizedBox(height: 14),
          ..._boards.map((b) {
            final id = '${b['id']}';
            return ZcCard(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: Row(
                children: [
                  Expanded(
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 6),
                      leading: const Icon(Icons.dashboard_customize_outlined,
                          color: Zc.accent),
                      title: Text('${b['name']}',
                          style: const TextStyle(fontSize: 14)),
                      subtitle: Text('${b['description'] ?? ''}',
                          style: const TextStyle(fontSize: 11, color: Zc.text2)),
                      trailing: const Icon(Icons.chevron_right, color: Zc.text3),
                      onTap: () => _open(id, '${b['name']}'),
                    ),
                  ),
                  if (id != 'board_default')
                    IconButton(
                      tooltip: '删除画布',
                      onPressed: () async {
                        final ok = await showDialog<bool>(
                          context: context,
                          builder: (ctx) => AlertDialog(
                            title: const Text('删除画布'),
                            content: Text('确定删除「${b['name']}」？节点会一起删除。'),
                            actions: [
                              TextButton(
                                  onPressed: () =>
                                      Navigator.pop(ctx, false),
                                  child: const Text('取消')),
                              FilledButton(
                                  onPressed: () =>
                                      Navigator.pop(ctx, true),
                                  child: const Text('删除')),
                            ],
                          ),
                        );
                        if (ok == true) {
                          CanvasService.deleteBoard(id);
                          _load();
                        }
                      },
                      icon: const Icon(Icons.delete_outline,
                          size: 18, color: Zc.text3),
                    ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }
}
