import 'dart:convert';
import 'dart:io';

import '../db/zy_db.dart';
import '../rule/rule_engine.dart';

/// 本地 Webhook：POST http://<手机IP>:8790/inbox  ←  {"text":"..."} 或纯文本
class WebhookService {
  WebhookService._();
  static final WebhookService instance = WebhookService._();

  HttpServer? _server;
  int port = 8790;

  bool get running => _server != null;

  Future<bool> start({int? port}) async {
    if (_server != null) return true;
    final p = port ?? this.port;
    try {
      final s = await HttpServer.bind(InternetAddress.anyIPv4, p);
      _server = s;
      this.port = p;
      s.listen(_handle);
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> stop() async {
    try {
      await _server?.close(force: true);
    } catch (_) {}
    _server = null;
  }

  Future<void> _handle(HttpRequest req) async {
    try {
      if (req.method == 'POST' && req.uri.path == '/inbox') {
        final body = await utf8.decoder.bind(req).join();
        var text = body.trim();
        if ((req.headers.contentType?.mimeType ?? '').contains('json')) {
          try {
            final m = jsonDecode(body);
            if (m is Map && m['text'] != null) text = '${m['text']}'.trim();
          } catch (_) {}
        }
        if (text.isNotEmpty) {
          final id = await ZyDb.instance
              .captureText(text, source: 'webhook', title: 'Webhook');
          if (id != null) await RuleEngine.processEvent(id);
        }
        req.response.statusCode = 200;
        req.response.headers.contentType = ContentType.json;
        req.response.write(jsonEncode({'ok': true}));
      } else {
        req.response.statusCode = 404;
        req.response.write('not found');
      }
      await req.response.close();
    } catch (_) {
      try {
        req.response.statusCode = 400;
        await req.response.close();
      } catch (_) {}
    }
  }

  Future<String> localAddress() async {
    try {
      for (final ni in await NetworkInterface.list(
          type: InternetAddressType.IPv4, includeLoopback: false)) {
        for (final a in ni.addresses) {
          if (!a.isLoopback) {
            return 'http://${a.address}:$port/inbox';
          }
        }
      }
    } catch (_) {}
    return 'http://手机IP:$port/inbox';
  }
}
