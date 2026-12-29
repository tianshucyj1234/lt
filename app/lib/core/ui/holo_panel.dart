import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../settings/app_settings.dart';
import '../theme/zc.dart';

/// 全息玻璃面板：液态玻璃模糊（可选）+ 拉丝金属边 + 高光 + 低对比阴影
class HoloPanel extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final bool highlight;
  final double radius;
  final bool blur;

  const HoloPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
    this.highlight = false,
    this.radius = 22,
    this.blur = false,
  });

  @override
  Widget build(BuildContext context) {
    final borderColor = highlight
        ? Zc.accent.withOpacity(0.45)
        : Colors.white.withOpacity(0.12);
    final useBlur = blur &&
        !AppSettings.instance.minimalTheme &&
        !MediaQuery.of(context).disableAnimations;
    final gradientColors = useBlur
        ? [
            Colors.white.withOpacity(0.14),
            Colors.white.withOpacity(0.05),
            Zc.surf.withOpacity(0.58),
          ]
        : [
            Colors.white.withOpacity(0.10),
            Colors.white.withOpacity(0.04),
            Zc.surf.withOpacity(0.92),
          ];
    final shadows = [
      BoxShadow(
          color: Colors.black.withOpacity(0.45),
          blurRadius: 28,
          offset: const Offset(0, 12)),
      BoxShadow(
          color: Zc.accent.withOpacity(highlight ? 0.16 : 0.05),
          blurRadius: 34,
          spreadRadius: -6,
          offset: const Offset(0, 6)),
    ];

    final surface = Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: borderColor),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: gradientColors,
          stops: const [0.0, 0.18, 0.55],
        ),
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(
                painter: _MetalPainter(radius: radius, highlight: highlight),
              ),
            ),
          ),
          Positioned(
            top: 0,
            left: radius * 1.1,
            right: radius * 1.1,
            child: IgnorePointer(
              child: Container(
                height: 1.1,
                decoration: BoxDecoration(
                  gradient: LinearGradient(colors: [
                    Colors.transparent,
                    Colors.white.withOpacity(0.55),
                    Colors.transparent,
                  ]),
                ),
              ),
            ),
          ),
          Padding(padding: padding, child: child),
        ],
      ),
    );

    Widget panel;
    if (useBlur) {
      panel = Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius),
          boxShadow: shadows,
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(radius),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
            child: surface,
          ),
        ),
      );
    } else {
      panel = Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius),
          boxShadow: shadows,
        ),
        child: surface,
      );
    }

    if (onTap == null) return panel;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: panel,
    );
  }
}

/// 拉丝金属：细密横向拉丝 + 带高光的金属边框
class _MetalPainter extends CustomPainter {
  final double radius;
  final bool highlight;
  _MetalPainter({required this.radius, required this.highlight});

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(rect, Radius.circular(radius));
    canvas.save();
    canvas.clipRRect(rrect);
    // 左上高光（镜面反射）
    canvas.drawRect(
      rect,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.45, -0.65),
          radius: 0.95,
          colors: [
            Colors.white.withOpacity(0.13),
            Colors.transparent,
          ],
          stops: const [0.0, 0.55],
        ).createShader(rect),
    );
    final line = Paint()..strokeWidth = 0.5;
    for (double y = 0; y < size.height; y += 2.5) {
      line.color = Colors.white.withOpacity((y ~/ 2.5) % 2 == 0 ? 0.010 : 0.004);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), line);
    }
    final border = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Colors.white.withOpacity(0.55),
          Colors.white.withOpacity(0.08),
          Zc.accent.withOpacity(highlight ? 0.55 : 0.22),
          Colors.white.withOpacity(0.32),
        ],
        stops: const [0.0, 0.38, 0.7, 1.0],
      ).createShader(rect);
    canvas.drawRRect(rrect.deflate(0.7), border);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_MetalPainter old) =>
      old.highlight != highlight || old.radius != radius;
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
