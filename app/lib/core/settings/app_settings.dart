import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 本地设置：仅本地模式（断云）、极简主题
class AppSettings extends ChangeNotifier {
  AppSettings._();
  static final AppSettings instance = AppSettings._();

  bool _localOnly = false;
  bool _minimalTheme = false;

  bool get localOnly => _localOnly;
  bool get minimalTheme => _minimalTheme;

  Future<void> load() async {
    try {
      final sp = await SharedPreferences.getInstance();
      _localOnly = sp.getBool('zy_local_only') ?? false;
      _minimalTheme = sp.getBool('zy_minimal_theme') ?? false;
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
}
