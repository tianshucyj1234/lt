import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/zc.dart';

/// 7 天柱状图
class MiniBars extends StatelessWidget {
  final List<int> values;
  final double height;
  const MiniBars({super.key, required this.values, this.height = 46});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(painter: _BarsPainter(values)),
    );
  }
}

class _BarsPainter extends CustomPainter {
  final List<int> values;
  _BarsPainter(this.values);

  @override
  void paint(Canvas canvas, Size size) {
    if (values.isEmpty) return;
    final maxV = math.max(1, values.reduce(math.max));
    final gap = 5.0;
    final w = (size.width - gap * (values.length - 1)) / values.length;
    for (var i = 0; i < values.length; i++) {
      final h = (values[i] / maxV) * (size.height - 6) + 4;
      final rect = RRect.fromRectAndRadius(
        Rect.fromLTWH(i * (w + gap), size.height - h, w, h),
        const Radius.circular(3),
      );
      canvas.drawRRect(
        rect,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Zc.cyan, Zc.accent],
          ).createShader(rect),
      );
    }
  }

  @override
  bool shouldRepaint(_BarsPainter old) => old.values != values;
}

/// 环形进度
class RingStat extends StatelessWidget {
  final double value; // 0..1
  final String label;
  final double size;
  const RingStat({super.key, required this.value, required this.label, this.size = 72});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _RingPainter(value.clamp(0.0, 1.0)),
        child: Center(
          child: Text('${(value * 100).round()}%',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  final double v;
  _RingPainter(this.v);

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final r = size.width / 2 - 4;
    canvas.drawCircle(
      c, r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..color = Colors.white.withOpacity(0.08),
    );
    canvas.drawArc(
      Rect.fromCircle(center: c, radius: r),
      -math.pi / 2,
      math.pi * 2 * v,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round
        ..shader = const SweepGradient(
          colors: [Zc.accent, Zc.cyan, Zc.accent2],
        ).createShader(Rect.fromCircle(center: c, radius: r)),
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.v != v;
}
