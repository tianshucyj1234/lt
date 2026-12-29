import 'package:flutter/material.dart';

import '../../core/repo/repo_service.dart';
import '../../core/theme/zc.dart';
import '../../widgets/zc_widgets.dart';

class ReposPage extends StatefulWidget {
  const ReposPage({super.key});

  @override
  State<ReposPage> createState() => _ReposPageState();
}

class _ReposPageState extends State<ReposPage> {
  Future<String?> _askName(String title, String initial) async {
    final c = TextEditingController(text: initial);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: c,
          autofocus: true,
          decoration: const InputDecoration(hintText: '仓库名字'),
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
    final svc = RepoService.instance;
    return ListenableBuilder(
      listenable: svc,
      builder: (context, _) {
        return Scaffold(
          backgroundColor: Colors.transparent,
          appBar: AppBar(
            title: const Text('仓库与存储'),
            actions: [
              IconButton(
                tooltip: '新建仓库',
                onPressed: () async {
                  final n = await _askName('新建仓库', '');
                  if (n == null) return;
                  await svc.create(n);
                },
                icon: const Icon(Icons.add, size: 22, color: Zc.text),
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
            children: [
              const Text('每个仓库独立数据库；切换时重新挂载并显示重建进度（当前：内部存储）',
                  style: TextStyle(fontSize: 12, color: Zc.text2)),
              const SizedBox(height: 6),
              const Text('SAF 外置目录与云同步在下一批接入；请勿把应用私有目录当网盘同步。',
                  style: TextStyle(fontSize: 11, color: Zc.text3)),
              const SizedBox(height: 14),
              ...svc.repos.map((r) {
                final id = r['id']!;
                final active = id == svc.activeId;
                return ZcCard(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.symmetric(
                      horizontal: 14, vertical: 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: InkWell(
                          onTap: active
                              ? null
                              : () async {
                                  await svc.switchTo(id);
                                },
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Text(r['name'] ?? '',
                                      style: const TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w600)),
                                  const SizedBox(width: 8),
                                  if (active) ZcPill('当前', color: Zc.ok),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(active ? '点击其他仓库切换' : '点击切换到这个仓库',
                                  style: const TextStyle(
                                      fontSize: 11, color: Zc.text3)),
                            ],
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: '重命名',
                        onPressed: () async {
                          final n = await _askName('重命名仓库', r['name'] ?? '');
                          if (n == null) return;
                          await svc.rename(id, n);
                        },
                        icon: const Icon(Icons.edit_outlined,
                            size: 18, color: Zc.text2),
                      ),
                      if (id != 'default' && !active)
                        IconButton(
                          tooltip: '删除仓库',
                          onPressed: () async {
                            final ok = await showDialog<bool>(
                              context: context,
                              builder: (ctx) => AlertDialog(
                                title: const Text('删除仓库'),
                                content: Text(
                                    '确定删除「${r['name']}」？该仓库的数据库文件会被删除，不可恢复。'),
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
                            if (ok == true) await svc.remove(id);
                          },
                          icon: const Icon(Icons.delete_outline,
                              size: 18, color: Zc.danger),
                        ),
                    ],
                  ),
                );
              }),
            ],
          ),
        );
      },
    );
  }
}
