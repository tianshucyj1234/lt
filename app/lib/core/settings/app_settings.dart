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
  String _homeName = '知忆';
  String _homeSlogan = '知人间冷暖，忆大爱无疆';
  String _homeTagline = '记录温暖，连接善意，让每一份记忆都有意义';
  String? _avatarPath;
  String? _coverPath;

  bool get localOnly => _localOnly;
  bool get minimalTheme => _minimalTheme;
  bool get clipboardWatch => _clipboardWatch;
  bool get autoBackup => _autoBackup;
  bool get remoteEmbedding => _remoteEmbedding;
  bool get autoBrief => _autoBrief;
  String get homeName => _homeName;
  String get homeSlogan => _homeSlogan;
  String get homeTagline => _homeTagline;
  String? get avatarPath => _avatarPath;
  String? get coverPath => _coverPath;

  Future<void> load() async {
    try {
      final sp = await SharedPreferences.getInstance();
      _localOnly = sp.getBool('zy_local_only') ?? false;
      _minimalTheme = sp.getBool('zy_minimal_theme') ?? false;
      _clipboardWatch = sp.getBool('zy_clipboard_watch') ?? false;
      _autoBackup = sp.getBool('zy_auto_backup') ?? false;
      _remoteEmbedding = sp.getBool('zy_remote_embedding') ?? false;
      _autoBrief = sp.getBool('zy_auto_brief') ?? false;
      _homeName = sp.getString('zy_home_name') ?? '知忆';
      _homeSlogan =
          sp.getString('zy_home_slogan') ?? '知人间冷暖，忆大爱无疆';
      _homeTagline = sp.getString('zy_home_tagline') ??
          '记录温暖，连接善意，让每一份记忆都有意义';
      _avatarPath = sp.getString('zy_avatar_path');
      _coverPath = sp.getString('zy_cover_path');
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

  Future<void> setHomeProfile({
    String? name,
    String? slogan,
    String? tagline,
    String? avatarPath,
    String? coverPath,
    bool removeAvatar = false,
    bool removeCover = false,
  }) async {
    if (name != null && name.trim().isNotEmpty) {
      _homeName = name.trim();
    }
    if (slogan != null && slogan.trim().isNotEmpty) {
      _homeSlogan = slogan.trim();
    }
    if (tagline != null && tagline.trim().isNotEmpty) {
      _homeTagline = tagline.trim();
    }
    if (removeAvatar) {
      _avatarPath = null;
    } else if (avatarPath != null) {
      _avatarPath = avatarPath;
    }
    if (removeCover) {
      _coverPath = null;
    } else if (coverPath != null) {
      _coverPath = coverPath;
    }
    notifyListeners();
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setString('zy_home_name', _homeName);
      await sp.setString('zy_home_slogan', _homeSlogan);
      await sp.setString('zy_home_tagline', _homeTagline);
      if (removeAvatar) {
        await sp.remove('zy_avatar_path');
      } else if (_avatarPath != null) {
        await sp.setString('zy_avatar_path', _avatarPath!);
      }
      if (removeCover) {
        await sp.remove('zy_cover_path');
      } else if (_coverPath != null) {
        await sp.setString('zy_cover_path', _coverPath!);
      }
    } catch (_) {}
  }

  Future<void> resetHomeProfile() async {
    await setHomeProfile(
      name: '知忆',
      slogan: '知人间冷暖，忆大爱无疆',
      tagline: '记录温暖，连接善意，让每一份记忆都有意义',
      removeAvatar: true,
      removeCover: true,
    );
  }
}
