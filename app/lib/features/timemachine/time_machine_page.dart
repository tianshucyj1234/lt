import 'dart:io';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/backup/backup_service.dart';
import '../../core/repo/repo_service.dart';
import '../../core/theme/zc.dart';
import '../../widgets/zc_widgets.dart';

/// 时间机器：按备份快照做多步回滚（每个本机备份是一个恢复点）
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
      body: _files.isEmpty
          ? const ZcEmptyState(
              icon: Icons.history_toggle_off,
              title: '还没有恢复点',
              hint: '在备份页开启每日自动备份，或手动导出备份后\n这里会出现可回滚的时间点',
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
              children: [
                const Text('每个本机备份是一个恢复点；可多步回滚。',
                    style: TextStyle(fontSize: 12, color: Zc.text2)),
                const SizedBox(height: 14),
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
                              Text(DateFormat('yyyy-MM-dd HH:mm')
                                  .format(DateTime.fromMillisecondsSinceEpoch(ts)),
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
            ),
    );
  }
}
