import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../core/db/zy_db.dart';
import '../../core/rule/rule_engine.dart';
import '../../core/theme/zc.dart';
import '../../widgets/zc_widgets.dart';

/// 导入向导：Obsidian / Notion 导出 Markdown 后导入（文本）
class ImportPage extends StatefulWidget {
  const ImportPage({super.key});
  @override
  State<ImportPage> createState() => _ImportPageState();
}

class _ImportPageState extends State<ImportPage> {
  bool _busy = false;
  int _last = 0;

  Future<void> _pick() async {
    if (_busy) return;
    setState(() => _busy = true);
    var added = 0;
    try {
      final res = await FilePicker.platform.pickFiles(
          allowMultiple: true,
          type: FileType.custom,
          allowedExtensions: ['md', 'markdown', 'txt']);
      final files = res?.files ?? [];
      for (final f in files) {
        final path = f.path;
        if (path == null) continue;
        try {
          final text = await File(path).readAsString();
          if (text.trim().isEmpty) continue;
          final name = f.name.replaceAll(RegExp(r'\.(md|markdown|txt)$'), '');
          final id = await ZyDb.instance
              .captureText(text, source: 'file', title: '导入：$name');
          if (id != null) {
            await RuleEngine.processEvent(id);
            added++;
          }
        } catch (_) {}
      }
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _last = added;
      _busy = false;
    });
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('导入完成，新增 $added 条')));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(title: const Text('导入向导')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
        children: [
          const ZcSectionTitle('支持的方式'),
          const ZcCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Obsidian', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                SizedBox(height: 4),
                Text('直接选择整个库里的 .md 文件，或只选某个文件夹里的笔记。',
                    style: TextStyle(fontSize: 12, height: 1.6, color: Zc.text2)),
                SizedBox(height: 12),
                Text('Notion', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                SizedBox(height: 4),
                Text('在 Notion 里导出为 Markdown & CSV，解压后选择 .md 文件导入。',
                    style: TextStyle(fontSize: 12, height: 1.6, color: Zc.text2)),
                SizedBox(height: 12),
                Text('通用 Markdown / 纯文本', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                SizedBox(height: 4),
                Text('每个文件会变成收件箱里的一条「导入」事件，再按规则整理。',
                    style: TextStyle(fontSize: 12, height: 1.6, color: Zc.text2)),
              ],
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _busy ? null : _pick,
            icon: const Icon(Icons.file_open_outlined, size: 18),
            label: Text(_busy ? '正在导入…' : '选择 Markdown / 文本文件',
                style: const TextStyle(fontSize: 13)),
          ),
          if (_last > 0)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text('最近一次导入了 $_last 条',
                  style: const TextStyle(fontSize: 12, color: Zc.ok)),
            ),
          const SizedBox(height: 12),
          const Text('当前仅支持 Markdown / 纯文本文件；图片/PDF 会作为普通文件导入为事件（不会自动 OCR）。',
              style: TextStyle(fontSize: 11, color: Zc.text3)),
        ],
      ),
    );
  }
}
