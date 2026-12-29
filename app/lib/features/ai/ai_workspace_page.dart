import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/ai/ai_draft.dart';
import '../../core/canvas/canvas_service.dart';
import '../../core/settings/app_settings.dart';
import '../../core/theme/zc.dart';
import '../../core/ui/holo_panel.dart';
import '../../core/ui/galaxy_background.dart';
import '../../widgets/zc_widgets.dart';
import '../canvas/canvas_page.dart';
import 'ai_workbench_panel.dart';

/// AI 工作台：左侧会话、中央对话、右侧记忆轨迹（宽屏三栏；手机用抽屉）
/// 进入时单独播放一次“界面显现”动画（与开屏动画无关）
class AiWorkspacePage extends StatefulWidget {
  const AiWorkspacePage({super.key});

  @override
  State<AiWorkspacePage> createState() => _AiWorkspacePageState();
}

class _AiWorkspacePageState extends State<AiWorkspacePage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _enter = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1600))
    ..forward();
  List<String> _sessions = const [];
  List<Map<String, Object?>> _trajectory = const [];

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.of(context).disableAnimations ||
        AppSettings.instance.minimalTheme) {
      if (_enter.value < 1) _enter.value = 1;
    }
  }

  @override
  void dispose() {
    _enter.dispose();
    super.dispose();
  }

  double _seg(double t, double a, double b) {
    if (t <= a) return 0;
    if (t >= b) return 1;
    final v = (t - a) / (b - a);
    return Curves.easeOutCubic.transform(v);
  }

  Future<void> _refresh() async {
    try {
      final sp = await SharedPreferences.getInstance();
      final raw = sp.getString('zy_ai_workbench_messages');
      final sessions = <String>[];
      if (raw != null) {
        final list = jsonDecode(raw);
        if (list is List) {
          for (final e in list) {
            if (e is Map && '${e['role']}' == 'user') {
              final t = '${e['text'] ?? ''}'.trim();
              if (t.isNotEmpty) sessions.add(t);
            }
          }
        }
      }
      final board = CanvasService.ensureAiBoard();
      final nodes = CanvasService.nodes(board).reversed.take(12).toList();
      if (!mounted) return;
      setState(() {
        _sessions = sessions.reversed.take(8).toList();
        _trajectory = nodes.map((e) => Map<String, Object?>.from(e)).toList();
      });
    } catch (_) {}
  }

  void _useSession(String q) {
    AiDraft.set(q);
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('已填入对话输入框，可编辑后发送')));
    final sc = Scaffold.maybeOf(context);
    if (sc != null && sc.isDrawerOpen) sc.closeDrawer();
  }

  void _openCanvas() {
    final id = CanvasService.ensureAiBoard();
    Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => CanvasPage(boardId: id, boardName: 'AI 任务流')));
  }

  Widget _sessionPanel() {
    return HoloPanel(
      blur: true,
      padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            const Expanded(
              child: Text('会话',
                  style: TextStyle(
                      fontSize: 14, fontWeight: FontWeight.w600)),
            ),
            IconButton(
              tooltip: '刷新',
              onPressed: _refresh,
              icon: const Icon(Icons.refresh, size: 17, color: Zc.text3),
            ),
          ]),
          const Text('最近对话', style: TextStyle(fontSize: 10.5, color: Zc.text3)),
          const SizedBox(height: 8),
          Expanded(
            child: _sessions.isEmpty
                ? const Align(
                    alignment: Alignment.topLeft,
                    child: Text('还没有会话。说点什么，知忆会记住。',
                        style: TextStyle(
                            fontSize: 11.5, height: 1.6, color: Zc.text3)),
                  )
                : ListView.separated(
                    itemCount: _sessions.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 6),
                    itemBuilder: (context, i) {
                      final q = _sessions[i];
                      return InkWell(
                        onTap: () => _useSession(q),
                        borderRadius: BorderRadius.circular(12),
                        child: Container(
                          padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.44),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                                color: Colors.white.withOpacity(0.68)),
                          ),
                          child: Row(children: [
                            const Icon(Icons.chat_bubble_outline,
                                size: 13, color: Zc.accent),
                            const SizedBox(width: 7),
                            Expanded(
                              child: Text(q,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      fontSize: 11.5,
                                      height: 1.4,
                                      color: Zc.text)),
                            ),
                          ]),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _trajectoryPanel() {
    return HoloPanel(
      blur: true,
      padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            const Expanded(
              child: Text('记忆轨迹',
                  style: TextStyle(
                      fontSize: 14, fontWeight: FontWeight.w600)),
            ),
            IconButton(
              tooltip: '打开任务画布',
              onPressed: _openCanvas,
              icon: const Icon(Icons.account_tree_outlined,
                  size: 18, color: Zc.accent),
            ),
          ]),
          const Text('AI 任务流', style: TextStyle(fontSize: 10.5, color: Zc.text3)),
          const SizedBox(height: 8),
          Expanded(
            child: _trajectory.isEmpty
                ? const Align(
                    alignment: Alignment.topLeft,
                    child: Text('对话与行动会在这个面板里慢慢长出轨迹。',
                        style: TextStyle(
                            fontSize: 11.5, height: 1.6, color: Zc.text3)),
                  )
                : ListView.separated(
                    itemCount: _trajectory.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, i) {
                      final n = _trajectory[i];
                      final ts = (n['created_ts'] as int?) ?? 0;
                      final answer = '${n['title'] ?? ''}' == 'AI 回答';
                      return InkWell(
                        onTap: _openCanvas,
                        borderRadius: BorderRadius.circular(12),
                        child: Container(
                          padding: const EdgeInsets.fromLTRB(10, 8, 10, 9),
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.42),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                                color: Colors.white.withOpacity(0.68)),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                  answer
                                      ? Icons.auto_awesome
                                      : Icons.lightbulb_outline,
                                  size: 14,
                                  color: answer ? Zc.gold : Zc.accent),
                              const SizedBox(width: 7),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('${n['title'] ?? ''}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w600)),
                                    const SizedBox(height: 2),
                                    Text('${n['body'] ?? ''}',
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                            fontSize: 10.5,
                                            height: 1.4,
                                            color: Zc.text2)),
                                    const SizedBox(height: 3),
                                    Text(
                                        DateFormat('MM-dd HH:mm').format(
                                            DateTime.fromMillisecondsSinceEpoch(
                                                ts)),
                                        style: const TextStyle(
                                            fontSize: 9.5, color: Zc.text3)),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _centerPanel({required bool compact}) {
    return HoloPanel(
      blur: true,
      padding: EdgeInsets.zero,
      child: SingleChildScrollView(
        child: AiWorkbenchPanel(compact: compact, onChanged: _refresh),
      ),
    );
  }

  Widget _content(BoxConstraints c, double t) {
    final wide = c.maxWidth >= 900;
    final leftV = _seg(t, 0.06, 0.52);
    final centerV = _seg(t, 0.10, 0.66);
    final rightV = _seg(t, 0.34, 0.88);
    if (!wide) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(10, 6, 10, 10),
        child: Opacity(
          opacity: 0.45 + 0.55 * centerV,
          child: Transform.scale(
            scale: 0.97 + 0.03 * centerV,
            child: _centerPanel(compact: c.maxWidth < 620),
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
      child: SizedBox(
        height: c.maxHeight - 20,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: 208,
              child: Opacity(
                opacity: leftV,
                child: Transform.translate(
                  offset: Offset(-24 * (1 - leftV), 0),
                  child: _sessionPanel(),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Opacity(
                opacity: 0.35 + 0.65 * centerV,
                child: Transform.scale(
                  scale: 0.975 + 0.025 * centerV,
                  child: _centerPanel(compact: false),
                ),
              ),
            ),
            const SizedBox(width: 12),
            SizedBox(
              width: 252,
              child: ClipRect(
                child: Transform.translate(
                  offset: Offset(252 * (1 - rightV), 0),
                  child: _trajectoryPanel(),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final wide = (MediaQuery.maybeOf(context)?.size.width ?? 1200) >= 900;
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: const Text('AI 工作台'),
        actions: [
          if (!wide)
            Builder(
              builder: (ctx) => IconButton(
                tooltip: '会话',
                onPressed: () => Scaffold.of(ctx).openDrawer(),
                icon: const Icon(Icons.forum_outlined, size: 20),
              ),
            ),
          if (!wide)
            Builder(
              builder: (ctx) => IconButton(
                tooltip: '记忆轨迹',
                onPressed: () => Scaffold.of(ctx).openEndDrawer(),
                icon: const Icon(Icons.account_tree_outlined, size: 20),
              ),
            ),
          const SizedBox(width: 4),
        ],
      ),
      drawer: wide
          ? null
          : Drawer(
              width: 310,
              backgroundColor: Colors.transparent,
              child: SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: _sessionPanel(),
                ),
              ),
            ),
      endDrawer: wide
          ? null
          : Drawer(
              width: 310,
              backgroundColor: Colors.transparent,
              child: SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: _trajectoryPanel(),
                ),
              ),
            ),
      body: AnimatedBuilder(
        animation: _enter,
        builder: (context, _) {
          final t = _enter.value;
          final e = Curves.easeOutCubic.transform(t);
          final scrim = (1 - _seg(t, 0.0, 0.68)) * 0.88;
          return Stack(
            children: [
              const Positioned.fill(child: GalaxyBackground(animate: true)),
              Positioned.fill(
                child: IgnorePointer(
                  child: CustomPaint(painter: _WorkspaceNetPainter(t)),
                ),
              ),
              Positioned.fill(
                child: ClipRect(
                  child: Transform.scale(
                    scale: 1.035 - 0.035 * e,
                    child: Transform.translate(
                      offset: Offset(0, 10 * (1 - e)),
                      child: LayoutBuilder(
                        builder: (context, c) => _content(c, t),
                      ),
                    ),
                  ),
                ),
              ),
              if (scrim > 0.001)
                Positioned.fill(
                  child: IgnorePointer(
                    child: ColoredBox(
                        color: const Color(0xFF050814).withOpacity(scrim)),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// 显现动画中的记忆节点：缓慢连接、柔光、轻粒子
class _WorkspaceNetPainter extends CustomPainter {
  final double t;
  _WorkspaceNetPainter(this.t);

  @override
  void paint(Canvas canvas, Size size) {
    final e = Curves.easeOutCubic.transform(t);
    final c = Offset(size.width / 2, size.height * 0.42);
    canvas.drawCircle(
      c,
      size.width * 0.46,
      Paint()
        ..shader = RadialGradient(colors: [
          Colors.white.withOpacity(0.55 * e),
          Zc.accent.withOpacity(0.10 * e),
          Colors.transparent,
        ], stops: const [0.0, 0.42, 1.0])
            .createShader(Rect.fromCircle(center: c, radius: size.width * 0.46)),
    );
    final rnd = math.Random(12);
    final nodes = <Offset>[
      c + Offset(-size.width * 0.34, -size.height * 0.20),
      c + Offset(-size.width * 0.26, size.height * 0.26),
      c + Offset(size.width * 0.29, -size.height * 0.24),
      c + Offset(size.width * 0.36, size.height * 0.20),
      c + Offset(size.width * 0.05, size.height * 0.36),
      c + Offset(-size.width * 0.06, -size.height * 0.34),
    ];
    final positions = <Offset>[];
    for (var i = 0; i < nodes.length; i++) {
      final v = _seg(t, 0.24 + i * 0.05, 0.54 + i * 0.05);
      positions.add(Offset.lerp(c, nodes[i], v)!);
    }
    for (var i = 0; i < positions.length; i++) {
      final p = positions[i];
      final path = Path()
        ..moveTo(c.dx, c.dy)
        ..quadraticBezierTo((c.dx + p.dx) / 2 + (i.isEven ? 26 : -26),
            (c.dy + p.dy) / 2, p.dx, p.dy);
      try {
        final m = path.computeMetrics().first;
        final drawPath = m.extractPath(0, m.length * _seg(t, 0.28 + i * 0.05, 0.72 + i * 0.04));
        canvas.drawPath(
            drawPath,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 0.9
              ..color = (i.isEven ? Zc.gold : Zc.accent).withOpacity(0.22 * e));
      } catch (_) {}
      canvas.drawCircle(
        p,
        2.2 + rnd.nextDouble(),
        Paint()
          ..color = (i.isEven ? Zc.gold : Zc.accent2).withOpacity(0.46 * e)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.5),
      );
    }
    for (var i = 0; i < 26; i++) {
      final p = Offset(rnd.nextDouble() * size.width,
          rnd.nextDouble() * size.height);
      canvas.drawCircle(
        p,
        0.5 + rnd.nextDouble() * 1.0,
        Paint()
          ..color = Colors.white.withOpacity(0.35 * e)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 0.5),
      );
    }
  }

  double _seg(double v, double a, double b) {
    if (v <= a) return 0;
    if (v >= b) return 1;
    return Curves.easeOutCubic.transform((v - a) / (b - a));
  }

  @override
  bool shouldRepaint(_WorkspaceNetPainter old) => old.t != t;
}
