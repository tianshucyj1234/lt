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

  static Future<void> removeFiles(String key, String version) async {
    try {
      final dir = await getApplicationSupportDirectory();
      final d = Directory(p.join(dir.path, 'plugins', '${key}_$version'));
      if (await d.exists()) await d.delete(recursive: true);
    } catch (_) {}
  }
}
