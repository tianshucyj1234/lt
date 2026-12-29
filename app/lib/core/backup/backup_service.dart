import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:path/path.dart' as p;
import 'package:cryptography/cryptography.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../db/zy_db.dart';

/// 备份/恢复：导出核心表为 JSON（不含 API Key）
class BackupService {
  BackupService._();

  static const tables = [
    'events',
    'inbox_cards',
    'memory_items',
    'workflow_defs',
    'workflow_runs',
    'step_logs',
    'todos',
    'templates',
    'plugins',
    'providers',
  ];

  static Future<Directory> _dir() async {
    Directory? base;
    try {
      base = await getExternalStorageDirectory();
    } catch (_) {}
    base ??= await getApplicationDocumentsDirectory();
    final d = Directory(p.join(base.path, 'zhiyi_backups'));
    if (!await d.exists()) await d.create(recursive: true);
    return d;
  }

  static Future<String> exportJsonString() async {
    final raw = ZyDb.instance.raw;
    if (raw == null) throw StateError('数据库未就绪');
    final data = <String, dynamic>{};
    for (final t in tables) {
      try {
        data[t] = raw
            .select('SELECT * FROM $t')
            .map((r) => Map<String, Object?>.from(r))
            .toList();
      } catch (_) {
        data[t] = <dynamic>[];
      }
    }
    return jsonEncode({
      'app': 'zhiyi',
      'version': 1,
      'ts': DateTime.now().millisecondsSinceEpoch,
      'tables': data,
    });
  }

  static String _b64(List<int> b) => base64Encode(b);

  static Future<String> exportEncryptedJson(String pass) async {
    final plain = await exportJsonString();
    final rand = Random.secure();
    final salt = List<int>.generate(16, (_) => rand.nextInt(256));
    final pbkdf2 =
        Pbkdf2(macAlgorithm: Hmac.sha256(), iterations: 120000, bits: 256);
    final key = await pbkdf2.deriveKeyFromPassword(password: pass, nonce: salt);
    final box = await AesGcm.with256bits()
        .encrypt(utf8.encode(plain), secretKey: key);
    return jsonEncode({
      'app': 'zhiyi',
      'format': 'enc-v1',
      'ts': DateTime.now().millisecondsSinceEpoch,
      'salt': _b64(salt),
      'nonce': _b64(box.nonce),
      'mac': _b64(box.mac.bytes),
      'data': _b64(box.cipherText),
    });
  }

  static bool isEncrypted(String raw) {
    try {
      final m = jsonDecode(raw);
      return m is Map && '${m['format']}' == 'enc-v1';
    } catch (_) {
      return false;
    }
  }

  static Future<String> decryptEncryptedJson(String raw, String pass) async {
    final m = jsonDecode(raw);
    if (m is! Map || '${m['format']}' != 'enc-v1') {
      throw StateError('不是加密备份');
    }
    final salt = base64Decode('${m['salt']}');
    final nonce = base64Decode('${m['nonce']}');
    final mac = base64Decode('${m['mac']}');
    final data = base64Decode('${m['data']}');
    final pbkdf2 =
        Pbkdf2(macAlgorithm: Hmac.sha256(), iterations: 120000, bits: 256);
    final key = await pbkdf2.deriveKeyFromPassword(password: pass, nonce: salt);
    final clear = await AesGcm.with256bits().decrypt(
      SecretBox(data, nonce: nonce, mac: Mac(mac)),
      secretKey: key,
    );
    return utf8.decode(clear);
  }

  static Future<void> importEncryptedJson(String raw, String pass) async {
    await importJsonString(await decryptEncryptedJson(raw, pass));
  }

  /// 合并：把另一份备份中存在、本地没有的行插入（不删除、不覆盖本地）
  static Future<void> mergeJsonString(String rawJson) async {
    final raw = ZyDb.instance.raw;
    if (raw == null) throw StateError('数据库未就绪');
    final m = jsonDecode(rawJson);
    if (m is! Map || m['tables'] is! Map) throw StateError('备份格式不对');
    final tmap = m['tables'] as Map;
    raw.execute('BEGIN IMMEDIATE');
    try {
      for (final t in tables) {
        final rows = tmap[t];
        if (rows is! List) continue;
        for (final r in rows) {
          if (r is! Map) continue;
          final keys = r.keys.map((e) => '$e').toList();
          final ph = List.filled(keys.length, '?').join(',');
          raw.execute(
            'INSERT OR IGNORE INTO $t(${keys.join(',')}) VALUES($ph)',
            keys.map((k) => r[k]).toList(),
          );
        }
      }
      raw.execute('COMMIT');
    } catch (e) {
      raw.execute('ROLLBACK');
      rethrow;
    }
  }

  /// 恢复演练：只解析并统计，不写库
  static Map<String, dynamic> preview(String rawJson) {
    final m = jsonDecode(rawJson);
    if (m is! Map || m['tables'] is! Map) throw StateError('备份格式不对');
    final tmap = m['tables'] as Map;
    final counts = <String, int>{};
    for (final e in tmap.entries) {
      counts['${e.key}'] = e.value is List ? (e.value as List).length : 0;
    }
    return {'ts': m['ts'], 'tables': counts};
  }

  static Future<File> saveLocal(String name, String content) async {
    final f = File(p.join((await _dir()).path, name));
    await f.writeAsString(content);
    return f;
  }

  /// 每天早上第一次打开应用时自动备份（若用户开启）
  static Future<bool> maybeAutoBackup() async {
    try {
      final sp = await SharedPreferences.getInstance();
      if (sp.getBool('zy_auto_backup') != true) return false;
      final last = sp.getInt('zy_last_auto_backup') ?? 0;
      final now = DateTime.now().millisecondsSinceEpoch;
      if (now - last < const Duration(hours: 24).inMilliseconds) return false;
      await export();
      await sp.setInt('zy_last_auto_backup', now);
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<File> export() async {
    final s = await exportJsonString();
    final file = File(p.join((await _dir()).path,
        'zhiyi-backup-${DateTime.now().millisecondsSinceEpoch}.json'));
    await file.writeAsString(s);
    return file;
  }

  static Future<List<File>> listBackups() async {
    final d = await _dir();
    final files = <File>[];
    await for (final e in d.list()) {
      if (e is File && e.path.endsWith('.json')) files.add(e);
    }
    files.sort((a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()));
    return files;
  }

  static Future<void> importFile(File file) async {
    await importJsonString(await file.readAsString());
  }

  static Future<void> importJsonString(String rawJson) async {
    final raw = ZyDb.instance.raw;
    if (raw == null) throw StateError('数据库未就绪');
    final m = jsonDecode(rawJson);
    if (m is! Map || m['tables'] is! Map) {
      throw StateError('备份格式不对');
    }
    final tmap = m['tables'] as Map;
    raw.execute('BEGIN IMMEDIATE');
    try {
      for (final t in tables) {
        final rows = tmap[t];
        if (rows is! List) continue;
        raw.execute('DELETE FROM $t');
        for (final r in rows) {
          if (r is! Map) continue;
          final keys = r.keys.map((e) => '$e').toList();
          final ph = List.filled(keys.length, '?').join(',');
          raw.execute(
            'INSERT INTO $t(${keys.join(',')}) VALUES($ph)',
            keys.map((k) => r[k]).toList(),
          );
        }
      }
      raw.execute('COMMIT');
    } catch (e) {
      raw.execute('ROLLBACK');
      rethrow;
    }
  }
}
