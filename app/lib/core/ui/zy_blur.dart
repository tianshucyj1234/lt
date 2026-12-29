import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../settings/app_settings.dart';

/// 统一玻璃模糊：极简主题或系统“移除动画”时自动退回静态玻璃
class ZyBlur extends StatelessWidget {
  final Widget child;
  final double sigma;
  const ZyBlur({super.key, required this.child, this.sigma = 14});

  @override
  Widget build(BuildContext context) {
    final reduce = AppSettings.instance.minimalTheme ||
        MediaQuery.of(context).disableAnimations;
    if (reduce) return child;
    return BackdropFilter(
      filter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
      child: child,
    );
  }
}
