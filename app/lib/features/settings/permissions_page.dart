import 'package:flutter/material.dart';

import '../../core/platform/platform_bridge.dart';
import '../../core/theme/zc.dart';
import '../../widgets/zc_widgets.dart';

/// 权限与入口引导：通知监听 / 悬浮球 / 分享 / 语音
class PermissionsPage extends StatefulWidget {
  const PermissionsPage({super.key});

  @override
  State<PermissionsPage> createState() => _PermissionsPageState();
}

class _PermissionsPageState extends State<PermissionsPage>
    with WidgetsBindingObserver {
  Map<String, dynamic> _status = const {};
  bool _loading = true;
  bool _floatingOn = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    final s = await PlatformBridge.status();
    if (!mounted) return;
    setState(() {
      _status = s;
      _loading = false;
    });
  }

  Widget _checkRow(String label, bool ok) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(
              child: Text(label,
                  style: const TextStyle(fontSize: 12, color: Zc.text2))),
          ZcPill(ok ? '已就绪' : '未就绪', color: ok ? Zc.ok : Zc.text3),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final notifOn = _status['notificationListener'] == true;
    final overlayOn = _status['overlay'] == true;
    final sysNotif = _status['notifications'] == true;
    final nfcOn = _status['nfc'] == true;
    final widgetOk = _status['widget'] == true;
    final shareOk = _status['shareTarget'] == true;
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: const Text('权限与入口'),
        actions: [
          IconButton(
            tooltip: '刷新',
            onPressed: _refresh,
            icon: const Icon(Icons.refresh, size: 20, color: Zc.text2),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
          : ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
              children: [
                const Text('所有入口都先讲清用途，可随时关闭；拒绝后不影响其他功能。',
                    style: TextStyle(fontSize: 12, color: Zc.text2)),
                const SizedBox(height: 16),
                ZcCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('入口自检（系统层）',
                          style: TextStyle(
                              fontSize: 14, fontWeight: FontWeight.w600)),
                      const SizedBox(height: 8),
                      _checkRow('通知监听', notifOn),
                      _checkRow('悬浮窗', overlayOn),
                      _checkRow('系统通知', sysNotif),
                      _checkRow('分享目标', shareOk),
                      _checkRow('桌面组件', widgetOk),
                      _checkRow('NFC 适配器', nfcOn),
                      const SizedBox(height: 6),
                      const Text('这些都是系统登记/授权状态；NFC 标签写入、桌面组件添加仍需在系统里实际操作一次。',
                          style: TextStyle(fontSize: 11, color: Zc.text3)),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                ZcCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        const Expanded(
                          child: Text('系统通知权限',
                              style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600)),
                        ),
                        ZcPill(sysNotif ? '已授权' : '未授权',
                            color: sysNotif ? Zc.ok : Zc.text3),
                      ]),
                      const SizedBox(height: 6),
                      const Text('Android 13+ 需要系统通知权限；没授权时 App 无法在状态栏提醒你。',
                          style: TextStyle(
                              fontSize: 12, height: 1.6, color: Zc.text2)),
                      const SizedBox(height: 10),
                      if (sysNotif)
                        const Text('已授权', style: TextStyle(fontSize: 11, color: Zc.ok))
                      else
                        OutlinedButton(
                          onPressed: () async {
                            await PlatformBridge
                                .requestNotificationPermission();
                            _refresh();
                          },
                          child: const Text('申请通知权限',
                              style: TextStyle(fontSize: 12.5)),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                ZcCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        const Expanded(
                          child: Text('通知监听',
                              style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600)),
                        ),
                        ZcPill(notifOn ? '已开启' : '未开启',
                            color: notifOn ? Zc.ok : Zc.text3),
                      ]),
                      const SizedBox(height: 6),
                      const Text(
                          '把通知整理进收件箱（验证码、快递、账单等）。只从开启之后开始记，不读取历史通知。',
                          style: TextStyle(
                              fontSize: 12, height: 1.6, color: Zc.text2)),
                      const SizedBox(height: 10),
                      OutlinedButton(
                        onPressed: () => PlatformBridge.openNotificationListener(),
                        child: Text(notifOn ? '去系统设置查看' : '去开启通知监听',
                            style: const TextStyle(fontSize: 12.5)),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                ZcCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        const Expanded(
                          child: Text('悬浮球',
                              style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600)),
                        ),
                        ZcPill(overlayOn ? '已授权' : '未授权',
                            color: overlayOn ? Zc.ok : Zc.text3),
                      ]),
                      const SizedBox(height: 6),
                      const Text(
                          '桌面悬浮球：点一下会把剪贴板内容收进知忆并打开应用。需要「显示在其他应用上层」权限。',
                          style: TextStyle(
                              fontSize: 12, height: 1.6, color: Zc.text2)),
                      const SizedBox(height: 10),
                      if (!overlayOn)
                        OutlinedButton(
                          onPressed: () => PlatformBridge.openOverlay(),
                          child: const Text('去授权悬浮球',
                              style: TextStyle(fontSize: 12.5)),
                        )
                      else
                        Row(
                          children: [
                            OutlinedButton(
                              onPressed: () async {
                                final ok =
                                    await PlatformBridge.startFloating();
                                if (!mounted) return;
                                setState(() => _floatingOn = ok);
                                ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                        content: Text(
                                            ok ? '悬浮球已开启' : '悬浮球没开成功')));
                              },
                              child: const Text('开启悬浮球',
                                  style: TextStyle(fontSize: 12.5)),
                            ),
                            const SizedBox(width: 10),
                            OutlinedButton(
                              onPressed: () async {
                                await PlatformBridge.stopFloating();
                                if (!mounted) return;
                                setState(() => _floatingOn = false);
                                ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(content: Text('悬浮球已关闭')));
                              },
                              child: const Text('关闭悬浮球',
                                  style: TextStyle(fontSize: 12.5)),
                            ),
                          ],
                        ),
                      if (_floatingOn)
                        const Padding(
                          padding: EdgeInsets.only(top: 6),
                          child: Text('悬浮球正在运行',
                              style: TextStyle(fontSize: 11, color: Zc.ok)),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                const ZcCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('分享到知忆',
                          style: TextStyle(
                              fontSize: 15, fontWeight: FontWeight.w600)),
                      SizedBox(height: 6),
                      Text(
                          '在别的应用里选中文字 → 分享 → 知忆。内容会直接进入收件箱；链接会自动抓取正文（网页剪藏）。',
                          style: TextStyle(
                              fontSize: 12, height: 1.6, color: Zc.text2)),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                const ZcCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('语音速记',
                          style: TextStyle(
                              fontSize: 15, fontWeight: FontWeight.w600)),
                      SizedBox(height: 6),
                      Text(
                          '在收件箱点「语音」，按住说话后保存。第一次使用会请求麦克风权限。',
                          style: TextStyle(
                              fontSize: 12, height: 1.6, color: Zc.text2)),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                const ZcCard(
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('无障碍（可选，P2）',
                                style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600)),
                            SizedBox(height: 6),
                            Text('用于更进阶的自动化，默认关闭；当前未开放。',
                                style: TextStyle(
                                    fontSize: 12, color: Zc.text3)),
                          ],
                        ),
                      ),
                      ZcPill('未开放', color: Zc.text3),
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}
