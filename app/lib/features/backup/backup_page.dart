import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/backup/backup_service.dart';
import '../../core/platform/platform_bridge.dart';
import '../../core/settings/app_settings.dart';
import '../../core/sync/webdav_service.dart';
import '../../core/repo/repo_service.dart';
import '../../core/theme/zc.dart';
import '../../widgets/zc_widgets.dart';

class BackupPage extends StatefulWidget {
  const BackupPage({super.key});

  @override
  State<BackupPage> createState() => _BackupPageState();
}

class _BackupPageState extends State<BackupPage> {
  List<File> _files = const [];
  Map<String, String>? _saf;
  Map<String, String>? _webdav;
  bool _autoBackup = false;
  bool _autoWebdav = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
    _loadSaf();
    _loadWebdav();
    _loadAuto();
  }

  Future<void> _loadAuto() async {
    final w = await WebDavService.autoEnabled();
    if (!mounted) return;
    setState(() {
      _autoBackup = AppSettings.instance.autoBackup;
      _autoWebdav = w;
    });
  }

  Future<String?> _askPass(String title) async {
    final c = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title, style: const TextStyle(fontSize: 15)),
        content: TextField(
          controller: c,
          obscureText: true,
          autofocus: true,
          decoration: const InputDecoration(hintText: '口令（至少 4 位）'),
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
    final pass = c.text;
    if (pass.length < 4) return null;
    return pass;
  }

  Future<void> _exportEncrypted() async {
    final pass = await _askPass('加密导出（记住口令）');
    if (pass == null) return;
    try {
      final content = await BackupService.exportEncryptedJson(pass);
      final name = 'zhiyi-backup-enc-${DateTime.now().millisecondsSinceEpoch}.json';
      final f = await BackupService.saveLocal(name, content);
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('已加密导出：${f.path}')));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('加密导出没成功')));
    }
  }

  Future<void> _importRaw(String raw) async {
    if (BackupService.isEncrypted(raw)) {
      final pass = await _askPass('输入解密口令');
      if (pass == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('没有输入口令或口令太短')));
        }
        return;
      }
      await BackupService.importEncryptedJson(raw, pass);
    } else {
      await BackupService.importJsonString(raw);
    }
  }

  Future<void> _loadWebdav() async {
    final c = await WebDavService.config();
    if (!mounted) return;
    setState(() => _webdav = c);
  }

  Future<void> _configWebdav() async {
    final c = _webdav ?? {'url': '', 'user': '', 'pass': ''};
    final url = TextEditingController(text: c['url']);
    final user = TextEditingController(text: c['user']);
    final pass = TextEditingController(text: c['pass']);
    final enc = TextEditingController(text: await WebDavService.encPass());
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('WebDAV 配置'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: url,
                  decoration: const InputDecoration(
                      hintText: '地址，如 https://dav.example.com/zhiyi')),
              const SizedBox(height: 10),
              TextField(controller: user,
                  decoration: const InputDecoration(hintText: '用户名')),
              const SizedBox(height: 10),
              TextField(controller: pass,
                  obscureText: true,
                  decoration: const InputDecoration(hintText: '密码（仅存本机）')),
              const SizedBox(height: 10),
              TextField(controller: enc,
                  obscureText: true,
                  decoration: const InputDecoration(
                      hintText: '备份加密口令（留空 = 不加密上传）')),
            ],
          ),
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
    if (ok != true) return;
    await WebDavService.save(
        url: url.text, user: user.text, pass: pass.text, encPass: enc.text);
    _loadWebdav();
  }

  Future<String> _webdavContent() async {
    final ep = await WebDavService.encPass();
    return ep.isEmpty
        ? BackupService.exportJsonString()
        : BackupService.exportEncryptedJson(ep);
  }

  Future<void> _webdavUpload() async {
    try {
      var content = await _webdavContent();
      var r = await WebDavService.upload(content);
      if (!r.ok && r.data == 'conflict') {
        if (!mounted) return;
        final choice = await showDialog<String>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('云端备份更新'),
            content: const Text(
                '云端有比上次同步更新的备份。可以合并（保留双方数据）或用本地覆盖云端。'),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(ctx, null),
                  child: const Text('取消')),
              TextButton(
                  onPressed: () => Navigator.pop(ctx, 'merge'),
                  child: const Text('合并后上传')),
              FilledButton(
                  onPressed: () => Navigator.pop(ctx, 'overwrite'),
                  child: const Text('覆盖上传')),
            ],
          ),
        );
        if (choice == 'overwrite') {
          r = await WebDavService.upload(content, force: true);
        } else if (choice == 'merge') {
          final remote = await WebDavService.download();
          if (!remote.ok || remote.data == null) {
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                  content: Text(remote.error ?? '下载云端备份失败')));
            }
            return;
          }
          var remoteRaw = remote.data!;
          if (BackupService.isEncrypted(remoteRaw)) {
            final ep = await WebDavService.encPass();
            if (ep.isEmpty) {
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                    content: Text('云端是加密备份，请先在 WebDAV 配置里保存加密口令')));
              }
              return;
            }
            remoteRaw = await BackupService.decryptEncryptedJson(remoteRaw, ep);
          }
          await BackupService.mergeJsonString(remoteRaw);
          content = await _webdavContent();
          r = await WebDavService.upload(content, force: true);
        } else {
          return;
        }
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(r.ok ? '已上传到云端' : (r.error ?? '上传失败'))));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('上传没成功')));
    }
  }

  Future<void> _webdavRestore() async {
    final r = await WebDavService.download();
    if (r.ok && r.data != null) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('从云端恢复'),
          content: const Text('用云端的备份覆盖当前仓库核心数据？不可撤销。'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('取消')),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('覆盖恢复')),
          ],
        ),
      );
      if (ok != true) return;
      try {
        await _importRaw(r.data!);
        RepoService.instance.bump();
      } catch (_) {
        if (!mounted) return;
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('云端备份格式不对')));
      }
    } else {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(r.error ?? '下载失败')));
    }
  }

  Future<void> _safRestore() async {
    final r = await PlatformBridge.pickTextFile();
    if (r == null || (r['content'] ?? '').isEmpty) return;
    if (!mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('从外部文件恢复'),
        content: Text('用「${r['name']}」覆盖当前仓库核心数据？不可撤销。'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('取消')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('覆盖恢复')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await _importRaw(r['content']!);
      RepoService.instance.bump();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('这个文件不是知忆备份')));
    }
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
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(s == null ? '没有选择文件夹' : '已选择外部文件夹：${s['name']}')));
  }

  Future<void> _exportToSaf() async {
    if (_saf == null) return;
    try {
      final str = await BackupService.exportJsonString();
      final name = 'zhiyi-backup-${DateTime.now().millisecondsSinceEpoch}.json';
      final uri = await PlatformBridge.writeTextToSaf(name, str);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(uri == null ? '写入外部文件夹失败（检查授权）' : '已写入外部文件夹：$name')));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('导出到外部文件夹没成功')));
    }
  }

  Future<void> _load() async {
    try {
      final l = await BackupService.listBackups();
      if (!mounted) return;
      setState(() => _files = l);
    } catch (_) {
      if (mounted) setState(() => _files = const []);
    }
  }

  Future<void> _export() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final f = await BackupService.export();
      await _load();
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('已导出：${f.path}')));
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('导出没成功，稍后再试')));
    }
  }

  Future<void> _import() async {
    final res = await FilePicker.platform.pickFiles(
        type: FileType.custom, allowedExtensions: ['json']);
    final path = res?.files.single.path;
    if (path == null) return;
    await _restore(File(path));
  }

  Future<void> _drill(File f) async {
    try {
      var raw = await f.readAsString();
      if (BackupService.isEncrypted(raw)) {
        final pass = await _askPass('输入解密口令（恢复演练）');
        if (pass == null) return;
        raw = await BackupService.decryptEncryptedJson(raw, pass);
      }
      final p = BackupService.preview(raw);
      final counts = (p['tables'] as Map).entries
          .map((e) => '${e.key}: ${e.value}')
          .join('\n');
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('恢复演练结果（未写库）'),
          content: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('备份结构有效，可恢复。表行数：',
                    style: TextStyle(fontSize: 12.5)),
                const SizedBox(height: 8),
                SelectableText(counts,
                    style: const TextStyle(fontSize: 11.5, height: 1.6)),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('关闭')),
          ],
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('演练失败：备份格式不对或口令错误')));
    }
  }

  Future<void> _restore(File f) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('恢复备份'),
        content: Text(
            '用这个备份覆盖当前仓库的核心数据？\n${f.path.split('/').last}\n\n现有数据会被替换，操作不可撤销。'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('取消')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('覆盖恢复')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await _importRaw(await f.readAsString());
      RepoService.instance.bump();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('恢复没成功，备份可能不完整')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: const Text('备份与恢复'),
        actions: [
          IconButton(
            tooltip: '导入备份文件',
            onPressed: _import,
            icon: const Icon(Icons.file_open_outlined, size: 20, color: Zc.text2),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
            child: ZcCard(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Column(
                children: [
                  SwitchListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 10),
                    title: const Text('每日自动备份（打开应用时）',
                        style: TextStyle(fontSize: 13.5)),
                    subtitle: const Text('24 小时内只备一次；保存到本机 zhiyi_backups/',
                        style: TextStyle(fontSize: 10.5, color: Zc.text2)),
                    value: _autoBackup,
                    onChanged: (v) async {
                      await AppSettings.instance.setAutoBackup(v);
                      _loadAuto();
                    },
                  ),
                  const Divider(color: Zc.line, height: 1),
                  SwitchListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 10),
                    title: const Text('每日自动上传到 WebDAV（打开应用时）',
                        style: TextStyle(fontSize: 13.5)),
                    subtitle: const Text('云端有更新时自动跳过，不覆盖',
                        style: TextStyle(fontSize: 10.5, color: Zc.text2)),
                    value: _autoWebdav,
                    onChanged: (v) async {
                      await WebDavService.setAuto(v);
                      _loadAuto();
                    },
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 4),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
            child: ZcCard(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    const Expanded(
                      child: Text('云同步（WebDAV）',
                          style: TextStyle(
                              fontSize: 13.5, fontWeight: FontWeight.w600)),
                    ),
                    ZcPill((_webdav?['url'] ?? '').isEmpty ? '未配置' : '已配置',
                        color: (_webdav?['url'] ?? '').isEmpty ? Zc.text3 : Zc.ok),
                  ]),
                  const SizedBox(height: 4),
                  Text(
                      (_webdav?['url'] ?? '').isEmpty
                          ? '可选：手动把备份上传到你自己的 WebDAV / 网盘'
                          : _webdav!['url']!,
                      style: const TextStyle(fontSize: 11, color: Zc.text2),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 8),
                  Wrap(spacing: 10, runSpacing: 8, children: [
                    OutlinedButton(
                      onPressed: _configWebdav,
                      child: const Text('配置 WebDAV',
                          style: TextStyle(fontSize: 12)),
                    ),
                    OutlinedButton(
                      onPressed: (_webdav?['url'] ?? '').isEmpty
                          ? null
                          : _webdavUpload,
                      child: const Text('上传备份到云端',
                          style: TextStyle(fontSize: 12)),
                    ),
                    OutlinedButton(
                      onPressed: (_webdav?['url'] ?? '').isEmpty
                          ? null
                          : _webdavRestore,
                      child: const Text('从云端恢复',
                          style: TextStyle(fontSize: 12)),
                    ),
                  ]),
                ],
              ),
            ),
          ),
          const SizedBox(height: 4),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
            child: ZcCard(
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
                  Text(
                      _saf == null
                          ? '可选：把备份写到你选的文件夹（不占用应用目录）'
                          : '${_saf!['name']}',
                      style: const TextStyle(fontSize: 11, color: Zc.text2)),
                  const SizedBox(height: 8),
                  Wrap(spacing: 10, runSpacing: 8, children: [
                    OutlinedButton(
                      onPressed: _pickSaf,
                      child: const Text('选择文件夹',
                          style: TextStyle(fontSize: 12)),
                    ),
                    OutlinedButton(
                      onPressed: _saf == null ? null : _exportToSaf,
                      child: const Text('导出到外部文件夹',
                          style: TextStyle(fontSize: 12)),
                    ),
                    OutlinedButton(
                      onPressed: _safRestore,
                      child: const Text('从外部文件恢复',
                          style: TextStyle(fontSize: 12)),
                    ),
                  ]),
                ],
              ),
            ),
          ),
          const SizedBox(height: 4),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _busy ? null : _export,
                    icon: const Icon(Icons.archive_outlined, size: 18),
                    label: Text(_busy ? '导出中…' : '导出备份（JSON）'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _import,
                    icon: const Icon(Icons.upload_file_outlined, size: 18),
                    label: const Text('从文件恢复'),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
            child: Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                onPressed: _exportEncrypted,
                icon: const Icon(Icons.lock_outline, size: 16),
                label: const Text('加密导出（口令）', style: TextStyle(fontSize: 12)),
              ),
            ),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 20),
            child: Text('备份包含事件/记忆/规则/待办/插件与模型配置；不含 API Key（Key 只在本机 Keystore）。',
                style: TextStyle(fontSize: 11, color: Zc.text3)),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: _files.isEmpty
                ? const ZcEmptyState(
                    icon: Icons.inventory_2_outlined,
                    title: '还没有备份',
                    hint: '点「导出备份」生成一个 JSON 文件\n文件位置在应用外部文件目录的 zhiyi_backups/',
                  )
                : ListView(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 100),
                    children: [
                      ZcSectionTitle('本机备份', trailing: '${_files.length} 个'),
                      ..._files.map((f) {
                        final stat = f.statSync();
                        final ts =
                            stat.modified.millisecondsSinceEpoch;
                        return ZcCard(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 10),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                  children: [
                                    Text(f.path.split('/').last,
                                        style: const TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w600)),
                                    const SizedBox(height: 4),
                                    Text(
                                      '${DateFormat('MM-dd HH:mm').format(DateTime.fromMillisecondsSinceEpoch(ts))}'
                                      ' · ${(stat.size / 1024).toStringAsFixed(1)} KB',
                                      style: const TextStyle(
                                          fontSize: 11, color: Zc.text3),
                                    ),
                                  ],
                                ),
                              ),
                              TextButton(
                                onPressed: () => _drill(f),
                                child: const Text('演练',
                                    style: TextStyle(fontSize: 12.5)),
                              ),
                              TextButton(
                                onPressed: () => _restore(f),
                                child: const Text('恢复',
                                    style: TextStyle(fontSize: 12.5)),
                              ),
                            ],
                          ),
                        );
                      }),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}
