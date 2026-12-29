import 'package:flutter/material.dart';

import 'core/router/app_router.dart';
import 'core/repo/repo_service.dart';
import 'core/settings/app_settings.dart';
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
          title: '知忆',
          debugShowCheckedModeBanner: false,
          theme: buildZcTheme(minimal: AppSettings.instance.minimalTheme),
          routerConfig: appRouter,
          builder: (context, child) {
            // 数据库未就绪时，在顶层给出明确人话提示（不崩溃）
            if (!dbReady) {
              return _StartupError(message: dbError ?? '本地存储暂时打不开');
            }
            return child ?? const SizedBox.shrink();
          },
        );
      },
    );
  }
}

class _StartupError extends StatelessWidget {
  final String message;
  const _StartupError({required this.message});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF05070D),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.shield_outlined,
                  size: 42, color: Color(0x996F8BFF)),
              const SizedBox(height: 16),
              const Text('知忆',
                  style: TextStyle(fontSize: 24,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFFE8EDFF))),
              const SizedBox(height: 10),
              const Text('本地存储暂时打不开，请重试或检查存储权限',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13,
                      color: Color(0xFF94A1C2))),
            ],
          ),
        ),
      ),
    );
  }
}
