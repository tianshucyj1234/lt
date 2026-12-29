import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../../core/settings/app_settings.dart';
import '../../core/theme/zc.dart';
import '../../widgets/zc_widgets.dart';

class AboutPage extends StatefulWidget {
  const AboutPage({super.key});
  @override
  State<AboutPage> createState() => _AboutPageState();
}

class _AboutPageState extends State<AboutPage> {
  String _msg = '';
  bool _busy = false;

  Future<void> _check() async {
    setState(() {
      _busy = true;
      _msg = '正在检查…';
    });
    try {
      final resp = await http.get(
        Uri.parse('https://api.github.com/repos/tianshucyj1234/lt/releases/latest'),
        headers: {'User-Agent': 'ZhiYi', 'Accept': 'application/vnd.github+json'},
      ).timeout(const Duration(seconds: 12));
      if (resp.statusCode == 200) {
        final body = resp.body;
        final m = RegExp(r'"tag_name"\s*:\s*"([^"]+)"').firstMatch(body);
        _msg = m == null ? '已连接 GitHub，但没有解析到版本号' : '最新 Release：${m.group(1)}';
      } else if (resp.statusCode == 404) {
        _msg = '还没有发布 Release（当前是开发构建）';
      } else {
        _msg = '检查失败：HTTP ${resp.statusCode}';
      }
    } catch (_) {
      _msg = '连不上 GitHub，检查网络后再试';
    }
    if (!mounted) return;
    setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(title: const Text('关于与更新')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
        children: [
          ZcCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${AppSettings.instance.homeName}（ZhiYi）',
                    style: const TextStyle(
                        fontSize: 20, fontWeight: FontWeight.w700)),
                SizedBox(height: 4),
                Text('版本：开发构建（GitHub Actions）',
                    style: TextStyle(fontSize: 12, color: Zc.text2)),
                SizedBox(height: 10),
                Text('手机上的「第二大脑 + 自动化中枢」：本地优先、可溯源、数据默认留在本机。',
                    style: TextStyle(fontSize: 12.5, height: 1.7, color: Zc.text2)),
                SizedBox(height: 10),
                Text(AppSettings.instance.homeSlogan,
                    style: const TextStyle(
                        fontSize: 14,
                        letterSpacing: 2,
                        color: Zc.accent,
                        fontWeight: FontWeight.w500)),
              ],
            ),
          ),
          const SizedBox(height: 14),
          ZcCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('更新检查',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                const SizedBox(height: 6),
                const Text('会向 GitHub 查询 Release（只发送网络请求，不上传你的数据）',
                    style: TextStyle(fontSize: 11.5, color: Zc.text2)),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: _busy ? null : _check,
                  icon: const Icon(Icons.system_update_alt, size: 16),
                  label: const Text('检查更新', style: TextStyle(fontSize: 12.5)),
                ),
                if (_msg.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(_msg,
                        style: const TextStyle(fontSize: 12.5, color: Zc.accent)),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          const ZcCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('开源与隐私',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                SizedBox(height: 6),
                Text('仓库：github.com/tianshucyj1234/lt',
                    style: TextStyle(fontSize: 12, color: Zc.text2)),
                SizedBox(height: 4),
                Text('API Key 只保存在本机 Keystore；默认不上传任何数据；开启云端功能前会明确提示。',
                    style: TextStyle(fontSize: 12, height: 1.6, color: Zc.text2)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
