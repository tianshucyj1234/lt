import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../core/settings/app_settings.dart';
import '../../core/theme/zc.dart';
import '../../core/ui/zhiyi_core.dart';

/// 2 秒品牌开屏：深黑蓝星海 + 珍珠水晶核心 + 品牌/标语依次出现
class SplashPage extends StatefulWidget {
  const SplashPage({super.key});

  @override
  State<SplashPage> createState() => _SplashPageState();
}

class _SplashPageState extends State<SplashPage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1900))
    ..forward();

  bool _left = false;

  void _enterHome() {
    if (_left || !mounted) return;
    _left = true;
    context.go('/workbench');
  }

  @override
  void initState() {
    super.initState();
    _c.forward();
    Future.delayed(const Duration(milliseconds: 2150), _enterHome);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  double _seg(double t, double a, double b) {
    if (t <= a) return 0;
    if (t >= b) return 1;
    final v = (t - a) / (b - a);
    return Curves.easeOutCubic.transform(v);
  }

  @override
  Widget build(BuildContext context) {
    final brand = AppSettings.instance.homeName;
    final slogan = AppSettings.instance.homeSlogan;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: const Color(0xFF050814),
        body: AnimatedBuilder(
          animation: _c,
          builder: (context, _) {
            final t = _c.value;
            final coreIn = _seg(t, 0.04, 0.58);
            final titleIn = _seg(t, 0.42, 0.70);
            final sloganIn = _seg(t, 0.64, 0.90);
            return Stack(
              fit: StackFit.expand,
              children: [
                CustomPaint(painter: _SplashBgPainter(t)),
                Transform.scale(
                  scale: 1.04 - 0.04 * Curves.easeOutCubic.transform(t),
                  child: Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Opacity(
                          opacity: coreIn,
                          child: Transform.scale(
                            scale: 0.72 + 0.28 * coreIn,
                            child: ZhiyiCore(
                                size: 210, onDark: true),
                          ),
                        ),
                        const SizedBox(height: 18),
                        Opacity(
                          opacity: titleIn,
                          child: Transform.translate(
                            offset: Offset(0, 16 * (1 - titleIn)),
                            child: Text(
                              brand,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 38,
                                letterSpacing: 10,
                                fontWeight: FontWeight.w300,
                                color: Color(0xFFF7F5EF),
                                shadows: [
                                  Shadow(
                                      color: Color(0x66D9BA7A),
                                      blurRadius: 22),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Opacity(
                          opacity: sloganIn,
                          child: Transform.translate(
                            offset: Offset(0, 12 * (1 - sloganIn)),
                            child: Text(
                              slogan,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 14,
                                letterSpacing: 3.2,
                                color: Color(0xFFDADDF3),
                                fontWeight: FontWeight.w300,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    ),
                    ),
                  ),
                ),
                // 极细金线
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 54,
                  child: Opacity(
                    opacity: _seg(t, 0.6, 0.95) * 0.55,
                    child: Center(
                      child: Container(
                        width: 66,
                        height: 1,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(colors: [
                            Colors.transparent,
                            Zc.gold.withOpacity(0.9),
                            Colors.transparent,
                          ]),
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  top: 0,
                  right: 0,
                  child: SafeArea(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 8, right: 10),
                      child: TextButton(
                        onPressed: _enterHome,
                        child: const Text('跳过',
                            style: TextStyle(
                                fontSize: 12,
                                color: Color(0xB8FFFFFF))),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _SplashBgPainter extends CustomPainter {
  final double t;
  _SplashBgPainter(this.t);

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final c = Offset(size.width / 2, size.height / 2);
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFF050814),
            Color(0xFF0A1026),
            Color(0xFF15112E),
            Color(0xFF060913),
          ],
          stops: [0, 0.38, 0.72, 1],
        ).createShader(rect),
    );
    // 中央体积光
    canvas.drawCircle(
      c,
      size.width * 0.72,
      Paint()
        ..shader = RadialGradient(
          colors: [
            const Color(0xFFD7D2FF).withOpacity(0.17),
            const Color(0xFF8C7FD8).withOpacity(0.08),
            Colors.transparent,
          ],
          stops: const [0.0, 0.45, 1.0],
        ).createShader(Rect.fromCircle(center: c, radius: size.width * 0.72)),
    );
    final rnd = math.Random(5);
    // 记忆碎片（缓慢汇聚）
    for (var i = 0; i < 130; i++) {
      final baseA = rnd.nextDouble() * math.pi * 2;
      final baseR = rnd.nextDouble() * size.width * 0.65 + 20;
      final converge = 0.78 + (1 - t) * 0.22;
      final a = baseA + t * 0.18 * (i.isEven ? 1 : -1);
      final r = baseR * converge;
      final p = c + Offset(math.cos(a) * r, math.sin(a) * r * 0.78);
      final gold = i % 9 == 0;
      canvas.drawCircle(
        p,
        0.6 + rnd.nextDouble() * 1.3,
        Paint()
          ..color = (gold ? Zc.gold : const Color(0xFFD9E5FF))
              .withOpacity(0.16 + rnd.nextDouble() * 0.42)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 0.4),
      );
    }
    // 极淡星尘
    for (var i = 0; i < 90; i++) {
      final p = Offset(rnd.nextDouble() * size.width,
          rnd.nextDouble() * size.height);
      canvas.drawCircle(
        p,
        0.4 + rnd.nextDouble() * 0.7,
        Paint()
          ..color = Colors.white.withOpacity(0.08 + rnd.nextDouble() * 0.15),
      );
    }
    // 金色细环
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.scale(1, 0.55);
    canvas.drawCircle(
      Offset.zero,
      size.width * 0.31,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8
        ..color = Zc.gold.withOpacity(0.14 + 0.12 * t),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SplashBgPainter old) => old.t != t;
}
