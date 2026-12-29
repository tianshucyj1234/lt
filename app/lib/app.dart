import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'core/capture/clipboard_watcher.dart';
import 'core/l10n/zh_material_localizations.dart';
import 'core/router/app_router.dart';
import 'core/repo/repo_service.dart';
import 'core/settings/app_settings.dart';
import 'core/theme/zc.dart';
import 'core/theme/zc_theme.dart';

class ZhiyiApp extends StatelessWidget {
  final bool dbReady;
  final String? dbError;

  const ZhiyiApp({super.key, this.dbReady = false, this.dbError});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge(
          [AppSettings.instance, RepoService.instance]),
      builder: (context, _) {
        return MaterialApp.router(
          key: ValueKey('zy-repo-${RepoService.instance.epoch}'),
          title: AppSettings.instance.homeName,
          debugShowCheckedModeBanner: false,
          theme: buildZcTheme(minimal: AppSettings.instance.minimalTheme),
          locale: const Locale('zh', 'CN'),
          supportedLocales: const [Locale('zh', 'CN'), Locale('en', 'US')],
          localizationsDelegates: const [
            ZhMaterialLocalizationsDelegate(),
            DefaultWidgetsLocalizations.delegate,
          ],
          routerConfig: appRouter,
          builder: (context, child) {
            // 数据库未就绪时，在顶层给出明确人话提示（不崩溃）
            if (!dbReady) {
              return _StartupError(message: dbError ?? '本地存储暂时打不开');
            }
            // 屏幕自适应：把系统字体缩放限制在 0.9~1.2，避免极端字号把布局撑坏
            final mq = MediaQuery.of(context);
            final scaled = mq.textScaler.scale(1.0).clamp(0.9, 1.15).toDouble();
            return _ClipboardHost(
              child: MediaQuery(
                data: mq.copyWith(textScaler: TextScaler.linear(scaled)),
                child: child ?? const SizedBox.shrink(),
              ),
            );
          },
        );
      },
    );
  }
}

class _ClipboardHost extends StatefulWidget {
  final Widget child;
  const _ClipboardHost({required this.child});

  @override
  State<_ClipboardHost> createState() => _ClipboardHostState();
}

class _ClipboardHostState extends State<_ClipboardHost> {
  @override
  void initState() {
    super.initState();
    AppSettings.instance.addListener(_sync);
    _sync();
  }

  void _sync() {
    ClipboardWatcher.instance.sync(AppSettings.instance.clipboardWatch);
  }

  @override
  void dispose() {
    AppSettings.instance.removeListener(_sync);
    ClipboardWatcher.instance.sync(false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _StartupError extends StatelessWidget {
  final String message;
  const _StartupError({required this.message});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Zc.bg0,
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.shield_outlined,
                  size: 42, color: Zc.accent),
              const SizedBox(height: 16),
              Text(AppSettings.instance.homeName,
                  style: const TextStyle(fontSize: 24,
                      fontWeight: FontWeight.w700,
                      color: Zc.text)),
              const SizedBox(height: 10),
              const Text('本地存储暂时打不开，请重试或检查存储权限',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13, color: Zc.text2)),
              if (message.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(message,
                    textAlign: TextAlign.center,
                    maxLines: 4,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 10.5, color: Zc.text3)),
              ],
              const SizedBox(height: 18),
              OutlinedButton.icon(
                onPressed: () => SystemNavigator.pop(),
                icon: const Icon(Icons.power_settings_new, size: 17),
                label: const Text('退出应用'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
