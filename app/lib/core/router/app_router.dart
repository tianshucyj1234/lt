import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../features/automation/automation_page.dart';
import '../../features/inbox/inbox_page.dart';
import '../../features/me/me_page.dart';
import '../../features/memory/memory_page.dart';
import '../../features/plugins/plugins_page.dart';
import '../../features/shell/shell_page.dart';
import '../../features/home/home_page.dart';
import '../../features/splash/splash_page.dart';

final GoRouter appRouter = GoRouter(
  initialLocation: '/splash',
  routes: [
    GoRoute(path: '/splash', builder: (c, s) => const SplashPage()),
    StatefulShellRoute.indexedStack(
      builder: (BuildContext context, GoRouterState state,
              StatefulNavigationShell navigationShell) =>
          ShellPage(navigationShell: navigationShell),
      branches: [
        StatefulShellBranch(routes: [
          GoRoute(path: '/workbench', builder: (c, s) => const HomePage()),
        ]),
        StatefulShellBranch(routes: [
          GoRoute(path: '/inbox', builder: (c, s) => const InboxPage()),
        ]),
        StatefulShellBranch(routes: [
          GoRoute(path: '/memory', builder: (c, s) => const MemoryPage()),
        ]),
        StatefulShellBranch(routes: [
          GoRoute(
              path: '/automation',
              builder: (c, s) => const AutomationPage()),
        ]),
        StatefulShellBranch(routes: [
          GoRoute(path: '/plugins', builder: (c, s) => const PluginsPage()),
        ]),
        StatefulShellBranch(routes: [
          GoRoute(path: '/me', builder: (c, s) => const MePage()),
        ]),
      ],
    ),
  ],
);
