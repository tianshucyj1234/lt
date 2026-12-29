import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../backup/backup_service.dart';
import '../db/zy_db.dart';

/// 多仓库：每个仓库一份独立 SQLite（内部存储），切换时重开数据库
class RepoService extends ChangeNotifier {
  RepoService._();
  static final RepoService instance = RepoService._();

  int epoch = 0;
  String activeId = 'default';
  List<Map<String, String>> repos = [
    {'id': 'default', 'name': '默认知识库'}
  ];

  Future<void> load() async {
    try {
      final sp = await SharedPreferences.getInstance();
      activeId = sp.getString('zy_active_repo') ?? 'default';
      final raw = sp.getString('zy_repos');
      if (raw != null) {
        final l = jsonDecode(raw);
        if (l is List) {
          repos = l
              .map((e) => {
                    'id': '${(e as Map)['id']}',
                    'name': '${e['name']}',
                  })
              .toList();
        }
      }
      if (!repos.any((r) => r['id'] == 'default')) {
        repos.insert(0, {'id': 'default', 'name': '默认知识库'});
      }
      if (!repos.any((r) => r['id'] == activeId)) activeId = 'default';
    } catch (_) {}
    notifyListeners();
  }

  Future<void> _save() async {
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setString('zy_repos', jsonEncode(repos));
      await sp.setString('zy_active_repo', activeId);
    } catch (_) {}
  }

  Future<void> create(String name) async {
    final id = 'repo_${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}';
    repos.add({'id': id, 'name': name.trim().isEmpty ? '新仓库' : name.trim()});
    await _save();
    await switchTo(id);
  }

  Future<void> switchTo(String id) async {
    if (id == activeId) return;
    await ZyDb.instance.switchRepo(id);
    activeId = id;
    await _save();
    epoch++;
    notifyListeners();
  }

  /// 从导出的仓库 JSON 新建仓库并切过去
  Future<void> importRepo(String name, String json, {String? pass}) async {
    final encrypted = BackupService.isEncrypted(json);
    if (encrypted) {
      if (pass == null || pass.isEmpty) {
        throw StateError('这是加密仓库文件，需要输入口令');
      }
    } else {
      dynamic m;
      try {
        m = jsonDecode(json);
      } catch (_) {
        throw StateError('不是有效的 JSON 文件');
      }
      if (m is! Map || m['tables'] is! Map) {
        throw StateError('这不是知忆仓库备份');
      }
    }
    final id = 'repo_${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}';
    repos.add({'id': id, 'name': name.trim().isEmpty ? '导入的仓库' : name.trim()});
    await _save();
    await ZyDb.instance.switchRepo(id);
    try {
      if (encrypted) {
        await BackupService.importEncryptedJson(json, pass!);
      } else {
        await BackupService.importJsonString(json);
      }
    } catch (e) {
      await ZyDb.instance.switchRepo('default');
      activeId = 'default';
      repos.removeWhere((r) => r['id'] == id);
      await _save();
      try {
        final dir = await getApplicationSupportDirectory();
        final f = File(p.join(dir.path, 'zhiyi_$id.db'));
        if (await f.exists()) await f.delete();
      } catch (_) {}
      rethrow;
    }
    activeId = id;
    await _save();
    epoch++;
    notifyListeners();
  }

  Future<void> rename(String id, String name) async {
    for (final r in repos) {
      if (r['id'] == id) r['name'] = name.trim().isEmpty ? r['name']! : name.trim();
    }
    await _save();
    notifyListeners();
  }

  Future<void> remove(String id) async {
    if (id == 'default' || id == activeId) return;
    repos.removeWhere((r) => r['id'] == id);
    await _save();
    try {
      final dir = await getApplicationSupportDirectory();
      final f = File(p.join(dir.path, 'zhiyi_$id.db'));
      if (await f.exists()) await f.delete();
    } catch (_) {}
    notifyListeners();
  }

  void bump() {
    epoch++;
    notifyListeners();
  }
}
