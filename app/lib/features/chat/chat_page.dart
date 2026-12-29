import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/canvas/canvas_service.dart';
import '../../core/settings/app_settings.dart';
import '../../core/db/zy_db.dart';
import '../../core/memory/memory_vector_service.dart';
import '../../core/event/zy_event.dart';
import '../../core/provider/provider_service.dart';
import '../../core/theme/zc.dart';
import '../../widgets/zc_widgets.dart';
import '../settings/model_settings_page.dart';
import '../event/event_detail_page.dart';

class _Msg {
  final bool fromUser;
  final String text;
  final List<Map<String, Object?>> sources;

  _Msg({required this.fromUser, required this.text, this.sources = const []});
}

/// 可溯源问答：回答带来源引用，点开看原文
class ChatPage extends StatefulWidget {
  final String initialQuery;
  const ChatPage({super.key, this.initialQuery = ''});

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final _c = TextEditingController();
  final _msgs = <_Msg>[];
  bool _busy = false;
  List<ProviderInfo> _providers = const [];
  String? _providerId;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    await _loadProvider();
    final q = widget.initialQuery.trim();
    if (q.isNotEmpty && mounted) {
      WidgetsBinding.instance
          .addPostFrameCallback((_) => _send(text: q));
    }
  }

  Future<void> _loadProvider() async {
    _providers = ProviderService.list();
    if (_providers.isNotEmpty) {
      try {
        final sp = await SharedPreferences.getInstance();
        final saved = sp.getString('zy_ai_workbench_provider');
        _providerId = _providers.any((p) => p.id == saved)
            ? saved
            : (_providers.any((p) => p.id == ProviderService.firstId())
                ? ProviderService.firstId()
                : _providers.first.id);
      } catch (_) {}
    }
    if (mounted) setState(() {});
  }

  Future<void> _saveProvider(String id) async {
    _providerId = id;
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setString('zy_ai_workbench_provider', id);
    } catch (_) {}
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Future<void> _send({String? text}) async {
    final q = (text ?? _c.text).trim();
    if (q.isEmpty || _busy) return;
    if (text == null) _c.clear();
    setState(() {
      _msgs.add(_Msg(fromUser: true, text: q));
      _busy = true;
    });

    final memories = await MemorySearchService.retrieve(q);
    final pid = _providerId ?? ProviderService.firstId();
    String answer;

    if (pid == null) {
      if (memories.isEmpty) {
        answer = '还没有配置模型，本地记忆里也没有找到相关内容。\n可以在「我的 → 模型配置」添加你自己的模型。';
      } else {
        answer = '还没有配置模型。先在本地记忆里找到 ${memories.length} 条相关记录：\n'
            '${memories.map((m) => '· ${m['title'] ?? ''}').join('\n')}';
      }
    } else {
      final context = memories.isEmpty
          ? '（没有检索到本地资料）'
          : memories
              .map((m) =>
                  '- ${m['title'] ?? ''}：${'${m['body'] ?? ''}'.replaceAll('\n', ' ')}')
              .join('\n');
      final prompt = '问题：$q\n\n本地资料：\n$context\n\n'
          '请只根据以上本地资料回答，尽量简短；如果资料不足，直接说“本地记忆里没有足够信息”。';
      await _streamAnswer(pid, prompt, memories);
      if (!mounted) return;
      final answerText = _msgs.isNotEmpty ? _msgs.last.text : '';
      setState(() => _busy = false);
      await CanvasService.syncChatTurn(
          question: q, answer: answerText, sources: memories);
      return;
    }

    if (!mounted) return;
    setState(() {
      _msgs.add(_Msg(fromUser: false, text: answer, sources: memories));
      _busy = false;
    });
    await CanvasService.syncChatTurn(
        question: q, answer: answer, sources: memories);
  }

  Future<void> _streamAnswer(String pid, String prompt,
      List<Map<String, Object?>> memories) async {
    if (!mounted) return;
    setState(() {
      _msgs.add(_Msg(fromUser: false, text: '', sources: memories));
      _busy = true;
    });
    final idx = _msgs.length - 1;
    final buf = StringBuffer();
    try {
      await for (final chunk in ProviderService.chatStream(
        providerId: pid,
        prompt: prompt,
        system: '你是${AppSettings.instance.homeName}，一个本地优先的记忆助手。回答必须基于给定的本地资料，不得编造。',
      )) {
        buf.write(chunk);
        if (!mounted) return;
        setState(() {
          _msgs[idx] =
              _Msg(fromUser: false, text: buf.toString(), sources: memories);
        });
      }
      if (buf.isEmpty) throw StateError('empty');
    } catch (_) {
      if (!mounted) return;
      if (buf.isEmpty) {
        final fallback =
            '模型暂时用不了，先列出本地检索到的内容（共 ${memories.length} 条）：\n'
            '${memories.isEmpty ? '（无）' : memories.map((m) => '· ${m['title'] ?? ''}').join('\n')}';
        setState(() {
          _msgs[idx] =
              _Msg(fromUser: false, text: fallback, sources: memories);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: const Text('问一句'),
        actions: [
          if (_providers.isEmpty)
            IconButton(
              tooltip: '配置模型',
              onPressed: () async {
                await Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => const ModelSettingsPage()));
                await _loadProvider();
              },
              icon: const Icon(Icons.key_outlined, size: 20, color: Zc.text2),
            )
          else
            PopupMenuButton<String>(
              tooltip: '切换模型',
              onSelected: _saveProvider,
              itemBuilder: (_) => _providers
                  .map((p) => PopupMenuItem(
                        value: p.id,
                        child: Text('${p.name} · ${p.model}',
                            style: const TextStyle(fontSize: 12)),
                      ))
                  .toList(),
              icon: const Icon(Icons.memory, size: 20, color: Zc.text2),
            ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: _msgs.isEmpty
                ? const ZcEmptyState(
                    icon: Icons.forum_outlined,
                    title: '问点什么',
                    hint: '基于本地记忆回答；每条回答都会带原文出处\n点引用可跳回原通知 / 原截图 / 原语音',
                  )
                : ListView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                    children: _msgs.map(_bubble).toList(),
                  ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                  16, 6, 16, 8 + MediaQuery.of(context).viewInsets.bottom),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _c,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _send(),
                      style: const TextStyle(fontSize: 14, color: Zc.text),
                      decoration: InputDecoration(
                        hintText: '问一句，比如：上周提到的截止时间是什么？',
                        hintStyle:
                            const TextStyle(fontSize: 13, color: Zc.text3),
                        filled: true,
                        fillColor: Zc.inputFill,
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 12),
                        border: OutlineInputBorder(
                          borderRadius:
                              BorderRadius.circular(Zc.radiusBtn),
                          borderSide: const BorderSide(color: Zc.line),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius:
                              BorderRadius.circular(Zc.radiusBtn),
                          borderSide: const BorderSide(color: Zc.line),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    onPressed: _busy ? null : _send,
                    icon: Icon(_busy ? Icons.hourglass_bottom : Icons.send,
                        size: 20,
                        color: _busy ? Zc.text3 : Zc.accent),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _bubble(_Msg m) {
    if (m.fromUser) {
      return Align(
        alignment: Alignment.centerRight,
        child: Container(
          margin: const EdgeInsets.only(bottom: 10, left: 48),
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
                colors: [Zc.accent, Zc.accent2]),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Text(m.text,
              style: const TextStyle(
                  fontSize: 14, height: 1.55, color: Colors.white)),
        ),
      );
    }
    final chips = <Widget>[];
    for (final mem in m.sources) {
      final eid = '${mem['source_event_id'] ?? ''}';
      if (eid.isEmpty) continue;
      final ev = ZyDb.instance.eventById(eid);
      final src = ev != null
          ? ZyEvent.sourceLabel('${ev['source']}')
          : '原文';
      final ts = ev?['ts'] as int?;
      chips.add(Padding(
        padding: const EdgeInsets.only(right: 8, bottom: 6),
        child: ActionChip(
          backgroundColor: Zc.accent.withOpacity(0.12),
          side: BorderSide(color: Zc.accent.withOpacity(0.3)),
          onPressed: () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => EventDetailPage(eventId: eid))),
          label: Text(
            '$src${ts == null ? '' : ' · ${DateFormat('MM-dd HH:mm').format(DateTime.fromMillisecondsSinceEpoch(ts))}'}',
            style: const TextStyle(fontSize: 11, color: Zc.accent),
          ),
        ),
      ));
    }
    return Align(
      alignment: Alignment.centerLeft,
      child: ZcCard(
        margin: const EdgeInsets.only(bottom: 10, right: 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(m.text,
                style: const TextStyle(
                    fontSize: 14, height: 1.65, color: Zc.text)),
            if (chips.isNotEmpty) ...[
              const SizedBox(height: 10),
              const Text('来源（点开看原文）',
                  style: TextStyle(fontSize: 11, color: Zc.text3)),
              const SizedBox(height: 6),
              Wrap(children: chips),
            ],
          ],
        ),
      ),
    );
  }
}
