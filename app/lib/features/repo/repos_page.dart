import 'package:flutter/material.dart';

import '../../core/backup/backup_service.dart';
import '../../core/platform/platform_bridge.dart';
import '../../core/repo/repo_service.dart';
import '../../core/theme/zc.dart';
import '../../widgets/zc_widgets.dart';

class ReposPage extends StatefulWidget {
  const ReposPage({super.key});

  @override
  State<ReposPage> createState() => _ReposPageState();
}

class _ReposPageState extends State<ReposPage> {
  Map<String, String>? _saf;

  @override
  void initState() {
    super.initState();
    _loadSaf();
  }

  Future<void> _loadSaf() async {
    final s = await PlatformBridge.getSafFolder();
    if (!mounted) return;
    setState(() => _saf = s);
  }

  Future<void> _pickSaf() async {
    final s = await PlatformBridge.pickFolder();
    if (!mounted) return;
    setState(() => _saf = s);
    if (s == null) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('已选择外部文件夹：${s['name']}')));
  }

  Future<String?> _askPass() async {
    final c = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('仓库导出口令（可留空）'),
        content: TextField(
          controller: c,
          obscureText: true,
          autofocus: true,
          decoration: const InputDecoration(
              hintText: '留空 = 不加密；至少 4 位 = AES-GCM 加密'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('取消')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('继续')),
        ],
      ),
    );
    if (ok != true) return null;
    final pass = c.text;
    if (pass.isEmpty && c.text.isEmpty) return '';
    if (pass.length < 4) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('口令至少 4 位；不想加密就留空')));
      }
      return null;
    }
    return pass;
  }

  Future<String?> _askPassRequired() async {
    final c = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('输入仓库口令'),
        content: TextField(
          controller: c,
          obscureText: true,
          autofocus: true,
          decoration: const InputDecoration(hintText: '导出时设置的口令'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('取消')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('确定')),
        ],
      ),
    );
    if (ok != true) return null;
    final p = c.text;
    return p.isEmpty ? null : p;
  }

  Future<void> _exportRepo() async {
    if (_saf == null) {
      final s = await PlatformBridge.pickFolder();
      if (s == null || !mounted) return;
      setState(() => _saf = s);
    }
    final svc = RepoService.instance;
    final repo = svc.repos.firstWhere(
        (r) => r['id'] == svc.activeId,
        orElse: () => {'id': svc.activeId, 'name': '仓库'});
    final rawName = (repo['name'] ?? '仓库').replaceAll(
        RegExp(r'[^0-9A-Za-z\u4e00-\u9fa5_-]+'), '_');
    final name = 'zhiyi-repo-$rawName-${DateTime.now().millisecondsSinceEpoch}.json';
    final pass = await _askPass();
    if (pass == null) return;
    if (!mounted) return;
    try {
      final json = pass.isEmpty
          ? await BackupService.exportJsonString()
          : await BackupService.exportEncryptedJson(pass);
      final uri = await PlatformBridge.writeTextToSaf(name, json);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(uri == null
              ? '写入外部文件夹失败，检查授权'
              : '已导出当前仓库${pass.isEmpty ? '' : '（已加密）'}：$name')));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('仓库导出没成功')));
    }
  }

  Future<void> _importRepo() async {
    final f = await PlatformBridge.pickTextFile();
    if (f == null || (f['content'] ?? '').isEmpty) return;
    if (!mounted) return;
    final defaultName = (f['name'] ?? '导入的仓库')
        .replaceAll(RegExp(r'\.(json|txt)$'), '')
        .replaceAll('zhiyi-repo-', '');
    var pass = '';
    if (BackupService.isEncrypted(f['content']!)) {
      final p = await _askPassRequired();
      if (p == null) return;
      pass = p;
    }
    final name = await _askName('导入的仓库名称', defaultName);
    if (name == null) return;
    try {
      await RepoService.instance.importRepo(name, f['content']!,
          pass: pass.isEmpty ? null : pass);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(e is StateError ? e.message : '导入仓库失败')));
    }
  }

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
                tooltip: '从外部文件导入仓库',
                onPressed: _importRepo,
                icon: const Icon(Icons.file_open_outlined, size: 20, color: Zc.text2),
              ),
              IconButton(
                tooltip: '导出当前仓库到外部文件夹',
                onPressed: _exportRepo,
                icon: const Icon(Icons.save_alt_outlined, size: 20, color: Zc.text2),
              ),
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
              const Text('SAF 外部文件夹用于仓库 JSON 导出/导入；SQLite 数据库仍在应用私有目录（SQLite 不能直接寻址 SAF）。',
                  style: TextStyle(fontSize: 11, color: Zc.text3)),
              const SizedBox(height: 12),
              ZcCard(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      const Expanded(
                        child: Text('外部文件夹（SAF）',
                            style: TextStyle(
                                fontSize: 13.5, fontWeight: FontWeight.w600)),
                      ),
                      ZcPill(_saf == null ? '未选择' : '已选择',
                          color: _saf == null ? Zc.text3 : Zc.ok),
                    ]),
                    const SizedBox(height: 4),
                    Text(_saf == null ? '选一个文件夹，用来导出/导入仓库 JSON' : '${_saf!['name']}',
                        style: const TextStyle(fontSize: 11, color: Zc.text2)),
                    const SizedBox(height: 8),
                    Wrap(spacing: 10, runSpacing: 8, children: [
                      OutlinedButton(
                        onPressed: _pickSaf,
                        child: const Text('选择文件夹',
                            style: TextStyle(fontSize: 12)),
                      ),
                      OutlinedButton(
                        onPressed: _exportRepo,
                        child: const Text('导出当前仓库',
                            style: TextStyle(fontSize: 12)),
                      ),
                      OutlinedButton(
                        onPressed: _importRepo,
                        child: const Text('导入为新仓库',
                            style: TextStyle(fontSize: 12)),
                      ),
                    ]),
                  ],
                ),
              ),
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
