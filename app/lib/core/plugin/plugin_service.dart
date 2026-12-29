import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart' as crypto;
import 'package:cryptography/cryptography.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../db/zy_db.dart';

/// 插件包导入：manifest 校验 + sha256 + 可选 Ed25519 签名 + 安装/启停/卸载
class PluginService {
  PluginService._();

  /// 只读取 manifest（导入前的权限确认用）
  static Future<Map<String, dynamic>?> peekZip(String path) async {
    try {
      final bytes = await File(path).readAsBytes();
      final archive = ZipDecoder().decodeBytes(bytes);
      for (final f in archive.files) {
        if (f.isFile && p.basename(f.name) == 'manifest.json') {
          final m = jsonDecode(utf8.decode(f.content as List<int>));
          if (m is Map) return Map<String, dynamic>.from(m);
        }
      }
    } catch (_) {}
    return null;
  }

  static Set<String> _requiredPermissions(Map manifest) {
    final need = <String>{};
    final rules = manifest['rules'];
    if (rules is List) {
      for (final r in rules) {
        if (r is! Map) continue;
        final dag = r['dag'];
        if (dag is! Map) continue;
        final nodes = dag['nodes'];
        if (nodes is! List) continue;
        for (final n in nodes) {
          if (n is! Map) continue;
          final t = '${n['type']}';
          if (t == 'http') need.add('http.network');
          if (t == 'notify') need.add('notifications');
        }
      }
    }
    return need;
  }

  static Future<String> importZip(String path) async {
    final bytes = await File(path).readAsBytes();
    final Archive archive;
    try {
      archive = ZipDecoder().decodeBytes(bytes);
    } catch (_) {
      throw StateError('不是有效的 zip 插件包');
    }
    ArchiveFile? manifestFile;
    for (final f in archive.files) {
      if (f.isFile && p.basename(f.name) == 'manifest.json') manifestFile = f;
    }
    if (manifestFile == null) throw StateError('插件包缺少 manifest.json');
    final manifestRaw = utf8.decode(manifestFile.content as List<int>);
    final manifest = jsonDecode(manifestRaw);
    if (manifest is! Map) throw StateError('manifest 格式不对');
    final key = '${manifest['plugin_key'] ?? ''}'.trim();
    final name = '${manifest['name'] ?? ''}'.trim();
    final version = '${manifest['version'] ?? ''}'.trim();
    final type = '${manifest['type'] ?? ''}'.trim();
    if (key.isEmpty || name.isEmpty || version.isEmpty || type.isEmpty) {
      throw StateError('manifest 缺少 plugin_key / name / version / type');
    }
    if (!RegExp(r'^[a-zA-Z0-9._-]+$').hasMatch(key)) {
      throw StateError('plugin_key 含有非法字符');
    }
    final perms = <String>[];
    if (manifest['permissions'] is List) {
      for (final x in manifest['permissions'] as List) {
        perms.add('$x');
      }
    }
    // 完整性：除 manifest.json 外的文件按名称排序后拼接算 sha256
    final files = archive.files
        .where((f) => f.isFile && p.basename(f.name) != 'manifest.json')
        .toList()
      ..sort((a, b) => a.name.compareTo(b.name));
    final buf = <int>[];
    for (final f in files) {
      buf.addAll(utf8.encode(f.name));
      buf.addAll(f.content as List<int>);
    }
    final digest = crypto.sha256.convert(buf).toString();
    final declared = '${manifest['sha256'] ?? ''}'.trim().toLowerCase();
    if (declared.isNotEmpty && declared != digest) {
      throw StateError('sha256 校验不通过（包内容被改过）');
    }
    var sigStatus = 'unsigned';
    final pubB64 = '${manifest['public_key'] ?? ''}'.trim();
    final sigB64 = '${manifest['signature'] ?? ''}'.trim();
    if (pubB64.isNotEmpty && sigB64.isNotEmpty) {
      try {
        final algo = Ed25519();
        final pub = SimplePublicKey(base64.decode(pubB64),
            type: KeyPairType.ed25519);
        final sig = Signature(base64.decode(sigB64), publicKey: pub);
        final ok = await algo.verify(utf8.encode(digest), signature: sig);
        if (!ok) throw StateError('签名校验不通过');
        sigStatus = 'verified';
      } catch (e) {
        throw StateError('签名校验不通过');
      }
    }
    final runtime = '${manifest['runtime'] ?? 'declarative'}';
    if (runtime != 'declarative') {
      throw StateError('不支持非声明式插件（runtime=$runtime）');
    }
    var totalSize = 0;
    for (final f in archive.files) {
      if (!f.isFile) continue;
      final lower = f.name.toLowerCase();
      if (RegExp(r'\.(so|dex|apk|jar|dll|exe)$').hasMatch(lower)) {
        throw StateError('插件包不允许包含可执行文件');
      }
      totalSize += (f.content as List<int>).length;
    }
    if (totalSize > 10 * 1024 * 1024) {
      throw StateError('插件包过大（上限 10MB）');
    }
    final needPerms = _requiredPermissions(manifest);
    for (final need in needPerms) {
      if (!perms.contains(need)) {
        throw StateError('插件规则需要 $need 权限，但 manifest 未声明');
      }
    }

    final dir = await getApplicationSupportDirectory();
    final dest = Directory(p.join(dir.path, 'plugins', '${key}_$version'));
    if (await dest.exists()) await dest.delete(recursive: true);
    await dest.create(recursive: true);
    for (final f in archive.files) {
      if (!f.isFile) continue;
      final rel = f.name.replaceAll('\\', '/');
      if (rel.contains('..') || rel.startsWith('/')) {
        throw StateError('插件包含非法路径');
      }
      final out = File(p.join(dest.path, rel));
      await out.parent.create(recursive: true);
      await out.writeAsBytes(f.content as List<int>);
      }
    final db = ZyDb.instance;
    final raw = db.raw;
    if (raw != null) {
      final now = DateTime.now().millisecondsSinceEpoch;
      raw.execute(
        'INSERT OR REPLACE INTO plugins(plugin_key, name, version, type, manifest_json, permissions_json, sha256, signature, abi_version, enabled, install_ts) '
        'VALUES(?,?,?,?,?,?,?,?,?,?,?)',
        [key, name, version, type, jsonEncode(manifest), jsonEncode(perms),
         digest, sigB64, '${manifest['abi_version'] ?? '1'}', 0, now],
      );
      raw.execute(
        'INSERT OR REPLACE INTO plugin_versions(plugin_key, version, manifest_json, sha256, signature, download_url, installed, ts) '
        'VALUES(?,?,?,?,?,?,?,?)',
        [key, version, jsonEncode(manifest), digest, sigB64, '', 1, now],
      );
      // 可选：插件自带模板规则（manifest.rules = [{name, dag, trigger, priority}]）
      final rules = manifest['rules'];
      if (rules is List) {
        for (var i = 0; i < rules.length; i++) {
          final r = rules[i];
          if (r is! Map) continue;
          raw.execute(
            'INSERT OR REPLACE INTO workflow_defs(id, repo_id, name, enabled, version, dag_json, trigger_json, priority, created_ts, updated_ts) '
            'VALUES(?,?,?,?,?,?,?,?,?,?)',
            ['plugin_${key}_$i', db.repoId, '${r['name'] ?? '$name 规则'}', 1,
             1, jsonEncode(r['dag'] ?? {}), jsonEncode(r['trigger'] ?? {}),
             (r['priority'] as num?)?.toInt() ?? 0, now, now],
          );
        }
      }
    }
    return sigStatus;
  }

  static void setEnabled(String key, bool enabled) {
    final raw = ZyDb.instance.raw;
    if (raw == null) return;
    raw.execute('UPDATE plugins SET enabled=? WHERE plugin_key=?',
        [enabled ? 1 : 0, key]);
  }

  static Future<void> uninstall(String key) async {
    final raw = ZyDb.instance.raw;
    if (raw == null) return;
    final versions = <String>[];
    try {
      versions.addAll(raw
          .select('SELECT version FROM plugin_versions WHERE plugin_key=?',
              [key])
          .map((r) => '${r['version']}'));
    } catch (_) {}
    raw.execute('DELETE FROM plugins WHERE plugin_key=?', [key]);
    raw.execute('DELETE FROM plugin_versions WHERE plugin_key=?', [key]);
    raw.execute('DELETE FROM permissions WHERE plugin_key=?', [key]);
    raw.execute("DELETE FROM workflow_defs WHERE id LIKE 'plugin_${key}_%'");
    try {
      final dir = await getApplicationSupportDirectory();
      for (final v in versions) {
        final d = Directory(p.join(dir.path, 'plugins', '${key}_$v'));
        if (await d.exists()) await d.delete(recursive: true);
      }
    } catch (_) {}
  }

  static List<Map<String, Object?>> versions(String key) {
    final raw = ZyDb.instance.raw;
    if (raw == null) return const [];
    try {
      return raw
          .select(
              'SELECT version, installed, ts FROM plugin_versions WHERE plugin_key=? ORDER BY ts DESC',
              [key])
          .map((r) => Map<String, Object?>.from(r))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  /// 回滚到上一个已安装版本（需至少有 2 个版本记录）
  static Future<void> rollback(String key) async {
    final raw = ZyDb.instance.raw;
    if (raw == null) return;
    final rows = raw.select(
        'SELECT * FROM plugin_versions WHERE plugin_key=? ORDER BY ts DESC',
        [key]);
    if (rows.length < 2) throw StateError('没有可回滚的旧版本');
    final plugin = raw.select(
        'SELECT version FROM plugins WHERE plugin_key=? LIMIT 1', [key]);
    final current = plugin.isEmpty ? '' : '${plugin.first['version']}';
    Map<String, Object?>? target;
    for (final r in rows) {
      if ('${r['version']}' != current) {
        target = Map<String, Object?>.from(r);
        break;
      }
    }
    if (target == null) throw StateError('没有可回滚的旧版本');
    Map manifest;
    try {
      manifest = Map.from(jsonDecode('${target['manifest_json']}'));
    } catch (_) {
      throw StateError('旧版本 manifest 损坏');
    }
    final perms = <String>[];
    if (manifest['permissions'] is List) {
      for (final x in manifest['permissions'] as List) {
        perms.add('$x');
      }
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    raw.execute(
      'UPDATE plugins SET name=?, version=?, type=?, manifest_json=?, permissions_json=?, sha256=?, signature=?, enabled=0 WHERE plugin_key=?',
      ['${manifest['name'] ?? ''}', '${target['version']}', '${manifest['type'] ?? 'template'}',
       jsonEncode(manifest), jsonEncode(perms), '${target['sha256'] ?? ''}',
       '${target['signature'] ?? ''}', key],
    );
    raw.execute('UPDATE plugin_versions SET installed=0 WHERE plugin_key=?', [key]);
    raw.execute(
        'UPDATE plugin_versions SET installed=1 WHERE plugin_key=? AND version=?',
        [key, '${target['version']}']);
    raw.execute("DELETE FROM workflow_defs WHERE id LIKE 'plugin_${key}_%'");
    final rules = manifest['rules'];
    if (rules is List) {
      for (var i = 0; i < rules.length; i++) {
        final r = rules[i];
        if (r is! Map) continue;
        raw.execute(
          'INSERT OR REPLACE INTO workflow_defs(id, repo_id, name, enabled, version, dag_json, trigger_json, priority, created_ts, updated_ts) '
          'VALUES(?,?,?,?,?,?,?,?,?,?)',
          ['plugin_${key}_$i', ZyDb.instance.repoId, '${r['name'] ?? '${manifest['name']} 规则'}', 1,
           1, jsonEncode(r['dag'] ?? {}), jsonEncode(r['trigger'] ?? {}),
           (r['priority'] as num?)?.toInt() ?? 0, now, now],
        );
      }
    }
  }

  static Future<void> removeFiles(String key, String version) async {
    try {
      final dir = await getApplicationSupportDirectory();
      final d = Directory(p.join(dir.path, 'plugins', '${key}_$version'));
      if (await d.exists()) await d.delete(recursive: true);
    } catch (_) {}
  }
}
