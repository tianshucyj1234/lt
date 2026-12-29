import 'package:flutter/foundation.dart';

/// 画布 → AI 工作台的提示词中转（用户可编辑后自行发送）
class AiDraft {
  AiDraft._();
  static final ValueNotifier<String?> pending = ValueNotifier<String?>(null);
  static String? _boardId;

  static void set(String text, {String? boardId}) {
    _boardId = boardId;
    pending.value = text;
  }

  static String? take() {
    final v = pending.value;
    if (v != null) pending.value = null;
    return v;
  }

  /// 取出本轮提示词要回写的画布（一次性）
  static String? takeBoard() {
    final b = _boardId;
    _boardId = null;
    return b;
  }
}
