import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/zc.dart';

class ShellPage extends StatelessWidget {
  final StatefulNavigationShell navigationShell;

  const ShellPage({super.key, required this.navigationShell});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Zc.bg0,
      body: Stack(
        children: [
          const Positioned.fill(child: _DeepfieldBackground()),
          navigationShell,
        ],
      ),
      bottomNavigationBar: NavigationBar(
        backgroundColor: Zc.bg1,
        indicatorColor: Zc.accent.withOpacity(0.18),
        selectedIndex: navigationShell.currentIndex,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        destinations: const [
          NavigationDestination(
              icon: Icon(Icons.inbox_outlined, size: 22),
              selectedIcon: Icon(Icons.inbox, size: 22),
              label: '收件箱'),
          NavigationDestination(
              icon: Icon(Icons.stacked_line_chart_outlined, size: 22),
              selectedIcon: Icon(Icons.stacked_line_chart, size: 22),
              label: '记忆'),
          NavigationDestination(
              icon: Icon(Icons.auto_fix_high_outlined, size: 22),
              selectedIcon: Icon(Icons.auto_fix_high, size: 22),
              label: '自动化'),
          NavigationDestination(
              icon: Icon(Icons.extension_outlined, size: 22),
              selectedIcon: Icon(Icons.extension, size: 22),
              label: '插件'),
          NavigationDestination(
              icon: Icon(Icons.person_outline, size: 22),
              selectedIcon: Icon(Icons.person, size: 22),
              label: '我的'),
        ],
        onDestinationSelected: (i) => navigationShell.goBranch(i,
            initialLocation: i == navigationShell.currentIndex),
      ),
    );
  }
}

/// 深空背景：静态渐变 + 极光光晕（不使用实时模糊）
class _DeepfieldBackground extends StatelessWidget {
  const _DeepfieldBackground();

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Stack(
        children: [
          const Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFF0B1226), Color(0xFF05070D)],
                ),
              ),
            ),
          ),
          Positioned(
            left: -120,
            top: -80,
            child: Container(
              width: 380,
              height: 380,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(colors: [
                  const Color(0xFF2B4DFF).withOpacity(0.10),
                  const Color(0xFF2B4DFF).withOpacity(0),
                ]),
              ),
            ),
          ),
          Positioned(
            right: -140,
            bottom: -60,
            child: Container(
              width: 420,
              height: 420,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(colors: [
                  const Color(0xFF7C4BFF).withOpacity(0.08),
                  const Color(0xFF7C4BFF).withOpacity(0),
                ]),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
