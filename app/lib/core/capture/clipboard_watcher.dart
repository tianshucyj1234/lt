import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../db/zy_db.dart';
import '../rule/rule_engine.dart';

/// 前台剪贴板监听：App 在前台时，把剪贴板里的新文字收为一条事件
class ClipboardWatcher with WidgetsBindingObserver {
  ClipboardWatcher._();
  static final ClipboardWatcher instance = ClipboardWatcher._();

  Timer? _timer;
  String? _last;
  bool _foreground = true;
  bool _running = false;

  void sync(bool enabled) {
    if (enabled) {
      _start();
    } else {
      _stop();
    }
  }

  void _start() {
    if (_running) return;
    _running = true;
    WidgetsBinding.instance.addObserver(this);
    _timer = Timer.periodic(const Duration(seconds: 2), (_) => _check());
  }

  void _stop() {
    _running = false;
    _timer?.cancel();
    _timer = null;
    WidgetsBinding.instance.removeObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
  }

  Future<void> _check() async {
    if (!_running || !_foreground) return;
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      final text = data?.text?.trim() ?? '';
      if (text.isEmpty) {
        _last = null;
        return;
      }
      if (text == _last) return;
      _last = text;
      if (text.length < 8 || text.length > 4000) return;
      final id =
          await ZyDb.instance.captureText(text, source: 'clipboard', title: '剪贴板');
      if (id != null) {
        await RuleEngine.processEvent(id);
      }
    } catch (_) {}
  }
}
