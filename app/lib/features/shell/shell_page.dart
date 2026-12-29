import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/zc.dart';
import '../../core/ui/holo_effects.dart';

class ShellPage extends StatelessWidget {
  final StatefulNavigationShell navigationShell;

  const ShellPage({super.key, required this.navigationShell});

  static const destinations = <Map<String, Object>>[
    {'icon': Icons.auto_awesome_outlined, 'selected': Icons.auto_awesome, 'label': '工作台'},
    {'icon': Icons.inbox_outlined, 'selected': Icons.inbox, 'label': '收件箱'},
    {'icon': Icons.stacked_line_chart_outlined, 'selected': Icons.stacked_line_chart, 'label': '记忆'},
    {'icon': Icons.auto_fix_high_outlined, 'selected': Icons.auto_fix_high, 'label': '自动化'},
    {'icon': Icons.extension_outlined, 'selected': Icons.extension, 'label': '插件'},
    {'icon': Icons.person_outline, 'selected': Icons.person, 'label': '我的'},
  ];

  @override
  Widget build(BuildContext context) {
    final screenW = MediaQuery.of(context).size.width;
    final wide = screenW >= 840;
    return Scaffold(
      backgroundColor: Zc.bg0,
      body: Stack(
        children: [
          const Positioned.fill(child: HoloBackground()),
          SafeArea(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                      colors: [
                        Colors.white.withOpacity(0.035),
                        Colors.transparent,
                      ],
                    ),
                    border: Border(
                      right: BorderSide(color: Colors.white.withOpacity(0.06)),
                    ),
                  ),
                  child: NavigationRail(
                  backgroundColor: Colors.transparent,
                  selectedIndex: navigationShell.currentIndex,
                  labelType: wide
                      ? NavigationRailLabelType.all
                      : NavigationRailLabelType.none,
                  minWidth: wide ? 76 : (screenW < 360 ? 52 : 58),
                  indicatorColor: Zc.accent.withOpacity(0.18),
                  onDestinationSelected: (i) => navigationShell.goBranch(i,
                      initialLocation: i == navigationShell.currentIndex),
                  destinations: destinations
                      .map((d) => NavigationRailDestination(
                            icon: Tooltip(
                              message: '${d['label']}',
                              child: Icon(d['icon'] as IconData, size: 22),
                            ),
                            selectedIcon: Tooltip(
                              message: '${d['label']}',
                              child: Icon(d['selected'] as IconData,
                                  size: 22, color: Zc.accent),
                            ),
                            label: Text('${d['label']}',
                                style: const TextStyle(fontSize: 10)),
                          ))
                      .toList(),
                  ),
                ),
                const VerticalDivider(color: Zc.line, width: 1),
                Expanded(child: navigationShell),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
