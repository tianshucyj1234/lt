import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../settings/app_settings.dart';
import '../theme/zc.dart';

/// 统一的退出确认：首页、我的、开屏等位置共用，避免误触
Future<void> confirmExitApp(BuildContext context) async {
  final name = AppSettings.instance.homeName;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('退出$name？'),
      content: const Text('记忆已保存在本机。再次打开时会先播放品牌开屏。'),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('退出'),
        ),
      ],
    ),
  );
  if (ok == true) {
    await SystemNavigator.pop();
  }
}

/// 底部弹层统一关闭按钮（仅在有需要时使用）
class ZySheetClose extends StatelessWidget {
  final Widget child;
  const ZySheetClose({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        child,
        Positioned(
          top: 6,
          right: 6,
          child: Material(
            color: Colors.white.withOpacity(0.78),
            shape: const CircleBorder(),
            elevation: 0,
            child: IconButton(
              tooltip: '关闭',
              constraints: const BoxConstraints.tightFor(width: 40, height: 40),
              padding: EdgeInsets.zero,
              icon: const Icon(Icons.close, size: 19, color: Zc.text2),
              onPressed: () => Navigator.of(context).maybePop(),
            ),
          ),
        ),
      ],
    );
  }
}
