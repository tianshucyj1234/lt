import 'dart:ui' show DartPluginRegistrant;

import 'package:flutter/widgets.dart';
import 'package:workmanager/workmanager.dart';

import '../backup/backup_service.dart';
import '../db/zy_db.dart';
import '../repo/repo_service.dart';
import '../report/brief_service.dart';
import '../settings/app_settings.dart';
import '../sources/rss_service.dart';
import '../sync/webdav_service.dart';

const _taskName = 'zy-background-hourly';

/// 真后台任务入口：Android WorkManager 在 App 进程被杀后仍会拉起执行
@pragma('vm:entry-point')
void backgroundCallbackDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    try {
      DartPluginRegistrant.ensureInitialized();
    } catch (_) {}
    try {
      WidgetsFlutterBinding.ensureInitialized();
      await ZyDb.instance.open();
      await AppSettings.instance.load();
      await RepoService.instance.load();
      await BackupService.maybeAutoBackup();
      await WebDavService.maybeAutoUpload();
      try {
        await RssService.fetchAll();
      } catch (_) {}
      await BriefService.maybeNotify();
      return true;
    } catch (_) {
      // 本次失败不无限重试，下一个周期继续
      return true;
    }
  });
}

class BackgroundService {
  BackgroundService._();

  static bool _started = false;

  static Future<void> start() async {
    if (_started) return;
    _started = true;
    try {
      await Workmanager().initialize(backgroundCallbackDispatcher);
      await Workmanager().registerPeriodicTask(
        'zy-bg-hourly',
        _taskName,
        frequency: const Duration(hours: 1),
      );
    } catch (_) {
      // 平台不支持或权限受限时退化为前景定时器
    }
  }
}
