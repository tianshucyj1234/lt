import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../settings/app_settings.dart';
import '../theme/zc.dart';

/// 亮色青灰星河/玻璃背景。
/// 视觉概念参考开源 galaxy_painter 的旋转星臂与珍珠星点；这里为独立实现，
/// 不复制其源码，并降低饱和度以适配亮色玻璃界面。
class GalaxyBackground extends StatefulWidget {
  final bool animate;
  const GalaxyBackground({super.key, this.animate = true});

  @override
  State<GalaxyBackground> createState() => _GalaxyBackgroundState();
}

class _GalaxyBackgroundState extends State<GalaxyBackground>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(
        vsync: this, duration: const Duration(seconds: 90));
    if (widget.animate) _c.repeat();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduce = !widget.animate ||
        MediaQuery.of(context).disableAnimations ||
        AppSettings.instance.minimalTheme;
    if (reduce) {
      return const RepaintBoundary(
        child: CustomPaint(painter: _GalaxyPainter(0), size: Size.infinite),
      );
    }
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) =>
            CustomPaint(painter: _GalaxyPainter(_c.value), size: Size.infinite),
      ),
    );
  }
}

class _GalaxyPainter extends CustomPainter {
  final double t;
  const _GalaxyPainter(this.t);

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final w = size.width;
    final h = size.height;

    // 青灰亮色基底（全屏不透明）
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFFF1F9FA),
            Color(0xFFDFEDF0),
            Color(0xFFC9DDE3),
          ],
          stops: [0.0, 0.55, 1.0],
        ).createShader(rect),
    );

    // 柔光体积云
    void glow(Offset c, double r, Color color, [double a = 1]) {
      canvas.drawCircle(
        c,
        r,
        Paint()
          ..shader = RadialGradient(colors: [
            color.withOpacity(a),
            color.withOpacity(0),
          ]).createShader(Rect.fromCircle(center: c, radius: r)),
      );
    }

    glow(Offset(w * 0.16, h * 0.10), w * 0.65, Colors.white, 0.72);
    glow(Offset(w * 0.86, h * 0.14), w * 0.42, const Color(0xFFD9D3F0), 0.38);
    glow(Offset(w * 0.63, h * 0.90), w * 0.55, const Color(0xFFF3E7CC), 0.30);
    glow(Offset(w * 0.05, h * 0.88), w * 0.40, const Color(0xFFBFDDE4), 0.32);

    // 珍珠星河（轻微旋转星臂 + 香槟金/薰衣草尘）
    final center = Offset(w * 0.78, h * 0.20);
    final rnd = math.Random(11);
    for (var arm = 0; arm < 2; arm++) {
      for (var i = 0; i < 120; i++) {
        final f = i / 120.0;
        final radius = 14 + f * w * 0.46;
        final ang = arm * math.pi + f * math.pi * 2.2 + t * math.pi * 0.10 +
            (rnd.nextDouble() - 0.5) * 0.58;
        final p = center +
            Offset(math.cos(ang) * radius, math.sin(ang) * radius * 0.58);
        final alpha = (1 - f) * 0.22 + 0.025;
        final warm = i % 7 == 0;
        canvas.drawCircle(
          p,
          0.7 + rnd.nextDouble() * 1.2,
          Paint()
            ..color = (warm ? const Color(0xFFE5D3A2) : Colors.white)
                .withOpacity(alpha.clamp(0.02, 0.26).toDouble())
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 0.5),
        );
      }
    }

    // 星点（柔和闪烁）
    for (var i = 0; i < 74; i++) {
      final p = Offset(rnd.nextDouble() * w, rnd.nextDouble() * h);
      final tw = 0.55 + 0.45 * math.sin(t * math.pi * 2 + i * 1.7);
      final r = 0.45 + rnd.nextDouble() * 1.1;
      canvas.drawCircle(
        p,
        r,
        Paint()
          ..color = Colors.white.withOpacity(0.22 + 0.28 * tw)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 0.8),
      );
    }

    // 细金弧线（品牌细节，克制）
    final gold = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.9
      ..color = Zc.gold.withOpacity(0.20);
    canvas.save();
    canvas.translate(w * 0.5, h * 0.35);
    canvas.rotate(-0.35);
    canvas.drawArc(
      Rect.fromCenter(center: Offset.zero, width: w * 1.25, height: w * 0.50),
      math.pi * 0.08,
      math.pi * 0.84,
      false,
      gold,
    );
    canvas.restore();

    // 轻微边缘雾化（保持画面干净）
    canvas.drawRect(
      rect,
      Paint()
        ..shader = RadialGradient(
          center: Alignment.center,
          radius: 0.95,
          colors: [
            Colors.transparent,
            const Color(0xFF8FA9B1).withOpacity(0.10),
          ],
          stops: const [0.58, 1.0],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_GalaxyPainter old) => old.t != t;
}
