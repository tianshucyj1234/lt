import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/theme/zc.dart';
import '../../core/ui/ai_core.dart';
import '../../core/ui/galaxy_background.dart';
import '../../core/ui/holo_panel.dart';

/// 首次启动引导（3 步，可跳过，可重看）
class OnboardingPage extends StatefulWidget {
  const OnboardingPage({super.key});

  static Future<void> maybeShow(BuildContext context) async {
    try {
      final sp = await SharedPreferences.getInstance();
      if (sp.getBool('zy_onboarded') == true) return;
    } catch (_) {}
    if (!context.mounted) return;
    await Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const OnboardingPage()));
  }

  @override
  State<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends State<OnboardingPage> {
  final _pc = PageController();
  int _index = 0;

  @override
  void dispose() {
    _pc.dispose();
    super.dispose();
  }

  Future<void> _finish() async {
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setBool('zy_onboarded', true);
    } catch (_) {}
    if (mounted) Navigator.of(context).pop();
  }

  void _next() {
    if (_index < 2) {
      _pc.animateToPage(_index + 1,
          duration: const Duration(milliseconds: 320),
          curve: Curves.easeOutCubic);
    } else {
      _finish();
    }
  }

  Widget _page({
    required IconData icon,
    required String title,
    required String subtitle,
    bool core = false,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 28),
        child: HoloPanel(
          padding: const EdgeInsets.fromLTRB(24, 28, 24, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (core) const AiCore(size: 130) else Icon(icon, size: 64, color: Zc.accent),
              const SizedBox(height: 20),
              Text(title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      fontSize: 20, fontWeight: FontWeight.w700, height: 1.3)),
              const SizedBox(height: 10),
              Text(subtitle,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      fontSize: 13, height: 1.7, color: Zc.text2)),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Zc.bg0,
      body: Stack(
        children: [
          const Positioned.fill(child: GalaxyBackground()),
          SafeArea(
            child: Column(
              children: [
                Align(
                  alignment: Alignment.centerRight,
                  child: Padding(
                    padding: const EdgeInsets.only(right: 12, top: 4),
                    child: TextButton(
                      onPressed: _finish,
                      child: const Text('跳过', style: TextStyle(fontSize: 12)),
                    ),
                  ),
                ),
                Expanded(
                  child: PageView(
                    controller: _pc,
                    onPageChanged: (i) => setState(() => _index = i),
                    children: [
                      _page(
                        icon: Icons.all_inbox_outlined,
                        core: true,
                        title: '把一切丢进来',
                        subtitle: '通知、分享、截图、语音、PDF、网页剪藏\n都变成一条统一的「事件」，再交给规则自动整理',
                      ),
                      _page(
                        icon: Icons.auto_fix_high_outlined,
                        title: '自动整理，答得出来源',
                        subtitle: '规则先做确定性处理；需要时再用你自己的模型\n每条回答、每个结论都能点回原文',
                      ),
                      _page(
                        icon: Icons.dashboard_customize_outlined,
                        title: '画布思考 · 数据留在本机',
                        subtitle: '把主题、观点、素材拖到画布上融合、关联\n默认本地，Key 经 Keystore 加密，云端由你决定\n\n知人间冷暖，忆大爱无疆',
                      ),
                    ],
                  ),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(
                    3,
                    (i) => AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      margin: const EdgeInsets.symmetric(horizontal: 4),
                      width: i == _index ? 20 : 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: i == _index ? Zc.accent : Colors.white24,
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
                  child: SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: _next,
                      child: Text(_index == 2 ? '开始使用' : '下一步',
                          style: const TextStyle(fontSize: 14)),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
