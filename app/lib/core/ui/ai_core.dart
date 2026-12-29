import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/zc.dart';

/// 中央发光 AI 核心（径向核心 + 双旋转环 + 体积光）
class AiCore extends StatefulWidget {
  final bool busy;
  final double size;

  const AiCore({super.key, this.busy = false, this.size = 156});

  @override
  State<AiCore> createState() => _AiCoreState();
}

class _AiCoreState extends State<AiCore>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(seconds: 6))
    ..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.of(context).disableAnimations;
    if (reduce) {
      return SizedBox(
        width: widget.size,
        height: widget.size,
        child: CustomPaint(painter: _CorePainter(0, widget.busy)),
      );
    }
    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final t = _c.value;
          return CustomPaint(painter: _CorePainter(t, widget.busy));
        },
      ),
    );
  }
}

class _CorePainter extends CustomPainter {
  final double t;
  final bool busy;
  _CorePainter(this.t, this.busy);

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final r = size.width * 0.30;

    // 体积光（向外渐隐的径向）
    canvas.drawCircle(
      c,
      size.width * 0.52,
      Paint()
        ..shader = RadialGradient(colors: [
          const Color(0xFF6F8BFF).withOpacity(0.20),
          const Color(0xFF9B7BFF).withOpacity(0.06),
          Colors.transparent,
        ], stops: const [0.0, 0.6, 1.0])
            .createShader(Rect.fromCircle(center: c, radius: size.width * 0.52)),
    );

    // 椭圆轨道（透视）
    for (var i = 0; i < 3; i++) {
      canvas.save();
      canvas.translate(c.dx, c.dy);
      canvas.scale(1, 0.36);
      canvas.drawCircle(
        Offset.zero,
        r * (2.0 + i * 0.32),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.8
          ..color = Colors.white.withOpacity(0.045 + i * 0.012),
      );
      canvas.restore();
    }

    // 双旋转环
    for (var i = 0; i < 2; i++) {
      final angle = t * math.pi * 2 * (i == 0 ? 1 : -0.6) + i * 1.3;
      final rr = r * (i == 0 ? 1.55 : 1.95);
      canvas.save();
      canvas.translate(c.dx, c.dy);
      canvas.rotate(angle);
      canvas.drawArc(
        Rect.fromCircle(center: Offset.zero, radius: rr),
        0,
        math.pi * 1.25,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = 1.2
          ..color = Colors.white.withOpacity(i == 0 ? 0.22 : 0.12),
      );
      canvas.restore();
    }

    // 轨道粒子
    for (var i = 0; i < 8; i++) {
      final ang = t * math.pi * 2 * (i.isEven ? 1 : -0.55) + i * 0.78;
      final rr = r * (2.1 + (i % 3) * 0.28);
      final p = c + Offset(math.cos(ang) * rr, math.sin(ang) * rr * 0.36);
      canvas.drawCircle(
        p,
        1.5,
        Paint()
          ..color = (i.isEven
                  ? const Color(0xFF56E1FF)
                  : const Color(0xFF9B7BFF))
              .withOpacity(0.65)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.4),
      );
    }

    // 核心（径向渐变 + 呼吸）
    final pulse = 1 + 0.04 * math.sin(t * math.pi * 2);
    final coreR = r * pulse;
    canvas.drawCircle(
      c,
      coreR,
      Paint()
        ..shader = RadialGradient(colors: [
          const Color(0xFFE8F0FF),
          const Color(0xFF8FA6FF),
          const Color(0xFF6F8BFF).withOpacity(0.15),
          Colors.transparent,
        ], stops: const [0.0, 0.30, 0.70, 1.0])
            .createShader(Rect.fromCircle(center: c, radius: coreR)),
    );
  }

  @override
  bool shouldRepaint(_CorePainter old) => old.t != t || old.busy != busy;
}
