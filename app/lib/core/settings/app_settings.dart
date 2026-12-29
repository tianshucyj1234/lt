import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 本地设置：仅本地模式（断云）、极简主题
class AppSettings extends ChangeNotifier {
  AppSettings._();
  static final AppSettings instance = AppSettings._();

  bool _localOnly = false;
  bool _minimalTheme = false;
  bool _clipboardWatch = false;
  bool _autoBackup = false;
  bool _remoteEmbedding = false;
  bool _autoBrief = false;

  bool get localOnly => _localOnly;
  bool get minimalTheme => _minimalTheme;
  bool get clipboardWatch => _clipboardWatch;
  bool get autoBackup => _autoBackup;
  bool get remoteEmbedding => _remoteEmbedding;
  bool get autoBrief => _autoBrief;

  Future<void> load() async {
    try {
      final sp = await SharedPreferences.getInstance();
      _localOnly = sp.getBool('zy_local_only') ?? false;
      _minimalTheme = sp.getBool('zy_minimal_theme') ?? false;
      _clipboardWatch = sp.getBool('zy_clipboard_watch') ?? false;
      _autoBackup = sp.getBool('zy_auto_backup') ?? false;
      _remoteEmbedding = sp.getBool('zy_remote_embedding') ?? false;
      _autoBrief = sp.getBool('zy_auto_brief') ?? false;
      notifyListeners();
    } catch (_) {}
  }

  Future<void> setLocalOnly(bool v) async {
    _localOnly = v;
    notifyListeners();
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setBool('zy_local_only', v);
    } catch (_) {}
  }

  Future<void> setMinimalTheme(bool v) async {
    _minimalTheme = v;
    notifyListeners();
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setBool('zy_minimal_theme', v);
    } catch (_) {}
  }

  Future<void> setClipboardWatch(bool v) async {
    _clipboardWatch = v;
    notifyListeners();
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setBool('zy_clipboard_watch', v);
    } catch (_) {}
  }

  Future<void> setAutoBackup(bool v) async {
    _autoBackup = v;
    notifyListeners();
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setBool('zy_auto_backup', v);
    } catch (_) {}
  }

  Future<void> setRemoteEmbedding(bool v) async {
    _remoteEmbedding = v;
    notifyListeners();
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setBool('zy_remote_embedding', v);
    } catch (_) {}
  }

  Future<void> setAutoBrief(bool v) async {
    _autoBrief = v;
    notifyListeners();
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setBool('zy_auto_brief', v);
    } catch (_) {}
  }
}
