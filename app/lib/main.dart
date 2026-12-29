import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/background/background_service.dart';
import 'core/db/zy_db.dart';
import 'core/backup/backup_service.dart';
import 'core/report/brief_service.dart';
import 'core/repo/repo_service.dart';
import 'core/sources/rss_service.dart';
import 'core/sync/webdav_service.dart';
import 'core/settings/app_settings.dart';
import 'app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  var ready = false;
  String? dbError;
  try {
    await ZyDb.instance.open();
    ready = true;
  } catch (e) {
    dbError = '$e';
  }
  try {
    await AppSettings.instance.load();
    await RepoService.instance.load();
  } catch (_) {}
  try {
    await BackupService.maybeAutoBackup();
    await WebDavService.maybeAutoUpload();
  } catch (_) {}
  RssService.startScheduler();
  BriefService.startScheduler();
  await BackgroundService.start();
  Timer.periodic(const Duration(hours: 1), (_) async {
    try {
      await BackupService.maybeAutoBackup();
      await WebDavService.maybeAutoUpload();
    } catch (_) {}
  });
  runApp(ProviderScope(
    child: ZhiyiApp(dbReady: ready, dbError: dbError),
  ));
}
