import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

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
