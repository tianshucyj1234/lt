import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../settings/app_settings.dart';
import '../theme/zc.dart';

/// 知忆核心：珍珠水晶球 + 金色心形线 + 缓慢轨道与呼吸
class ZhiyiCore extends StatefulWidget {
  final double size;
  final bool onDark;
  final bool busy;

  const ZhiyiCore({
    super.key,
    this.size = 170,
    this.onDark = false,
    this.busy = false,
  });

  @override
  State<ZhiyiCore> createState() => _ZhiyiCoreState();
}

class _ZhiyiCoreState extends State<ZhiyiCore>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(
        vsync: this, duration: const Duration(seconds: 7));
    if (!AppSettings.instance.minimalTheme) _c.repeat();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.of(context).disableAnimations ||
        AppSettings.instance.minimalTheme;
    Widget paint(double t) => SizedBox(
          width: widget.size,
          height: widget.size,
          child: CustomPaint(
            painter: _ZhiyiCorePainter(t, widget.onDark, widget.busy),
          ),
        );
    if (reduce) return paint(0);
    return AnimatedBuilder(
      animation: _c,
      builder: (_, __) => paint(_c.value),
    );
  }
}

class _ZhiyiCorePainter extends CustomPainter {
  final double t;
  final bool onDark;
  final bool busy;
  _ZhiyiCorePainter(this.t, this.onDark, this.busy);

  Path _heart(Offset c, double r) {
    final p = Path();
    for (var i = 0; i <= 72; i++) {
      final a = i / 72 * math.pi * 2;
      final x = 16 * math.pow(math.sin(a), 3).toDouble();
      final y = -(13 * math.cos(a) -
          5 * math.cos(2 * a) -
          2 * math.cos(3 * a) -
          math.cos(4 * a));
      final o = c + Offset(x * r / 17, y * r / 17);
      if (i == 0) {
        p.moveTo(o.dx, o.dy);
      } else {
        p.lineTo(o.dx, o.dy);
      }
    }
    p.close();
    return p;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final r = size.width * 0.255;

    // 体积光
    final glowColor = onDark ? const Color(0xFFB8B2FF) : Zc.accent;
    canvas.drawCircle(
      c,
      size.width * 0.52,
      Paint()
        ..shader = RadialGradient(
          colors: [
            glowColor.withOpacity(onDark ? 0.26 : 0.14),
            (onDark ? const Color(0xFF8CB6FF) : Zc.cyan)
                .withOpacity(onDark ? 0.10 : 0.06),
            Colors.transparent,
          ],
          stops: const [0.0, 0.55, 1.0],
        ).createShader(Rect.fromCircle(center: c, radius: size.width * 0.52)),
    );

    // 透视轨道
    for (var i = 0; i < 3; i++) {
      canvas.save();
      canvas.translate(c.dx, c.dy);
      canvas.scale(1, 0.34);
      canvas.drawCircle(
        Offset.zero,
        r * (1.85 + i * 0.38),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.9
          ..color = (onDark ? Colors.white : Zc.gold)
              .withOpacity(onDark ? 0.10 + i * 0.025 : 0.18 + i * 0.04),
      );
      canvas.restore();
    }

    // 旋转金/紫环弧
    for (var i = 0; i < 2; i++) {
      final angle = t * math.pi * 2 * (i == 0 ? 1 : -0.55) + i * 1.4;
      final rr = r * (i == 0 ? 1.62 : 1.98);
      canvas.save();
      canvas.translate(c.dx, c.dy);
      canvas.rotate(angle);
      canvas.drawArc(
        Rect.fromCircle(center: Offset.zero, radius: rr),
        0,
        math.pi * 1.15,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = 1.25
          ..color = (i == 0 ? Zc.gold : Zc.accent2)
              .withOpacity(onDark ? 0.66 : 0.45),
      );
      canvas.restore();
    }

    // 轨道光点
    for (var i = 0; i < 7; i++) {
      final a = t * math.pi * 2 * (i.isEven ? 1 : -0.5) + i * 0.9;
      final rr = r * (1.85 + (i % 3) * 0.32);
      final p = c + Offset(math.cos(a) * rr, math.sin(a) * rr * 0.34);
      canvas.drawCircle(
        p,
        1.4,
        Paint()
          ..color = (i % 2 == 0 ? Zc.gold : Zc.accent2).withOpacity(0.72)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.5),
      );
    }

    // 珍珠水晶球
    final pulse = 1 + 0.035 * math.sin(t * math.pi * 2);
    final pr = r * pulse;
    canvas.drawCircle(
      c,
      pr,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.35, -0.40),
          radius: 1.05,
          colors: onDark
              ? [
                  Colors.white,
                  const Color(0xFFEFF9FF),
                  const Color(0xFFBBD8F2).withOpacity(0.86),
                  const Color(0xFF8EA7D9).withOpacity(0.30),
                  Colors.transparent,
                ]
              : [
                  Colors.white,
                  const Color(0xFFF7FCFD),
                  const Color(0xFFD5ECF0),
                  const Color(0xFFB1D5DC).withOpacity(0.75),
                  const Color(0xFF8BB8C2).withOpacity(0.18),
                ],
          stops: const [0.0, 0.26, 0.58, 0.86, 1.0],
        ).createShader(Rect.fromCircle(center: c, radius: pr)),
    );

    // 细金边
    canvas.drawCircle(
      c,
      pr,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0
        ..color = (onDark ? Colors.white : Colors.white).withOpacity(0.72),
    );

    // 金色心形（品牌记忆点）
    final heart = _heart(c + Offset(0, pr * 0.03), pr * 0.60);
    canvas.drawPath(
      heart,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeJoin = StrokeJoin.round
        ..color = Zc.gold.withOpacity(0.15)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
    );
    canvas.drawPath(
      heart,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.7
        ..strokeJoin = StrokeJoin.round
        ..color = (onDark ? const Color(0xFFE7D39B) : Zc.gold)
            .withOpacity(0.95),
    );

    // 球面高光反射
    canvas.save();
    canvas.translate(c.dx - pr * 0.28, c.dy - pr * 0.36);
    canvas.rotate(-0.65);
    canvas.drawOval(
      Rect.fromCenter(center: Offset.zero, width: pr * 0.62, height: pr * 0.22),
      Paint()
        ..color = Colors.white.withOpacity(onDark ? 0.30 : 0.55)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
    );
    canvas.restore();

    // 微妙内环
    canvas.drawCircle(
      c,
      pr * 0.80,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.7
        ..color = Zc.accent2.withOpacity(onDark ? 0.38 : 0.22),
    );
  }

  @override
  bool shouldRepaint(_ZhiyiCorePainter old) =>
      old.t != t || old.onDark != onDark || old.busy != busy;
}
