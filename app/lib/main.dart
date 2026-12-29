import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/db/zy_db.dart';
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
  runApp(ProviderScope(
    child: ZhiyiApp(dbReady: ready, dbError: dbError),
  ));
}
