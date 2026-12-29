import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/db/zy_db.dart';
import '../../core/settings/app_settings.dart';
import '../../core/theme/zc.dart';
import '../../core/ui/ai_core.dart';
import '../../core/ui/holo_chart.dart';
import '../../core/ui/holo_panel.dart';
import '../../core/undo/undo_service.dart';
import '../canvas/boards_page.dart';
import '../onboarding/onboarding_page.dart';
import '../chat/chat_page.dart';
import '../report/report_page.dart';
import '../search/command_palette_page.dart';
import '../todo/todo_page.dart';

/// 工作台：AI 核心 + 对话/画布入口 + 数据分析
class WorkbenchPage extends StatefulWidget {
  const WorkbenchPage({super.key});

  @override
  State<WorkbenchPage> createState() => _WorkbenchPageState();
}

class _WorkbenchPageState extends State<WorkbenchPage> {
  final _q = TextEditingController();
  List<int> _week = List<int>.filled(7, 0);
  List<int> _weekMem = List<int>.filled(7, 0);
  int _events = 0, _memories = 0, _todos = 0, _proc = 0, _need = 0;

  @override
  void initState() {
    super.initState();
    _load();
    UndoService.instance.addListener(_load);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) OnboardingPage.maybeShow(context);
    });
  }

  @override
  void dispose() {
    UndoService.instance.removeListener(_load);
    _q.dispose();
    super.dispose();
  }

  void _load() {
    final raw = ZyDb.instance.raw;
    if (raw == null) return;
    final repo = ZyDb.instance.repoId;
    int count(String sql, List<Object?> args) {
      try {
        final rs = raw.select(sql, args);
        return (rs.first['c'] as int?) ?? 0;
      } catch (_) {
        return 0;
      }
    }

    final now = DateTime.now();
    final week = <int>[];
    final weekMem = <int>[];
    for (var i = 6; i >= 0; i--) {
      final day = DateTime(now.year, now.month, now.day)
          .subtract(Duration(days: i));
      week.add(count(
          'SELECT COUNT(*) c FROM events WHERE repo_id=? AND ts>=? AND ts<?',
          [repo, day.millisecondsSinceEpoch,
           day.add(const Duration(days: 1)).millisecondsSinceEpoch]));
      weekMem.add(count(
          "SELECT COUNT(*) c FROM memory_items WHERE repo_id=? AND status='active' AND ts>=? AND ts<?",
          [repo, day.millisecondsSinceEpoch,
           day.add(const Duration(days: 1)).millisecondsSinceEpoch]));
    }
    setState(() {
      _week = week;
      _weekMem = weekMem;
      _events = count(
          'SELECT COUNT(*) c FROM events WHERE repo_id=?', [repo]);
      _memories = count(
          "SELECT COUNT(*) c FROM memory_items WHERE repo_id=? AND status='active'",
          [repo]);
      _todos = count(
          'SELECT COUNT(*) c FROM todos WHERE repo_id=? AND done=0', [repo]);
      _proc = count(
          "SELECT COUNT(*) c FROM inbox_cards WHERE repo_id=? AND state='processed'",
          [repo]);
      _need = count(
          "SELECT COUNT(*) c FROM inbox_cards WHERE repo_id=? AND state='needs_review'",
          [repo]);
    });
  }

  Future<void> _ask() async {
    final q = _q.text.trim();
    _q.clear();
    await Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => ChatPage(initialQuery: q)));
    _load();
  }

  void _push(Widget page) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
  }

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 420;
    final processedRatio = (_proc + _need) == 0 ? 0.0 : _proc / (_proc + _need);
    final main = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('知忆',
                  style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 2,
                      shadows: [
                        Shadow(color: Color(0x886F8BFF), blurRadius: 18),
                      ])),
              SizedBox(height: 2),
              Text('第二大脑 · 自动化中枢',
                  style: TextStyle(fontSize: 11.5, color: Zc.text2)),
            ],
          ),
          const Spacer(),
          if (AppSettings.instance.localOnly && !compact)
            const HoloBadge('仅本地模式', color: Zc.ok),
          IconButton(
            tooltip: '搜索 / 命令',
            onPressed: () => _push(const CommandPalettePage()),
            icon: const Icon(Icons.search, size: 21, color: Zc.text2),
          ),
        ]),
        const SizedBox(height: 14),
        HoloPanel(
          highlight: true,
          blur: true,
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
          child: Column(
            children: [
              const AiCore(size: 128),
              const SizedBox(height: 6),
              const Text('问一句，或把东西丢进来',
                  style: TextStyle(fontSize: 13, color: Zc.text2)),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(
                  child: TextField(
                    controller: _q,
                    onSubmitted: (_) => _ask(),
                    style: const TextStyle(fontSize: 14, color: Zc.text),
                    decoration: InputDecoration(
                      hintText: '基于本地记忆提问，回答带原文出处…',
                      hintStyle:
                          const TextStyle(fontSize: 12.5, color: Zc.text3),
                      filled: true,
                      fillColor: Colors.white.withOpacity(0.05),
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 12),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(999),
                        borderSide: const BorderSide(color: Zc.line),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(999),
                        borderSide: const BorderSide(color: Zc.line),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  onPressed: _ask,
                  icon: const Icon(Icons.send, size: 18),
                ),
              ]),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Wrap(spacing: 10, runSpacing: 10, children: [
          OutlinedButton.icon(
              onPressed: () => context.go('/inbox'),
              icon: const Icon(Icons.inbox_outlined, size: 16),
              label: const Text('收件箱')),
          OutlinedButton.icon(
              onPressed: () => context.go('/memory'),
              icon: const Icon(Icons.stacked_line_chart_outlined, size: 16),
              label: const Text('记忆')),
          OutlinedButton.icon(
              onPressed: () => context.go('/automation'),
              icon: const Icon(Icons.auto_fix_high_outlined, size: 16),
              label: const Text('自动化')),
          OutlinedButton.icon(
              onPressed: () => _push(const TodoPage()),
              icon: const Icon(Icons.checklist_outlined, size: 16),
              label: const Text('待办')),
          OutlinedButton.icon(
              onPressed: () => _push(const ReportPage()),
              icon: const Icon(Icons.summarize_outlined, size: 16),
              label: const Text('简报')),
        ]),
        const SizedBox(height: 16),
        Row(children: [
          Expanded(
              child: _metric('事件', _events, Zc.cyan, Icons.bolt_outlined)),
          const SizedBox(width: 10),
          Expanded(
              child: _metric('记忆', _memories, Zc.accent, Icons.psychology_outlined)),
          const SizedBox(width: 10),
          Expanded(
              child: _metric('待办', _todos, Zc.warn, Icons.checklist_outlined)),
        ]),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(
            child: HoloPanel(
              onTap: () => _push(const ChatPage()),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.forum_outlined, color: Zc.accent, size: 22),
                  SizedBox(height: 10),
                  Text('对话',
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                  SizedBox(height: 4),
                  Text('可溯源问答，回答带来源引用',
                      style: TextStyle(fontSize: 11, color: Zc.text2)),
                ],
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: HoloPanel(
              onTap: () => _push(const BoardsPage()),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.dashboard_customize_outlined,
                      color: Zc.cyan, size: 22),
                  SizedBox(height: 10),
                  Text('画布',
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                  SizedBox(height: 4),
                  Text('主题 / 观点 / 素材，可融合、关联',
                      style: TextStyle(fontSize: 11, color: Zc.text2)),
                ],
              ),
            ),
          ),
        ]),
      ],
    );

    final side = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        HoloPanel(
          blur: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('数据分析',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
              const SizedBox(height: 4),
              const Text('近 7 天新增事件',
                  style: TextStyle(fontSize: 11, color: Zc.text2)),
              const SizedBox(height: 10),
              MiniBars(values: _week),
              const SizedBox(height: 14),
              const Text('近 7 天新增记忆',
                  style: TextStyle(fontSize: 11, color: Zc.text2)),
              const SizedBox(height: 10),
              MiniBars(values: _weekMem),
            ],
          ),
        ),
        const SizedBox(height: 12),
        HoloPanel(
          blur: true,
          child: Row(
            children: [
              RingStat(value: processedRatio.toDouble(), label: '已整理'),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('已整理 $_proc',
                        style: const TextStyle(fontSize: 13)),
                    const SizedBox(height: 4),
                    Text('需确认 $_need',
                        style: const TextStyle(fontSize: 12, color: Zc.text2)),
                    const SizedBox(height: 4),
                    const Text('收件箱处理情况',
                        style: TextStyle(fontSize: 10.5, color: Zc.text3)),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        HoloPanel(
          blur: true,
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('数据都在本机',
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
              const SizedBox(height: 6),
              const Text('应用私有目录 · API Key 经 Keystore 加密 · 默认不上传',
                  style: TextStyle(fontSize: 11, height: 1.5, color: Zc.text2)),
              const SizedBox(height: 10),
              OutlinedButton(
                onPressed: () => context.go('/me'),
                child: const Text('隐私与设置', style: TextStyle(fontSize: 12)),
              ),
            ],
          ),
        ),
      ],
    );

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        bottom: false,
        child: LayoutBuilder(
          builder: (context, c) {
            final wide = c.maxWidth >= 700;
            return Stack(
              children: [
                Positioned.fill(
                  child: IgnorePointer(
                    child: _ModuleLinks(wide: wide),
                  ),
                ),
                SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 110),
                  child: wide
                      ? Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(child: main),
                            const SizedBox(width: 18),
                            SizedBox(width: 300, child: side),
                          ],
                        )
                      : Column(children: [main, const SizedBox(height: 18), side]),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _metric(String label, int value, Color color, IconData icon) {
    return HoloPanel(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(height: 6),
          Text('$value',
              style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
          Text(label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 10.5, color: Zc.text3)),
        ],
      ),
    );
  }
}


/// 模块之间的神经光线（工作台装饰层，不拦截点击）
class _ModuleLinks extends StatefulWidget {
  final bool wide;
  const _ModuleLinks({required this.wide});

  @override
  State<_ModuleLinks> createState() => _ModuleLinksState();
}

class _ModuleLinksState extends State<_ModuleLinks>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(seconds: 16))
    ..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.of(context).disableAnimations) {
      return CustomPaint(
        painter: _ModuleLinksPainter(wide: widget.wide, t: 0),
      );
    }
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) => CustomPaint(
        painter: _ModuleLinksPainter(wide: widget.wide, t: _c.value),
      ),
    );
  }
}

class _ModuleLinksPainter extends CustomPainter {
  final bool wide;
  final double t;
  _ModuleLinksPainter({required this.wide, required this.t});

  Offset _bezier(Offset p0, Offset p1, Offset p2, Offset p3, double u) {
    final v = 1 - u;
    return p0 * (v * v * v) +
        p1 * (3 * v * v * u) +
        p2 * (3 * v * u * u) +
        p3 * (u * u * u);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final top = Offset(w * 0.5, h * 0.20);
    final targets = [
      Offset(w * 0.16, h * 0.48),
      Offset(w * 0.5, h * 0.56),
      if (wide) Offset(w * 0.84, h * 0.46) else Offset(w * 0.82, h * 0.80),
    ];
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.9
      ..color = const Color(0xFF6F8BFF).withOpacity(0.16)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.0);
    for (var i = 0; i < targets.length; i++) {
      final target = targets[i];
      final p1 = Offset(top.dx, top.dy + 80);
      final p2 = Offset(target.dx, target.dy - 80);
      final path = Path()
        ..moveTo(top.dx, top.dy)
        ..cubicTo(p1.dx, p1.dy, p2.dx, p2.dy, target.dx, target.dy);
      canvas.drawPath(path, paint);
      canvas.drawCircle(
          target,
          2.2,
          Paint()
            ..color = (i % 2 == 0
                    ? const Color(0xFF56E1FF)
                    : const Color(0xFF9B7BFF))
                .withOpacity(0.35));
      // 沿神经线流动的数据光点
      for (var j = 0; j < 2; j++) {
        final u = (t * 0.7 + j * 0.24 + i * 0.11) % 1.0;
        final p = _bezier(top, p1, p2, target, u);
        canvas.drawCircle(
          p,
          1.6,
          Paint()
            ..color = (j == 0
                    ? const Color(0xFF8CB4FF)
                    : const Color(0xFFB69BFF))
                .withOpacity(0.75 - u * 0.35)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.5),
        );
      }
    }
  }

  @override
  bool shouldRepaint(_ModuleLinksPainter old) =>
      old.t != t || old.wide != wide;
}
