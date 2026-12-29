import 'dart:convert';
import 'dart:io';

import 'package:html/parser.dart' as html_parser;
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:http/http.dart' as http;

import '../db/zy_db.dart';
import '../pdf/pdf_service.dart';
import '../platform/platform_bridge.dart';
import '../rule/rule_engine.dart';

/// 把原生队列（分享 / 通知）同步进收件箱，并跑规则
class CaptureService {
  CaptureService._();

  static Future<void> syncPending() async {
    final shares = await PlatformBridge.pendingShares();
    if (shares.isNotEmpty) {
      await PlatformBridge.clearPendingShares();
      for (final s in shares) {
        await captureShareText(s);
      }
    }
    final files = await PlatformBridge.pendingSharedFiles();
    if (files.isNotEmpty) {
      await PlatformBridge.clearPendingSharedFiles();
      for (final f in files) {
        await _captureSharedFile(f);
      }
    }
    final notifs = await PlatformBridge.pendingNotifications();
    if (notifs.isNotEmpty) {
      await PlatformBridge.clearPendingNotifications();
      for (final n in notifs) {
        final title = (n['title'] ?? '').trim();
        final text = (n['text'] ?? '').trim();
        if (title.isEmpty && text.isEmpty) continue;
        final body = [title, text].where((e) => e.isNotEmpty).join('：');
        final app = (n['app'] ?? '').trim();
        final id = await ZyDb.instance.captureText(
          body,
          source: 'notification',
          title: app.isEmpty ? '通知' : '通知 · $app',
        );
        if (id != null) await RuleEngine.processEvent(id);
      }
    }
    try {
      final pending = ZyDb.instance.newEventIds();
      for (final id in pending) {
        try {
          await RuleEngine.processEvent(id);
        } catch (_) {}
      }
    } catch (_) {}
  }

  /// 分享进来的图片 / PDF：图片 OCR、PDF 抽正文，失败也留一条事件
  static Future<void> _captureSharedFile(Map<String, String> f) async {
    final path = (f['path'] ?? '').trim();
    final rawName = (f['name'] ?? '').trim();
    final name = rawName.isEmpty ? '分享文件' : rawName;
    final mime = (f['mime'] ?? '').toLowerCase();
    if (path.isEmpty) return;
    try {
      if (!File(path).existsSync()) return;
    } catch (_) {
      return;
    }
    if (mime.contains('pdf') || path.toLowerCase().endsWith('.pdf')) {
      String? body;
      try {
        body = await PdfService.extractText(path);
      } catch (_) {
        body = null;
      }
      if (body != null && body.trim().isNotEmpty) {
        final id = await ZyDb.instance
            .captureText(body.trim(), source: 'pdf', title: 'PDF 分享：$name');
        if (id != null) await RuleEngine.processEvent(id);
      } else {
        await ZyDb.instance.captureText(
          '收到 PDF：$name（没能提取到正文，可能是扫描件）',
          source: 'pdf',
          title: 'PDF 分享',
        );
      }
      return;
    }
    try {
      final recognizer = TextRecognizer(script: TextRecognitionScript.chinese);
      final input = InputImage.fromFilePath(path);
      final res = await recognizer.processImage(input);
      await recognizer.close();
      final text = res.text.trim();
      if (text.isNotEmpty) {
        final id = await ZyDb.instance
            .captureText(text, source: 'share', title: '图片分享：$name');
        if (id != null) await RuleEngine.processEvent(id);
      } else {
        await ZyDb.instance.captureText('收到图片：$name（没有识别到文字）',
            source: 'share', title: '图片分享');
      }
    } catch (_) {
      try {
        await ZyDb.instance.captureText('收到分享文件：$name',
            source: 'share', title: '分享文件');
      } catch (_) {}
    }
  }

  /// 分享进来的文本：若是链接则抓取正文（网页剪藏）
  static Future<void> captureShareText(String raw) async {
    final t = raw.trim();
    if (t.isEmpty) return;
    final m = RegExp(r'https?://\S+').firstMatch(t);
    var text = t;
    var source = 'share';
    var title = '分享';
    if (m != null) {
      final clip = await _webClip(m.group(0)!);
      if (clip != null) {
        text = clip;
        source = 'webclip';
        title = '网页剪藏';
      }
    }
    final id = await ZyDb.instance.captureText(text, source: source, title: title);
    if (id != null) await RuleEngine.processEvent(id);
  }

  static Future<String?> _webClip(String url) async {
    try {
      final resp = await http
          .get(Uri.parse(url), headers: {'User-Agent': 'Mozilla/5.0 ZhiYi'})
          .timeout(const Duration(seconds: 12));
      if (resp.statusCode < 200 || resp.statusCode >= 300) return null;
      final doc = html_parser.parse(utf8.decode(resp.bodyBytes, allowMalformed: true));
      for (final tag in ['script', 'style', 'noscript']) {
        for (final e in doc.querySelectorAll(tag)) {
          e.remove();
        }
      }
      final title = doc.querySelector('title')?.text.trim() ?? '';
      final root =
          doc.querySelector('article') ?? doc.querySelector('main') ?? doc.body;
      var body = (root?.text ?? '').replaceAll(RegExp(r'\s+'), ' ').trim();
      if (body.length < 30) return null;
      if (body.length > 6000) body = body.substring(0, 6000);
      return (title.isEmpty ? '' : '【$title】\n') + body;
    } catch (_) {
      return null;
    }
  }
}
