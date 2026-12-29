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
    final wide = MediaQuery.of(context).size.width >= 840;
    return Scaffold(
      backgroundColor: Zc.bg0,
      body: Stack(
        children: [
          const Positioned.fill(child: HoloBackground()),
          LayoutBuilder(
            builder: (context, c) {
              if (c.maxWidth >= 840) {
                return SafeArea(
                  child: Row(
                    children: [
                      NavigationRail(
                        backgroundColor: Colors.transparent,
                        selectedIndex: navigationShell.currentIndex,
                        labelType: NavigationRailLabelType.all,
                        indicatorColor: Zc.accent.withOpacity(0.18),
                        onDestinationSelected: (i) => navigationShell.goBranch(i,
                            initialLocation: i == navigationShell.currentIndex),
                        destinations: destinations
                            .map((d) => NavigationRailDestination(
                                  icon: Icon(d['icon'] as IconData, size: 22),
                                  selectedIcon: Icon(d['selected'] as IconData,
                                      size: 22, color: Zc.accent),
                                  label: Text('${d['label']}',
                                      style: const TextStyle(fontSize: 10)),
                                ))
                            .toList(),
                      ),
                      const VerticalDivider(color: Zc.line, width: 1),
                      Expanded(child: navigationShell),
                    ],
                  ),
                );
              }
              return navigationShell;
            },
          ),
        ],
      ),
      bottomNavigationBar: wide
          ? null
          : NavigationBar(
              backgroundColor: Zc.bg1.withOpacity(0.96),
              surfaceTintColor: Colors.transparent,
              indicatorColor: Zc.accent.withOpacity(0.18),
              selectedIndex: navigationShell.currentIndex,
              labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
              destinations: destinations
                  .map((d) => NavigationDestination(
                        icon: Icon(d['icon'] as IconData, size: 20),
                        selectedIcon:
                            Icon(d['selected'] as IconData, size: 20),
                        label: '${d['label']}',
                      ))
                  .toList(),
              onDestinationSelected: (i) => navigationShell.goBranch(i,
                  initialLocation: i == navigationShell.currentIndex),
            ),
    );
  }
}
