import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../core/settings/app_settings.dart';
import '../theme/zc.dart';

/// 深空背景 + 体积光 + 网格 + 粒子 + 神经网络光线 + 暗角
/// 全部用 CustomPainter 绘制（不使用实时模糊），极简主题下关闭
class HoloBackground extends StatefulWidget {
  const HoloBackground({super.key});

  @override
  State<HoloBackground> createState() => _HoloBackgroundState();
}

class _HoloBackgroundState extends State<HoloBackground>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(seconds: 28))
    ..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AppSettings.instance,
      builder: (context, _) {
        if (AppSettings.instance.minimalTheme) {
          return const ColoredBox(color: Zc.bg0);
        }
        if (MediaQuery.of(context).disableAnimations) {
          return RepaintBoundary(
            child: CustomPaint(
              size: Size.infinite,
              painter: _HoloPainter(0),
            ),
          );
        }
        return RepaintBoundary(
          child: AnimatedBuilder(
            animation: _c,
            builder: (context, _) => CustomPaint(
              size: Size.infinite,
              painter: _HoloPainter(_c.value),
            ),
          ),
        );
      },
    );
  }
}

class _HoloPainter extends CustomPainter {
  final double t;
  _HoloPainter(this.t);

  static const _points = <Offset>[
    Offset(0.10, 0.20), Offset(0.28, 0.14), Offset(0.46, 0.26),
    Offset(0.64, 0.18), Offset(0.80, 0.32), Offset(0.90, 0.16),
    Offset(0.18, 0.72), Offset(0.42, 0.62), Offset(0.66, 0.78),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;

    // 1) 深空渐变
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF0B1226), Color(0xFF070A16), Color(0xFF05070D)],
        ).createShader(rect),
    );
    // 1.5) 顶部体积光 + 底部冷色反光（电影级调色）
    canvas.drawRect(
      rect,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(0.0, -0.55),
          radius: 0.95,
          colors: [
            const Color(0xFF6F8BFF).withOpacity(0.16),
            const Color(0xFF9B7BFF).withOpacity(0.04),
            Colors.transparent,
          ],
          stops: const [0.0, 0.45, 1.0],
        ).createShader(rect),
    );
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.transparent, Color(0xFF0A1030)],
          stops: [0.72, 1.0],
        ).createShader(rect),
    );

    // 2) 两束体积光（旋转的宽渐变）
    for (var i = 0; i < 2; i++) {
      canvas.save();
      final angle = (i == 0 ? -0.35 : 0.55) + math.sin(t * math.pi * 2) * 0.04;
      canvas.translate(size.width * (i == 0 ? 0.25 : 0.78), size.height * 0.4);
      canvas.rotate(angle);
      final beam = Rect.fromCenter(
          center: Offset.zero, width: size.width * 0.30, height: size.height * 1.6);
      canvas.drawRect(
        beam,
        Paint()
          ..blendMode = BlendMode.plus
          ..shader = LinearGradient(
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
            colors: [
              Colors.transparent,
              (i == 0 ? const Color(0xFF2B4DFF) : const Color(0xFF7C4BFF))
                  .withOpacity(0.10),
              Colors.transparent,
            ],
          ).createShader(beam),
      );
      canvas.restore();
    }

    // 3) 细网格（很淡）
    final grid = Paint()
      ..color = Colors.white.withOpacity(0.022)
      ..strokeWidth = 0.6;
    const step = 44.0;
    for (double x = 0; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), grid);
    }
    for (double y = 0; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }

    // 4) 神经线（8 条缓慢摆动）
    final anchors = _points
        .map((p) => Offset(p.dx * size.width, p.dy * size.height))
        .toList();
    for (var i = 0; i < anchors.length - 1; i++) {
      final a = anchors[i];
      final b = anchors[i + 1];
      final sway = math.sin(t * math.pi * 2 + i) * 14;
      final path = Path()
        ..moveTo(a.dx, a.dy)
        ..cubicTo(a.dx + 80, a.dy + sway, b.dx - 80, b.dy - sway, b.dx, b.dy);
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.9
          ..color = const Color(0xFF6F8BFF).withOpacity(0.16)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.2),
      );
    }

    // 5) 粒子（≤ 28 个）
    for (var i = 0; i < 28; i++) {
      final px = ((i * 0.137 + t * (0.012 + (i % 3) * 0.006)) % 1.0) * size.width;
      final py = ((i * 0.211 + t * (0.008 + (i % 4) * 0.004)) % 1.0) * size.height;
      final r = 0.7 + (i % 3) * 0.35;
      final op = 0.10 + 0.10 * math.sin((t + i * 0.11) * math.pi * 2).abs();
      canvas.drawCircle(
        Offset(px, py),
        r,
        Paint()
          ..color = (i % 2 == 0 ? const Color(0xFF56E1FF) : const Color(0xFF9B7BFF))
              .withOpacity(op),
      );
    }

    // 5.5) 胶片颗粒（固定种子，静态细噪点，制造电影质感）
    final rnd = math.Random(7);
    final grain = <Offset>[];
    for (var i = 0; i < 240; i++) {
      grain.add(Offset(rnd.nextDouble() * size.width, rnd.nextDouble() * size.height));
    }
    canvas.drawPoints(
      ui.PointMode.points,
      grain,
      Paint()
        ..color = Colors.white.withOpacity(0.035)
        ..strokeWidth = 0.7,
    );

    // 6) 暗角
    canvas.drawRect(
      rect,
      Paint()
        ..shader = RadialGradient(
          center: Alignment.center,
          radius: 0.95,
          colors: [Colors.transparent, Colors.black.withOpacity(0.35)],
          stops: const [0.55, 1.0],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_HoloPainter old) => old.t != t;
}
