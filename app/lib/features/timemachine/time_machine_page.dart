import 'dart:io';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/backup/backup_service.dart';
import '../../core/repo/repo_service.dart';
import '../../core/theme/zc.dart';
import '../../core/undo/undo_service.dart';
import '../../widgets/zc_widgets.dart';

/// 时间机器：操作级多步撤销 + 备份快照回滚
class TimeMachinePage extends StatefulWidget {
  const TimeMachinePage({super.key});
  @override
  State<TimeMachinePage> createState() => _TimeMachinePageState();
}

class _TimeMachinePageState extends State<TimeMachinePage> {
  List<File> _files = const [];

  @override
  void initState() {
    super.initState();
    _load();
    UndoService.instance.load();
  }

  Future<void> _undo() async {
    final desc = await UndoService.instance.undo();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(desc == null
            ? '撤销失败：没有可撤销的操作或数据已变化'
            : '已撤销：$desc')));
  }

  Future<void> _load() async {
    try {
      final l = await BackupService.listBackups();
      if (!mounted) return;
      setState(() => _files = l);
    } catch (_) {}
  }

  Future<void> _rollback(File f) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('恢复到这个时刻？'),
        content: Text(
            '会把当前仓库核心数据回滚到 ${DateFormat('MM-dd HH:mm').format(f.lastModifiedSync())} 的快照。\n不可撤销。'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('取消')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('回滚')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      var raw = await f.readAsString();
      if (BackupService.isEncrypted(raw)) {
        if (!mounted) return;
        final c = TextEditingController();
        final go = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('输入解密口令'),
            content: TextField(
                controller: c,
                obscureText: true,
                decoration: const InputDecoration(hintText: '备份口令')),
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
        if (go != true || c.text.isEmpty) return;
        raw = await BackupService.decryptEncryptedJson(raw, c.text);
      }
      BackupService.preview(raw);
      await BackupService.importJsonString(raw);
      RepoService.instance.bump();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('回滚失败：备份格式不对或口令错误')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: const Text('时间机器'),
        actions: [
          IconButton(
            tooltip: '刷新',
            onPressed: _load,
            icon: const Icon(Icons.refresh, size: 20, color: Zc.text2),
          ),
        ],
      ),
      body: ListenableBuilder(
        listenable: UndoService.instance,
        builder: (context, _) {
          final ops = UndoService.instance.stack.reversed.toList();
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
            children: [
              Row(children: [
                const Expanded(
                  child: Text('操作撤销',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                ),
                TextButton(
                  onPressed: ops.isEmpty ? null : _undo,
                  child: const Text('撤销上一步',
                      style: TextStyle(fontSize: 12.5)),
                ),
              ]),
              const SizedBox(height: 4),
              const Text('支持多步撤销：记忆编辑/移入回收站/恢复、待办新增/编辑/完成/删除、标签/项目增删、规则新建/启停/画布修改。',
                  style: TextStyle(fontSize: 11.5, height: 1.6, color: Zc.text2)),
              const SizedBox(height: 10),
              if (ops.isEmpty)
                const ZcCard(
                  child: Text('还没有可撤销的操作。\n去记忆、待办、规则里做一次改动再回来。',
                      style: TextStyle(fontSize: 12, height: 1.6, color: Zc.text2)),
                )
              else
                ...ops.take(8).map((e) {
                  final ts = (e['ts'] as int?) ?? 0;
                  return ZcCard(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
                    child: Row(children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('${e['desc'] ?? ''}',
                                style: const TextStyle(
                                    fontSize: 12.5, fontWeight: FontWeight.w500)),
                            const SizedBox(height: 3),
                            Text(
                                DateFormat('MM-dd HH:mm:ss').format(
                                    DateTime.fromMillisecondsSinceEpoch(ts)),
                                style: const TextStyle(
                                    fontSize: 10.5, color: Zc.text3)),
                          ],
                        ),
                      ),
                    ]),
                  );
                }),
              if (ops.length > 8)
                Text('仅显示最近 8 步，实际保留 ${UndoService.instance.stack.length} 步',
                    style: const TextStyle(fontSize: 10.5, color: Zc.text3)),
              const SizedBox(height: 18),
              Row(children: [
                const Expanded(
                  child: Text('备份快照',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                ),
                Text('${_files.length} 个',
                    style: const TextStyle(fontSize: 11, color: Zc.text3)),
              ]),
              const SizedBox(height: 4),
              const Text('每个本机备份是一个恢复点；可多步回滚。',
                  style: TextStyle(fontSize: 11.5, color: Zc.text2)),
              const SizedBox(height: 10),
              if (_files.isEmpty)
                const ZcCard(
                  child: Text('还没有恢复点。\n在备份页开启自动备份，或手动导出备份后，这里会出现时间点。',
                      style: TextStyle(fontSize: 12, height: 1.6, color: Zc.text2)),
                )
              else
                ..._files.map((f) {
                  final stat = f.statSync();
                  final ts = stat.modified.millisecondsSinceEpoch;
                  return ZcCard(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                  DateFormat('yyyy-MM-dd HH:mm').format(
                                      DateTime.fromMillisecondsSinceEpoch(ts)),
                                  style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600)),
                              const SizedBox(height: 3),
                              Text(
                                  '${f.path.split('/').last} · ${(stat.size / 1024).toStringAsFixed(1)} KB',
                                  style: const TextStyle(
                                      fontSize: 10.5, color: Zc.text3)),
                            ],
                          ),
                        ),
                        TextButton(
                          onPressed: () => _rollback(f),
                          child: const Text('回滚',
                              style: TextStyle(fontSize: 12.5)),
                        ),
                      ],
                    ),
                  );
                }),
            ],
          );
        },
      ),
    );
  }
}
