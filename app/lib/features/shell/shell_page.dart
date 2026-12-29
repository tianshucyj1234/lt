import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../core/settings/app_settings.dart';
import '../../core/theme/zc.dart';
import '../../core/ui/app_refresh.dart';
import '../../core/ui/zy_blur.dart';
import '../../core/ui/galaxy_background.dart';

/// 应用外壳：全屏星河背景 + 悬浮玻璃底部导航 + 分支淡入/轻移
class ShellPage extends StatelessWidget {
  final StatefulNavigationShell navigationShell;

  const ShellPage({super.key, required this.navigationShell});

  static const destinations = <Map<String, Object>>[
    {'icon': Icons.home_outlined, 'selected': Icons.home_rounded, 'label': '首页'},
    {'icon': Icons.inbox_outlined, 'selected': Icons.inbox, 'label': '收件箱'},
    {'icon': Icons.stacked_line_chart_outlined, 'selected': Icons.stacked_line_chart, 'label': '记忆'},
    {'icon': Icons.auto_fix_high_outlined, 'selected': Icons.auto_fix_high, 'label': '自动化'},
    {'icon': Icons.extension_outlined, 'selected': Icons.extension, 'label': '插件'},
    {'icon': Icons.person_outline, 'selected': Icons.person, 'label': '我的'},
  ];

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarDividerColor: Colors.transparent,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: Scaffold(
      backgroundColor: Colors.transparent,
      extendBody: true,
      body: Stack(
        children: [
          const Positioned.fill(child: GalaxyBackground()),
          SafeArea(
            bottom: false,
            child: _BranchFade(
              index: navigationShell.currentIndex,
              child: navigationShell,
            ),
          ),
        ],
      ),
      bottomNavigationBar: _GlassNavBar(navigationShell: navigationShell),
      ),
    );
  }
}

class _GlassNavBar extends StatelessWidget {
  final StatefulNavigationShell navigationShell;
  const _GlassNavBar({required this.navigationShell});

  @override
  Widget build(BuildContext context) {
    final index = navigationShell.currentIndex;
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(12, 0, 12, 10),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: ZyBlur(
          sigma: 18,
          child: Container(
            height: 64,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Colors.white.withOpacity(0.80),
                  Colors.white.withOpacity(0.58),
                ],
              ),
              borderRadius: BorderRadius.circular(28),
              border: Border.all(color: Colors.white.withOpacity(0.85)),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF37525A).withOpacity(0.16),
                  blurRadius: 22,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: Row(
              children: [
                for (var i = 0; i < ShellPage.destinations.length; i++)
                  Expanded(
                    child: _NavItem(
                      icon: ShellPage.destinations[i]['icon'] as IconData,
                      selectedIcon:
                          ShellPage.destinations[i]['selected'] as IconData,
                      label: '${ShellPage.destinations[i]['label']}',
                      selected: i == index,
                      onTap: () {
                        if (i == 0) notifyAppDataChanged();
                        navigationShell.goBranch(i,
                            initialLocation: i == index);
                      },
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _NavItem({
    required this.icon,
    required this.selectedIcon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = selected ? Zc.accent : Zc.text3;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: Tooltip(
        message: label,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(20),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 7),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(selected ? selectedIcon : icon, size: 21, color: color),
                const SizedBox(height: 2),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 9.5,
                    color: color,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 分支切换：极轻微上移，不使用透明度，避免透明页面叠层串画
class _BranchFade extends StatefulWidget {
  final int index;
  final Widget child;
  const _BranchFade({required this.index, required this.child});

  @override
  State<_BranchFade> createState() => _BranchFadeState();
}

class _BranchFadeState extends State<_BranchFade>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 240), value: 1);

  @override
  void didUpdateWidget(_BranchFade oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.index != widget.index) {
      _c.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.of(context).disableAnimations ||
        AppSettings.instance.minimalTheme) {
      return widget.child;
    }
    return AnimatedBuilder(
      animation: _c,
      child: widget.child,
      builder: (context, child) {
        final v = Curves.easeOutCubic.transform(_c.value);
        return Transform.translate(
          offset: Offset(0, 6 * (1 - v)),
          child: child,
        );
      },
    );
  }
}
