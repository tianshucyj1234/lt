import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import '../../core/capture/capture_service.dart';
import '../../core/pdf/pdf_service.dart';
import '../../core/platform/platform_bridge.dart';
import '../capture/voice_capture_sheet.dart';

import '../../core/db/zy_db.dart';
import '../../core/rule/rule_engine.dart';
import '../chat/chat_page.dart';
import '../search/command_palette_page.dart';
import '../../core/theme/zc.dart';
import '../../widgets/zc_widgets.dart';

class InboxPage extends StatefulWidget {
  const InboxPage({super.key});

  @override
  State<InboxPage> createState() => _InboxPageState();
}

class _InboxPageState extends State<InboxPage>
    with WidgetsBindingObserver {
  List<Map<String, Object?>> _cards = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _syncThenLoad();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _syncThenLoad();
  }

  Future<void> _syncThenLoad() async {
    try {
      await CaptureService.syncPending();
    } catch (_) {}
    await _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final list = ZyDb.instance.inboxCards();
    if (!mounted) return;
    setState(() {
      _cards = list;
      _loading = false;
    });
  }

  Future<void> _capture() async {
    final ctrl = TextEditingController();
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Zc.bg1,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return Padding(
          padding: EdgeInsets.fromLTRB(
              20, 18, 20, 20 + MediaQuery.of(ctx).viewInsets.bottom),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                const Expanded(
                  child: Text('记一条',
                      style: TextStyle(
                          fontSize: 17, fontWeight: FontWeight.w600)),
                ),
                IconButton(
                  tooltip: '关闭',
                  onPressed: () => Navigator.pop(ctx, false),
                  icon: const Icon(Icons.close, size: 20, color: Zc.text2),
                  visualDensity: VisualDensity.compact,
                  constraints:
                      const BoxConstraints.tightFor(width: 34, height: 34),
                  padding: EdgeInsets.zero,
                ),
              ]),
              const SizedBox(height: 2),
              const Text('先丢进来，处理交给规则与 AI',
                  style: TextStyle(fontSize: 12, color: Zc.text2)),
              const SizedBox(height: 14),
              TextField(
                controller: ctrl,
                maxLines: 4,
                autofocus: true,
                style: const TextStyle(fontSize: 14, color: Zc.text),
                decoration: InputDecoration(
                  hintText: '想到什么、看到什么，先记下来…',
                  hintStyle: const TextStyle(color: Zc.text3),
                  filled: true,
                  fillColor: Zc.inputFill,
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
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: FilledButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('保存到收件箱'),
                ),
              ),
            ],
          ),
        );
      },
    );
    if (ok != true) return;
    final text = ctrl.text.trim();
    if (text.isEmpty) return;
    try {
      final evtId = await ZyDb.instance.captureText(text);
      if (evtId != null) {
        await RuleEngine.processEvent(evtId);
      }
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('已收进收件箱')));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('没保存成功，稍后再试')));
    }
  }

  Future<void> _voice() async {
    final text = await showVoiceCapture(context);
    if (text == null || text.trim().isEmpty) return;
    try {
      final id = await ZyDb.instance
          .captureText(text.trim(), source: 'voice', title: '语音速记');
      if (id != null) await RuleEngine.processEvent(id);
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('已记录语音')));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('语音保存没成功，稍后再试')));
    }
  }

  Future<void> _screenshot() async {
    try {
      final picker = ImagePicker();
      final img = await picker.pickImage(source: ImageSource.gallery);
      if (img == null) return;
      final recognizer =
          TextRecognizer(script: TextRecognitionScript.chinese);
      final result =
          await recognizer.processImage(InputImage.fromFilePath(img.path));
      await recognizer.close();
      final t = result.text.trim();
      if (t.isEmpty) {
        if (!mounted) return;
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('没识别出文字，换一张试试')));
        return;
      }
      final id = await ZyDb.instance
          .captureText(t, source: 'screenshot', title: '截图识别');
      if (id != null) await RuleEngine.processEvent(id);
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('已识别截图')));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('截图识别没成功，稍后再试')));
    }
  }

  Future<void> _floating() async {
    final st = await PlatformBridge.status();
    if (st['overlay'] != true) {
      await PlatformBridge.openOverlay();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('请先允许「显示在其他应用上层」，回来再点悬浮球')));
      return;
    }
    final ok = await PlatformBridge.startFloating();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(ok
            ? '悬浮球已开启（在别的应用里点它即可收录剪贴板）'
            : '悬浮球没开启，检查权限')));
  }

  Future<void> _notif() async {
    final st = await PlatformBridge.status();
    if (st['notificationListener'] == true) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('通知监听已开启')));
      return;
    }
    await PlatformBridge.openNotificationListener();
  }

  Future<void> _pdfClip() async {
    try {
      final res = await FilePicker.platform.pickFiles(
          type: FileType.custom, allowedExtensions: ['pdf']);
      final path = res?.files.single.path;
      if (path == null || path.isEmpty) return;
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('正在解析 PDF…')));
      final text = await PdfService.extractText(path);
      if (text.trim().isEmpty) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('PDF 里没找到可读文字（可能是扫描件）')));
        return;
      }
      final t = text.length > 6000 ? text.substring(0, 6000) : text;
      final id = await ZyDb.instance
          .captureText(t, source: 'pdf', title: 'PDF 剪藏');
      if (id != null) await RuleEngine.processEvent(id);
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('PDF 已剪藏')));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('PDF 解析没成功，稍后再试')));
    }
  }

  void _shareGuide() {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('分享到知忆'),
        content: const Text(
            '在别的应用里选中文字 → 分享 → 知忆，内容会直接进入收件箱。\n\n若列表里没有「知忆」，先打开一次本应用再试。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('知道了'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: const Text('收件箱'),
        actions: [
          IconButton(
            tooltip: '问一句（可溯源）',
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => const ChatPage())),
            icon: const Icon(Icons.forum_outlined, size: 20, color: Zc.text2),
          ),
          IconButton(
            tooltip: '搜索 / 命令',
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => const CommandPalettePage())),
            icon: const Icon(Icons.search, size: 20, color: Zc.text2),
          ),
          IconButton(
            tooltip: '刷新',
            onPressed: _syncThenLoad,
            icon: const Icon(Icons.refresh, size: 20, color: Zc.text2),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _syncThenLoad,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 100),
          children: [
            const Text('先收后理 · 极低摩擦捕获',
                style: TextStyle(fontSize: 12, color: Zc.text2)),
            const SizedBox(height: 16),
            ZcCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const ZcSectionTitle('快速捕获'),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      FilledButton.icon(
                        onPressed: _capture,
                        icon: const Icon(Icons.add, size: 18),
                        label: const Text('记一条'),
                      ),
                      _ghost('分享', Icons.ios_share_outlined, _shareGuide),
                      _ghost('悬浮球', Icons.bubble_chart_outlined, _floating),
                      _ghost('通知监听', Icons.notifications_none, _notif),
                      _ghost('语音', Icons.mic_none_outlined, _voice),
                      _ghost('截图', Icons.image_search_outlined, _screenshot),
                      _ghost('PDF', Icons.picture_as_pdf_outlined, _pdfClip),
                    ],
                  ),
                  const SizedBox(height: 10),
                  const Text('分享 / 悬浮球 / 通知监听 / 语音 / 截图 需系统授权；首次使用会引导开启',
                      style: TextStyle(fontSize: 11, color: Zc.text3)),
                ],
              ),
            ),
            const SizedBox(height: 18),
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 30),
                child: Center(
                  child: SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
              )
            else if (_cards.isEmpty)
              const ZcEmptyState(
                icon: Icons.inbox_outlined,
                title: '收件箱还是空的',
                hint: '点「记一条」丢点东西进来\n以后可以用分享、悬浮球、通知监听、语音一键丢入',
              )
            else ...[
              ZcSectionTitle('收件箱', trailing: '${_cards.length} 条'),
              ..._cards.map(_card),
            ],
          ],
        ),
      ),
    );
  }

  Widget _ghost(String label, IconData icon, VoidCallback onTap) {
    return OutlinedButton.icon(
      onPressed: onTap,
      style: OutlinedButton.styleFrom(
        foregroundColor: Zc.text2,
        side: const BorderSide(color: Zc.lineHi),
      ),
      icon: Icon(icon, size: 18),
      label: Text(label),
    );
  }

  Widget _card(Map<String, Object?> c) {
    final state = '${c['state']}';
    final stateLabel = state == 'needs_review'
        ? '需要我看一眼'
        : state == 'processed'
            ? '已整理'
            : '待处理';
    final stateColor = state == 'needs_review'
        ? Zc.warn
        : state == 'processed'
            ? Zc.ok
            : Zc.accent;
    final body = '${c['original_text'] ?? ''}';
    final source = _sourceLabel('${c['source']}');
    final ts = c['created_ts'] as int?;
    final reason = c['reason_code'] == null ? '' : '原因：${c['reason_code']}';

    return ZcCard(
      margin: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ZcPill(source, color: Zc.cyan),
              const SizedBox(width: 8),
              ZcPill(stateLabel, color: stateColor),
              const Spacer(),
              Text(_fmt(ts),
                  style: const TextStyle(fontSize: 11, color: Zc.text3)),
            ],
          ),
          const SizedBox(height: 10),
          Text(body,
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                  fontSize: 14, height: 1.6, color: Zc.text)),
          if (reason.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(reason,
                style: const TextStyle(fontSize: 11, color: Zc.warn)),
          ],
          if ('${c['summary'] ?? ''}'.isNotEmpty) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                const Icon(Icons.check_circle_outline,
                    size: 14, color: Zc.ok),
                const SizedBox(width: 6),
                Expanded(
                  child: Text('${c['summary']}',
                      style: const TextStyle(
                          fontSize: 12, color: Zc.ok, height: 1.5)),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  String _sourceLabel(String s) {
    switch (s) {
      case 'notification':
        return '通知';
      case 'share':
        return '分享';
      case 'clipboard':
        return '剪贴板';
      case 'screenshot':
        return '截图';
      case 'voice':
        return '语音';
      case 'webclip':
        return '网页剪藏';
      case 'pdf':
        return 'PDF';
      case 'sms':
        return '短信';
      case 'manual':
        return '手动';
      default:
        return s.isEmpty ? '未知' : s;
    }
  }

  String _fmt(int? ms) {
    if (ms == null) return '';
    return DateFormat('MM-dd HH:mm')
        .format(DateTime.fromMillisecondsSinceEpoch(ms));
  }
}
