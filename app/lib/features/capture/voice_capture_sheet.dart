import 'package:flutter/material.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;

import '../../core/theme/zc.dart';

/// 按住说话 / 语音速记：返回识别出的文本（取消返回 null）
Future<String?> showVoiceCapture(BuildContext context) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Zc.bg1,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => const _VoiceSheet(),
  );
}

class _VoiceSheet extends StatefulWidget {
  const _VoiceSheet();

  @override
  State<_VoiceSheet> createState() => _VoiceSheetState();
}

class _VoiceSheetState extends State<_VoiceSheet> {
  final stt.SpeechToText _speech = stt.SpeechToText();
  String _text = '';
  bool _available = false;
  bool _listening = false;
  bool _checked = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    try {
      final ok = await _speech.initialize(
        onError: (_) {},
        onStatus: (s) {
          if (s == 'done' || s == 'notListening') {
            if (mounted) setState(() => _listening = false);
          }
        },
      );
      if (!mounted) return;
      setState(() {
        _checked = true;
        _available = ok;
      });
      if (ok) {
        await _speech.listen(
          onResult: (r) {
            if (!mounted) return;
            setState(() => _text = r.recognizedWords);
          },
          localeId: 'zh_CN',
          listenFor: const Duration(seconds: 60),
          pauseFor: const Duration(seconds: 4),
          partialResults: true,
        );
        if (mounted) setState(() => _listening = true);
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _checked = true;
          _available = false;
        });
      }
    }
  }

  @override
  void dispose() {
    try {
      _speech.stop();
    } catch (_) {}
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
          20, 18, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('语音速记', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          Text(
            !_checked
                ? '正在准备麦克风…'
                : _available
                    ? (_listening ? '正在听，说完点「保存」' : '已停止')
                    : '麦克风不可用：请到系统设置允许知忆使用麦克风',
            style: const TextStyle(fontSize: 12, color: Zc.text2),
          ),
          const SizedBox(height: 14),
          Container(
            width: double.infinity,
            constraints: const BoxConstraints(minHeight: 90, maxHeight: 220),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Zc.inputFill,
              borderRadius: BorderRadius.circular(Zc.radiusBtn),
              border: Border.all(color: Zc.line),
            ),
            child: SingleChildScrollView(
              child: Text(
                _text.isEmpty ? '（识别结果会出现在这里）' : _text,
                style: TextStyle(
                    fontSize: 14,
                    height: 1.6,
                    color: _text.isEmpty ? Zc.text3 : Zc.text),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('取消'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  onPressed: _available && _text.trim().isNotEmpty
                      ? () async {
                          try {
                            await _speech.stop();
                          } catch (_) {}
                          if (context.mounted) {
                            Navigator.pop(context, _text.trim());
                          }
                        }
                      : null,
                  child: const Text('保存'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
