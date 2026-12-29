import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../db/zy_db.dart';

/// 时间机器：操作级多步撤销（记录逆操作 SQL，持久化到本机）
class UndoService extends ChangeNotifier {
  UndoService._();
  static final UndoService instance = UndoService._();
  static const _key = 'zy_undo_stack';
  static const _max = 50;

  final List<Map<String, dynamic>> _stack = [];
  bool _loaded = false;

  List<Map<String, dynamic>> get stack => List.unmodifiable(_stack);
  String? get lastDescription =>
      _stack.isEmpty ? null : '${_stack.last['desc']}';

  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final sp = await SharedPreferences.getInstance();
      final raw = sp.getString(_key);
      if (raw != null) {
        final list = jsonDecode(raw);
        if (list is List) {
          _stack
            ..clear()
            ..addAll(list
                .whereType<Map>()
                .map((e) => Map<String, dynamic>.from(e))
                .toList());
        }
      }
    } catch (_) {}
    notifyListeners();
  }

  Future<void> push(String desc, List<Map<String, dynamic>> ops) async {
    if (ops.isEmpty) return;
    await _ensure();
    _stack.add({
      'desc': desc,
      'ts': DateTime.now().millisecondsSinceEpoch,
      'ops': ops,
    });
    if (_stack.length > _max) _stack.removeAt(0);
    await _persist();
    notifyListeners();
  }

  /// 撤销最近一笔；成功返回描述，失败返回 null
  Future<String?> undo() async {
    await _ensure();
    if (_stack.isEmpty) return null;
    final entry = _stack.removeLast();
    final raw = ZyDb.instance.raw;
    if (raw == null) {
      _stack.add(entry);
      return null;
    }
    try {
      raw.execute('BEGIN IMMEDIATE');
      for (final op in (entry['ops'] as List? ?? const [])) {
        if (op is! Map) continue;
        final sql = '${op['sql'] ?? ''}';
        if (sql.isEmpty) continue;
        final args = List<Object?>.from(op['args'] as List? ?? const []);
        raw.execute(sql, args);
      }
      raw.execute('COMMIT');
    } catch (_) {
      try {
        raw.execute('ROLLBACK');
      } catch (_) {}
      _stack.add(entry);
      await _persist();
      notifyListeners();
      return null;
    }
    await _persist();
    notifyListeners();
    return '${entry['desc'] ?? ''}';
  }

  Future<void> clear() async {
    _stack.clear();
    await _persist();
    notifyListeners();
  }

  Future<void> _ensure() async {
    if (!_loaded) await load();
  }

  Future<void> _persist() async {
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setString(_key, jsonEncode(_stack));
    } catch (_) {}
  }
}
