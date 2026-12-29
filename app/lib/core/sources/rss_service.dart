import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xml/xml.dart';

import '../db/zy_db.dart';
import '../rule/rule_engine.dart';

/// RSS / Atom 订阅：抓最新条目 -> 收件箱 -> 规则
class RssService {
  RssService._();

  static Future<List<Map<String, String>>> feeds() async {
    try {
      final sp = await SharedPreferences.getInstance();
      final raw = sp.getString('zy_rss_feeds');
      if (raw == null) return const [];
      final l = jsonDecode(raw);
      if (l is List) {
        return l
            .whereType<Map>()
            .map((e) => {
                  'url': '${e['url'] ?? ''}',
                  'title': '${e['title'] ?? ''}',
                })
            .toList();
      }
    } catch (_) {}
    return const [];
  }

  static Future<void> addFeed(String url, {String title = ''}) async {
    final u = url.trim();
    if (u.isEmpty) return;
    final list = (await feeds()).toList();
    if (!list.any((e) => e['url'] == u)) {
      list.add({'url': u, 'title': title});
    }
    final sp = await SharedPreferences.getInstance();
    await sp.setString('zy_rss_feeds', jsonEncode(list));
  }

  static Future<void> removeFeed(String url) async {
    final list = (await feeds()).where((e) => e['url'] != url).toList();
    final sp = await SharedPreferences.getInstance();
    await sp.setString('zy_rss_feeds', jsonEncode(list));
  }

  static Future<void> _rename(String url, String title) async {
    final list = await feeds();
    for (final e in list) {
      if (e['url'] == url) e['title'] = title;
    }
    final sp = await SharedPreferences.getInstance();
    await sp.setString('zy_rss_feeds', jsonEncode(list));
  }

  static Future<Set<String>> _seen(String url) async {
    try {
      final sp = await SharedPreferences.getInstance();
      final raw = sp.getString('zy_rss_seen');
      if (raw == null) {
        await sp.setString('zy_rss_seen', '{}');
        return <String>{};
      }
      final m = jsonDecode(raw);
      if (m is Map && m[url] is List) {
        return (m[url] as List).map((e) => '$e').toSet();
      }
    } catch (_) {}
    return <String>{};
  }

  static Future<void> _saveSeen(String url, Set<String> seen) async {
    try {
      final sp = await SharedPreferences.getInstance();
      final raw = sp.getString('zy_rss_seen');
      Map<String, dynamic> m = {};
      if (raw != null) {
        final d = jsonDecode(raw);
        if (d is Map) m = Map<String, dynamic>.from(d);
      }
      final list = seen.toList();
      if (list.length > 300) list.removeRange(0, list.length - 300);
      m[url] = list;
      await sp.setString('zy_rss_seen', jsonEncode(m));
    } catch (_) {}
  }

  static String _strip(String s) =>
      s.replaceAll(RegExp(r'<[^>]+>'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();

  static Timer? _timer;

  /// 应用进程存活期间的定时抓取（每 3 小时；进程被杀后由下次打开续上）
  static void startScheduler({Duration interval = const Duration(hours: 3)}) {
    if (_timer != null) return;
    _timer = Timer.periodic(interval, (_) async {
      try {
        if ((await feeds()).isNotEmpty) await fetchAll();
      } catch (_) {}
    });
  }

  static Future<int> fetchAll() async {
    var total = 0;
    for (final f in await feeds()) {
      try {
        total += await fetchFeed(f['url']!, f['title'] ?? '');
      } catch (_) {}
    }
    return total;
  }

  static Future<int> fetchFeed(String url, String fallbackTitle) async {
    final resp = await http.get(Uri.parse(url),
        headers: {'User-Agent': 'Mozilla/5.0 ZhiYi'}).timeout(const Duration(seconds: 15));
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      throw StateError('订阅源打不开');
    }
    final doc = XmlDocument.parse(utf8.decode(resp.bodyBytes, allowMalformed: true));
    final items = doc.findAllElements('item').toList();
    final entries = items.isEmpty ? doc.findAllElements('entry').toList() : items;
    String feedTitle = fallbackTitle;
    final titles = doc.findAllElements('title').toList();
    if (titles.isNotEmpty && titles.first.innerText.trim().isNotEmpty) {
      feedTitle = titles.first.innerText.trim();
    }
    final seen = await _seen(url);
    var added = 0;
    for (final e in entries.take(20)) {
      final title = e.getElement('title')?.innerText.trim() ?? '';
      final linkEl = e.getElement('link');
      final link = linkEl == null
          ? ''
          : (linkEl.innerText.trim().isNotEmpty
              ? linkEl.innerText.trim()
              : (linkEl.getAttribute('href') ?? ''));
      final descEl = e.getElement('description') ??
          e.getElement('summary') ??
          e.getElement('content');
      final desc = _strip(descEl?.innerText ?? '');
      if (title.isEmpty) continue;
      final key = link.isNotEmpty ? link : title;
      if (seen.contains(key)) continue;
      seen.add(key);
      final text = '【$title】\n$desc${link.isEmpty ? '' : '\n$link'}';
      final id = await ZyDb.instance
          .captureText(text, source: 'rss', title: 'RSS：$feedTitle');
      if (id != null) {
        await RuleEngine.processEvent(id);
        added++;
      }
    }
    await _saveSeen(url, seen);
    if (fallbackTitle.isEmpty || fallbackTitle != feedTitle) {
      await _rename(url, feedTitle);
    }
    return added;
  }
}
