/// 统一事件模型（原始层，只追加）
class ZyEvent {
  final String id;
  final String source;
  final String type;
  final String title;
  final String originalText;
  final int ts;

  const ZyEvent({
    required this.id,
    required this.source,
    required this.type,
    required this.title,
    required this.originalText,
    required this.ts,
  });

  factory ZyEvent.fromMap(Map<String, Object?> m) => ZyEvent(
        id: '${m['id'] ?? ''}',
        source: '${m['source'] ?? 'manual'}',
        type: '${m['type'] ?? 'text'}',
        title: '${m['title'] ?? ''}',
        originalText: '${m['original_text'] ?? ''}',
        ts: (m['ts'] as int?) ?? DateTime.now().millisecondsSinceEpoch,
      );

  static String sourceLabel(String s) {
    switch (s) {
      case 'notification':
        return '通知';
      case 'share':
        return '分享';
      case 'clipboard':
        return '剪贴板';
      case 'screenshot':
        return '截图';
      case 'voice':
        return '语音';
      case 'nfc':
        return 'NFC';
      case 'widget':
        return 'Widget';
      case 'tile':
        return '磁贴';
      case 'file':
        return '文件';
      case 'rss':
        return 'RSS';
      case 'webclip':
        return '网页剪藏';
      case 'pdf':
        return 'PDF';
      case 'webhook':
        return 'Webhook';
      case 'manual':
        return '手动';
      default:
        return s.isEmpty ? '未知' : s;
    }
  }
}
