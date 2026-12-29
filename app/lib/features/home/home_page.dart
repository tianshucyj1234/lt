import 'dart:io';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/db/zy_db.dart';
import '../../core/memory/memory_service.dart';
import '../../core/settings/app_settings.dart';
import '../../core/theme/zc.dart';
import '../../core/ui/app_refresh.dart';
import '../../core/ui/zy_blur.dart';
import '../../core/ui/exit_app.dart';
import '../../core/ui/holo_panel.dart';
import '../../core/ui/zhiyi_core.dart';
import '../../core/undo/undo_service.dart';
import '../ai/ai_workspace_page.dart';
import '../memory/organize_page.dart';
import '../onboarding/onboarding_page.dart';
import '../report/report_page.dart';
import '../search/command_palette_page.dart';
import 'home_profile_sheet.dart';
import 'memory_lens_page.dart';

/// 知忆 AI 记忆伙伴首页：青灰玻璃 / 星河背景 / 四张真实数据卡 / 极简记住入口
class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  final _input = TextEditingController();
  int _today = 0;
  int _relations = 0;
  int _warm = 0;
  int _activeDays = 0;
  bool _sending = false;
  late final AnimationController _ambient = AnimationController(
      vsync: this, duration: const Duration(seconds: 22))
    ..repeat();

  @override
  void initState() {
    super.initState();
    _load();
    WidgetsBinding.instance.addObserver(this);
    appDataRevision.addListener(_onDataChanged);
    UndoService.instance.addListener(_load);
    AppSettings.instance.addListener(_onProfile);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        // 首次启动引导由首页触发（在首帧之后，避免挡住路由）
        // ignore: use_build_context_synchronously
        OnboardingPage.maybeShow(context);
      }
    });
  }

  void _onDataChanged() {
    if (mounted) _load();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _load();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduce = MediaQuery.of(context).disableAnimations ||
        AppSettings.instance.minimalTheme;
    if (reduce) {
      _ambient.stop();
      if (_ambient.value != 0) _ambient.value = 0;
    } else if (!_ambient.isAnimating) {
      _ambient.repeat();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    appDataRevision.removeListener(_onDataChanged);
    UndoService.instance.removeListener(_load);
    AppSettings.instance.removeListener(_onProfile);
    _ambient.dispose();
    _input.dispose();
    super.dispose();
  }

  void _onProfile() {
    if (!mounted) return;
    final reduce = MediaQuery.of(context).disableAnimations ||
        AppSettings.instance.minimalTheme;
    if (reduce) {
      _ambient.stop();
      if (_ambient.value != 0) _ambient.value = 0;
    } else if (!_ambient.isAnimating) {
      _ambient.repeat();
    }
    setState(() {});
  }

  void _load() {
    final raw = ZyDb.instance.raw;
    if (raw == null) return;
    int count(String sql, List<Object?> args) {
      try {
        return (raw.select(sql, args).first['c'] as int?) ?? 0;
      } catch (_) {
        return 0;
      }
    }

    final now = DateTime.now();
    final start = DateTime(now.year, now.month, now.day);
    final repo = ZyDb.instance.repoId;
    var days = 0;
    try {
      days = raw
          .select(
              "SELECT DISTINCT date(ts/1000,'unixepoch','localtime') AS d FROM memory_items WHERE repo_id=? AND status='active'",
              [repo])
          .length;
    } catch (_) {}
    final today = count(
        "SELECT COUNT(*) c FROM memory_items WHERE repo_id=? AND status='active' AND ts>=?",
        [repo, start.millisecondsSinceEpoch]);
    final warm = count(
        "SELECT COUNT(*) c FROM memory_items WHERE repo_id=? AND status='active' AND layer='episodic'",
        [repo]);
    final tags = count('SELECT COUNT(*) c FROM tags WHERE repo_id=?', [repo]);
    final projects =
        count('SELECT COUNT(*) c FROM projects WHERE repo_id=?', [repo]);
    if (!mounted) return;
    setState(() {
      _today = today;
      _warm = warm;
      _relations = tags + projects;
      _activeDays = days;
    });
  }

  Future<void> _remember() async {
    if (_sending) return;
    final text = _input.text.trim();
    if (text.isEmpty) return;
    setState(() => _sending = true);
    try {
      final oneLine = text.replaceAll(RegExp(r'\s+'), ' ').trim();
      final title =
          oneLine.length > 26 ? '${oneLine.substring(0, 26)}…' : oneLine;
      final id = await MemoryService.save(
        layer: 'episodic',
        title: title.isEmpty ? '速记' : title,
        body: text,
      );
      await UndoService.instance.push('首页记住：$title', [
        {
          'sql': 'DELETE FROM memory_items WHERE id=? AND repo_id=?',
          'args': [id, ZyDb.instance.repoId]
        },
        {
          'sql': 'DELETE FROM embeddings WHERE memory_id=?',
          'args': [id]
        }
      ]);
      _input.clear();
      _load();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('已记住。${AppSettings.instance.homeName}会慢慢把它放进你的记忆里。')));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('没记住成功，请稍后再试')));
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _openWorkspace() async {
    await Navigator.of(context, rootNavigator: true).push(
        MaterialPageRoute(builder: (_) => const AiWorkspacePage()));
    _load();
  }

  Future<void> _openProfile() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const HomeProfileSheet(),
    );
    if (mounted) setState(() {});
  }

  Future<void> _openMenu() async {
    final nav = [
      ('收件箱', Icons.inbox_outlined, '/inbox'),
      ('记忆', Icons.stacked_line_chart_outlined, '/memory'),
      ('自动化', Icons.auto_fix_high_outlined, '/automation'),
      ('插件', Icons.extension_outlined, '/plugins'),
      ('我的', Icons.person_outline, '/me'),
    ];
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(ctx).height * 0.82),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
            child: HoloPanel(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(children: [
                      const Expanded(
                        child: Padding(
                          padding: EdgeInsets.only(left: 6),
                          child: Text('更多',
                              style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600)),
                        ),
                      ),
                      IconButton(
                        tooltip: '关闭',
                        onPressed: () => Navigator.pop(ctx),
                        icon: const Icon(Icons.close,
                            size: 20, color: Zc.text2),
                      ),
                    ]),
                    const SizedBox(height: 2),
                    ListTile(
                      leading: const Icon(Icons.auto_awesome, color: Zc.accent),
                      title: const Text('AI 工作台',
                          style: TextStyle(fontSize: 14)),
                      subtitle: const Text('对话 · 会话 · 记忆轨迹',
                          style: TextStyle(fontSize: 11, color: Zc.text2)),
                      trailing:
                          const Icon(Icons.chevron_right, color: Zc.text3),
                      onTap: () {
                        Navigator.pop(ctx);
                        _openWorkspace();
                      },
                    ),
                    ListTile(
                      leading: const Icon(Icons.search, color: Zc.text2),
                      title: const Text('搜索与命令',
                          style: TextStyle(fontSize: 14)),
                      trailing:
                          const Icon(Icons.chevron_right, color: Zc.text3),
                      onTap: () {
                        Navigator.pop(ctx);
                        Navigator.of(context).push(MaterialPageRoute(
                            builder: (_) => const CommandPalettePage()));
                      },
                    ),
                    ListTile(
                      leading: const Icon(Icons.tune, color: Zc.text2),
                      title: const Text('主页外观与名称',
                          style: TextStyle(fontSize: 14)),
                      subtitle: const Text('头像 / 背景 / 名字 / 标语',
                          style: TextStyle(fontSize: 11, color: Zc.text2)),
                      trailing:
                          const Icon(Icons.chevron_right, color: Zc.text3),
                      onTap: () {
                        Navigator.pop(ctx);
                        _openProfile();
                      },
                    ),
                    const Divider(color: Zc.line, height: 12),
                    for (final n in nav)
                      ListTile(
                        dense: true,
                        contentPadding:
                            const EdgeInsets.symmetric(horizontal: 6),
                        leading: Icon(n.$2, color: Zc.text2, size: 20),
                        title:
                            Text(n.$1, style: const TextStyle(fontSize: 13.5)),
                        trailing: const Icon(Icons.chevron_right,
                            color: Zc.text3, size: 18),
                        onTap: () {
                          Navigator.pop(ctx);
                          context.go(n.$3);
                        },
                      ),
                    const Divider(color: Zc.line, height: 12),
                    ListTile(
                      dense: true,
                      contentPadding:
                          const EdgeInsets.symmetric(horizontal: 6),
                      leading: const Icon(Icons.power_settings_new,
                          color: Zc.danger, size: 20),
                      title: const Text('退出应用',
                          style: TextStyle(fontSize: 13.5)),
                      onTap: () {
                        Navigator.pop(ctx);
                        confirmExitApp(context);
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _avatar() {
    final path = AppSettings.instance.avatarPath;
    final has = path != null && path.isNotEmpty && File(path).existsSync();
    return Container(
      width: 46,
      height: 46,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white.withOpacity(0.85), width: 1.4),
        boxShadow: [
          BoxShadow(
              color: const Color(0xFF37525A).withOpacity(0.16),
              blurRadius: 14,
              offset: const Offset(0, 5)),
        ],
      ),
      child: ClipOval(
        child: has
            ? Image.file(File(path!),
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) =>
                    Image.asset('assets/app_icon.png', fit: BoxFit.cover))
            : Image.asset('assets/app_icon.png', fit: BoxFit.cover),
      ),
    );
  }

  Widget _avatarWithEdit() {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        _avatar(),
        Positioned(
          right: -2,
          bottom: -2,
          child: Container(
            width: 18,
            height: 18,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Zc.gold,
              border: Border.all(color: Colors.white, width: 1.4),
            ),
            child: const Icon(Icons.edit, size: 10, color: Colors.white),
          ),
        ),
      ],
    );
  }

  Widget _header() {
    final name = AppSettings.instance.homeName;
    final slogan = AppSettings.instance.homeSlogan;
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 10, 8, 4),
      child: Row(children: [
        Tooltip(
          message: '点击更换头像与名称',
          child: GestureDetector(
            onTap: _openProfile,
            behavior: HitTestBehavior.opaque,
            child: _avatarWithEdit(),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: GestureDetector(
            onTap: _openProfile,
            behavior: HitTestBehavior.opaque,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 23,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 2,
                        color: Zc.text)),
                const SizedBox(height: 3),
                Text(slogan,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 11.5,
                        letterSpacing: 1.1,
                        color: Zc.text2)),
              ],
            ),
          ),
        ),
        IconButton(
          tooltip: '更多',
          onPressed: _openMenu,
          icon: const Icon(Icons.more_horiz, color: Zc.text2),
        ),
        IconButton(
          tooltip: '退出应用',
          onPressed: () => confirmExitApp(context),
          icon: const Icon(Icons.power_settings_new, color: Zc.text2),
        ),
      ]),
    );
  }

  Widget _coreBlock({required bool wide}) {
    final name = AppSettings.instance.homeName;
    return Tooltip(
      message: '进入 AI 工作台',
      child: GestureDetector(
      onTap: _openWorkspace,
      behavior: HitTestBehavior.opaque,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        ZhiyiCore(size: wide ? 190 : 168),
        const SizedBox(height: 12),
        Text('${name}核心',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
                fontSize: 19,
                letterSpacing: 2,
                fontWeight: FontWeight.w500,
                color: Zc.text)),
        const SizedBox(height: 5),
        const Text('正在整理你的记忆与善意',
            style: TextStyle(
                fontSize: 11.5, letterSpacing: 1.0, color: Zc.text2)),
        const SizedBox(height: 4),
        const Text('轻触核心 · 进入 AI 工作台',
            style: TextStyle(fontSize: 10.5, color: Zc.text3)),
      ]),
      ),
    );
  }

  Widget _card({
    required IconData icon,
    required String title,
    required String value,
    required String caption,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: _MemoryCard(
        icon: icon,
        title: title,
        value: value,
        caption: caption,
        color: color,
        onTap: onTap,
      ),
    );
  }

  Widget _narrowCards() {
    return Column(children: [
      Row(children: [
        _card(
            icon: Icons.today_outlined,
            title: '今日记忆',
            value: '$_today',
            caption: '新的记录',
            color: Zc.cyan,
            onTap: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) =>
                    const MemoryLensPage(mode: 'today', title: '今日记忆')))),
        const SizedBox(width: 12),
        _card(
            icon: Icons.hub_outlined,
            title: '人物关系',
            value: '$_relations',
            caption: '标签与项目',
            color: Zc.accent2,
            onTap: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => const OrganizePage()))),
      ]),
      const SizedBox(height: 12),
      Row(children: [
        _card(
            icon: Icons.favorite_border,
            title: '温暖瞬间',
            value: '$_warm',
            caption: '生活片段',
            color: Zc.gold,
            onTap: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) =>
                    const MemoryLensPage(mode: 'warm', title: '温暖瞬间')))),
        const SizedBox(width: 12),
        _card(
            icon: Icons.timeline,
            title: '大爱轨迹',
            value: '$_activeDays',
            caption: '活跃天数',
            color: Zc.accent,
            onTap: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => const ReportPage()))),
      ]),
    ]);
  }

  Widget _wideCenter(BoxConstraints c) {
    final w = c.maxWidth;
    final cardW = ((w - 250) / 2).clamp(160.0, 250.0).toDouble();
    const cardH = 140.0;
    return SizedBox(
      height: 296,
      child: Stack(
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: AnimatedBuilder(
                animation: _ambient,
                builder: (_, __) => CustomPaint(
                  painter: _ConstellationPainter(
                    core: Offset(w / 2, 148),
                    targets: [
                      Offset(cardW, 70),
                      Offset(cardW, 226),
                      Offset(w - cardW, 70),
                      Offset(w - cardW, 226),
                    ],
                    t: _ambient.value,
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            left: 0,
            top: 0,
            width: cardW,
            height: cardH,
            child: _MemoryCard(
                icon: Icons.today_outlined,
                title: '今日记忆',
                value: '$_today',
                caption: '新的记录',
                color: Zc.cyan,
                onTap: () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => const MemoryLensPage(
                        mode: 'today', title: '今日记忆')))),
          ),
          Positioned(
            left: 0,
            top: 156,
            width: cardW,
            height: cardH,
            child: _MemoryCard(
                icon: Icons.hub_outlined,
                title: '人物关系',
                value: '$_relations',
                caption: '标签与项目',
                color: Zc.accent2,
                onTap: () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => const OrganizePage()))),
          ),
          Positioned(
            right: 0,
            top: 0,
            width: cardW,
            height: cardH,
            child: _MemoryCard(
                icon: Icons.favorite_border,
                title: '温暖瞬间',
                value: '$_warm',
                caption: '生活片段',
                color: Zc.gold,
                onTap: () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => const MemoryLensPage(
                        mode: 'warm', title: '温暖瞬间')))),
          ),
          Positioned(
            right: 0,
            top: 156,
            width: cardW,
            height: cardH,
            child: _MemoryCard(
                icon: Icons.timeline,
                title: '大爱轨迹',
                value: '$_activeDays',
                caption: '活跃天数',
                color: Zc.accent,
                onTap: () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => const ReportPage()))),
          ),
          Center(child: _coreBlock(wide: true)),
        ],
      ),
    );
  }

  Widget _center() {
    return LayoutBuilder(builder: (context, c) {
      final wide = c.maxWidth >= 760;
      if (wide) {
        return Column(children: [
          const SizedBox(height: 16),
          _wideCenter(c),
          const SizedBox(height: 8),
        ]);
      }
      return Column(children: [
        const SizedBox(height: 16),
        _coreBlock(wide: false),
        const SizedBox(height: 24),
        _narrowCards(),
        const SizedBox(height: 8),
      ]);
    });
  }

  Widget _inputArea() {
    final name = AppSettings.instance.homeName;
    final tagline = AppSettings.instance.homeTagline;
    return Padding(
      padding: EdgeInsets.fromLTRB(
          16, 0, 16, MediaQuery.of(context).padding.bottom + 84),
      child: Column(children: [
        Text(tagline,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
                fontSize: 10.5, letterSpacing: 0.6, color: Zc.text3)),
        const SizedBox(height: 9),
        Container(
          padding: const EdgeInsets.fromLTRB(16, 4, 6, 4),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Colors.white.withOpacity(0.82),
                Colors.white.withOpacity(0.58),
              ],
            ),
            borderRadius: BorderRadius.circular(30),
            border: Border.all(color: Colors.white.withOpacity(0.90)),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF37525A).withOpacity(0.16),
                blurRadius: 24,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: Row(children: [
            Expanded(
              child: TextField(
                controller: _input,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => _remember(),
                style: const TextStyle(fontSize: 13.5, color: Zc.text),
                decoration: InputDecoration(
                  hintText: '告诉$name，你想记住什么',
                  hintStyle:
                      const TextStyle(fontSize: 12.5, color: Zc.text3),
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  filled: false,
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(vertical: 13),
                ),
              ),
            ),
            const SizedBox(width: 4),
            GestureDetector(
              onTap: _sending ? null : _remember,
              child: Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Zc.accent, Zc.accent2.withOpacity(0.9)]),
                  boxShadow: [
                    BoxShadow(
                        color: Zc.accent.withOpacity(0.25),
                        blurRadius: 10,
                        offset: const Offset(0, 4)),
                  ],
                ),
                child: _sending
                    ? const Padding(
                        padding: EdgeInsets.all(12),
                        child: CircularProgressIndicator(
                            strokeWidth: 1.8, color: Colors.white),
                      )
                    : const Icon(Icons.arrow_upward,
                        color: Colors.white, size: 19),
              ),
            ),
          ]),
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cover = AppSettings.instance.coverPath;
    final hasCover =
        cover != null && cover.isNotEmpty && File(cover).existsSync();
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(
        children: [
          if (hasCover)
            Positioned.fill(
              child: Image.file(File(cover!),
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => const SizedBox.shrink()),
            ),
          if (hasCover)
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.white.withOpacity(0.78),
                      Colors.white.withOpacity(0.52),
                      Colors.white.withOpacity(0.76),
                    ],
                  ),
                ),
              ),
            ),
          Column(children: [
            _header(),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1040),
                    child: _center(),
                  ),
                ),
              ),
            ),
            _inputArea(),
          ]),
        ],
      ),
    );
  }
}

/// 首页玻璃记忆卡
class _MemoryCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String value;
  final String caption;
  final Color color;
  final VoidCallback onTap;

  const _MemoryCard({
    required this.icon,
    required this.title,
    required this.value,
    required this.caption,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final reduce = AppSettings.instance.minimalTheme ||
        MediaQuery.of(context).disableAnimations;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: reduce ? Duration.zero : const Duration(milliseconds: 560),
      curve: Curves.easeOutCubic,
      builder: (context, v, child) => Opacity(
        opacity: v,
        child: Transform.translate(
          offset: Offset(0, 14 * (1 - v)),
          child: child,
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: ZyBlur(
        sigma: 16,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            child: Container(
              height: 140,
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Colors.white.withOpacity(0.76),
                    Colors.white.withOpacity(0.42),
                  ],
                ),
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: Colors.white.withOpacity(0.88)),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF37525A).withOpacity(0.14),
                    blurRadius: 20,
                    offset: const Offset(0, 9),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: color.withOpacity(0.12),
                        border: Border.all(color: color.withOpacity(0.22)),
                      ),
                      child: Icon(icon, size: 18, color: color),
                    ),
                    const Spacer(),
                    Icon(Icons.north_east,
                        size: 15, color: Zc.text3.withOpacity(0.7)),
                  ]),
                  const Spacer(),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(value,
                        maxLines: 1,
                        style: TextStyle(
                            fontSize: 27,
                            height: 1.0,
                            fontWeight: FontWeight.w600,
                            color: color)),
                  ),
                  const SizedBox(height: 4),
                  Text(title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: Zc.text)),
                  Text(caption,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 10, color: Zc.text3)),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
    );
  }
}

/// 首页宽屏：核心与四卡的细金光流连线
class _ConstellationPainter extends CustomPainter {
  final Offset core;
  final List<Offset> targets;
  final double t;
  _ConstellationPainter(
      {required this.core, required this.targets, required this.t});

  @override
  void paint(Canvas canvas, Size size) {
    for (var i = 0; i < targets.length; i++) {
      final target = targets[i];
      final path = Path()
        ..moveTo(core.dx, core.dy)
        ..cubicTo(core.dx + (target.dx - core.dx) * 0.35,
            core.dy + (target.dy - core.dy) * 0.10,
            core.dx + (target.dx - core.dx) * 0.65,
            target.dy - (target.dy - core.dy) * 0.14, target.dx, target.dy);
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.8
          ..color = Zc.gold.withOpacity(0.14)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 0.6),
      );
      for (var j = 0; j < 2; j++) {
        final u = (t + i * 0.19 + j * 0.30) % 1.0;
        final p = _bezier(core, target, u);
        canvas.drawCircle(
          p,
          1.2,
          Paint()
            ..color = (i.isEven ? Zc.gold : Zc.cyan).withOpacity(0.58)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.2),
        );
      }
    }
  }

  Offset _bezier(Offset a, Offset b, double u) {
    final c1 = Offset(a.dx + (b.dx - a.dx) * 0.35,
        a.dy + (b.dy - a.dy) * 0.10);
    final c2 = Offset(a.dx + (b.dx - a.dx) * 0.65,
        b.dy - (b.dy - a.dy) * 0.14);
    final v = 1 - u;
    return a * (v * v * v) +
        c1 * (3 * v * v * u) +
        c2 * (3 * v * u * u) +
        b * (u * u * u);
  }

  @override
  bool shouldRepaint(_ConstellationPainter old) => old.t != t;
}
