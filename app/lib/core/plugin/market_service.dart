import 'dart:convert';

import 'package:http/http.dart' as http;

class MarketPlugin {
  final String key;
  final String name;
  final String version;
  final String type;
  final String description;
  final String author;
  final List<String> permissions;
  final String downloadUrl;
  final String sha256;
  final String minAppVersion;

  const MarketPlugin({
    required this.key,
    required this.name,
    required this.version,
    required this.type,
    required this.description,
    required this.author,
    required this.permissions,
    required this.downloadUrl,
    required this.sha256,
    required this.minAppVersion,
  });
}

/// 插件市场静态索引（GitHub Releases 上的 index.json）
class MarketService {
  MarketService._();

  static const defaultIndexUrl =
      'https://raw.githubusercontent.com/tianshucyj1234/lt/main/market/index.json';

  static Future<List<MarketPlugin>> fetch({String url = defaultIndexUrl}) async {
    final resp = await http
        .get(Uri.parse(url), headers: {'User-Agent': 'ZhiYi'})
        .timeout(const Duration(seconds: 15));
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      throw StateError('HTTP ${resp.statusCode}');
    }
    final data = jsonDecode(utf8.decode(resp.bodyBytes));
    final out = <MarketPlugin>[];
    final plugins = data is Map ? data['plugins'] : null;
    if (plugins is List) {
      for (final p in plugins) {
        if (p is! Map) continue;
        final key = '${p['key'] ?? p['plugin_key'] ?? ''}'.trim();
        final name = '${p['name'] ?? ''}'.trim();
        final version = '${p['version'] ?? ''}'.trim();
        final url2 = '${p['download_url'] ?? ''}'.trim();
        if (key.isEmpty || name.isEmpty || version.isEmpty || url2.isEmpty) {
          continue;
        }
        final perms = <String>[];
        if (p['permissions'] is List) {
          for (final x in p['permissions'] as List) {
            perms.add('$x');
          }
        }
        out.add(MarketPlugin(
          key: key,
          name: name,
          version: version,
          type: '${p['type'] ?? 'template'}',
          description: '${p['description'] ?? ''}',
          author: '${p['author'] ?? ''}',
          permissions: perms,
          downloadUrl: url2,
          sha256: '${p['sha256'] ?? ''}',
          minAppVersion: '${p['min_app_version'] ?? ''}',
        ));
      }
    }
    return out;
  }
}
