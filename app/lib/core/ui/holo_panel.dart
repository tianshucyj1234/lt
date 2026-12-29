import 'package:flutter/material.dart';

import '../theme/zc.dart';

/// 全息玻璃面板（表面公式 + 拉丝金属边 + 高光）
class HoloPanel extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final bool highlight;
  final double radius;

  const HoloPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
    this.highlight = false,
    this.radius = 22,
  });

  @override
  Widget build(BuildContext context) {
    final inner = Container(
      padding: padding,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
            color: highlight
                ? Zc.accent.withOpacity(0.45)
                : Colors.white.withOpacity(0.10)),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withOpacity(0.10),
            Colors.white.withOpacity(0.04),
            Zc.surf.withOpacity(0.92),
          ],
          stops: const [0.0, 0.18, 0.55],
        ),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withOpacity(0.45),
              blurRadius: 28,
              offset: const Offset(0, 12)),
          BoxShadow(
              color: Zc.accent.withOpacity(highlight ? 0.16 : 0.05),
              blurRadius: 34,
              spreadRadius: -6,
              offset: const Offset(0, 6)),
        ],
      ),
      child: child,
    );
    if (onTap == null) return inner;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: inner,
    );
  }
}

/// 小徽标
class HoloBadge extends StatelessWidget {
  final String text;
  final Color? color;
  const HoloBadge(this.text, {super.key, this.color});

  @override
  Widget build(BuildContext context) {
    final c = color ?? Zc.accent;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: c.withOpacity(0.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: c.withOpacity(0.35)),
      ),
      child: Text(text,
          style: TextStyle(fontSize: 10.5, color: c, height: 1.2)),
    );
  }
}
