import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/ai/ai_draft.dart';
import '../../core/canvas/canvas_service.dart';
import '../../core/db/zy_db.dart';
import '../../core/memory/memory_service.dart';
import '../../core/memory/memory_vector_service.dart';
import '../../core/provider/provider_service.dart';
import '../../core/settings/app_settings.dart';
import '../../core/theme/zc.dart';
import '../../core/ui/ai_core.dart';
import '../../core/undo/undo_service.dart';
import '../canvas/canvas_page.dart';
import '../chat/chat_page.dart';
import '../event/event_detail_page.dart';
import '../settings/model_settings_page.dart';

class _WbMsg {
  final String role;
  String text;
  final List<Map<String, Object?>> sources;
  _WbMsg({required this.role, required this.text, this.sources = const []});

  Map<String, dynamic> toJson() => {
        'role': role,
        'text': text,
        'sources': sources,
      };

  factory _WbMsg.fromJson(Map<String, dynamic> j) => _WbMsg(
        role: '${j['role'] ?? 'assistant'}',
        text: '${j['text'] ?? ''}',
        sources: (j['sources'] as List? ?? [])
            .whereType<Map>()
            .map((e) => Map<String, Object?>.from(e))
            .toList(),
      );
}

/// AI 工作台：多轮对话、本地检索引用、模型切换、历史持久化、可执行动作
class AiWorkbenchPanel extends StatefulWidget {
  final bool compact;
  final VoidCallback? onChanged;
  const AiWorkbenchPanel(
      {super.key, this.compact = false, this.onChanged});
  @override
  State<AiWorkbenchPanel> createState() => _AiWorkbenchPanelState();
}

class _AiWorkbenchPanelState extends State<AiWorkbenchPanel> {
  static const _msgKey = 'zy_ai_workbench_messages';
  static const _modelKey = 'zy_ai_workbench_provider';
  final _c = TextEditingController();
  final _scroll = ScrollController();
  final _focus = FocusNode();
  final List<_WbMsg> _msgs = [];
  List<ProviderInfo> _providers = const [];
  String? _providerId;
  bool _busy = false;
  bool _cancel = false;
  String _status = '';
  String? _pendingBoardId;
  String? _pendingBoardName;
  bool _consumingDraft = false;

  @override
  void initState() {
    super.initState();
    _load();
    AiDraft.pending.addListener(_consumeDraft);
    _consumeDraft();
  }

  @override
  void dispose() {
    AiDraft.pending.removeListener(_consumeDraft);
    _c.dispose();
    _scroll.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _consumeDraft() {
    if (_consumingDraft) return;
    _consumingDraft = true;
    final v = AiDraft.take();
    final boardId = AiDraft.takeBoard();
    _consumingDraft = false;
    if (v == null || v.trim().isEmpty) return;
    _c.text = v;
    _c.selection = TextSelection.collapsed(offset: v.length);
    _pendingBoardId = boardId;
    _pendingBoardName = null;
    if (boardId != null) {
      try {
        for (final b in CanvasService.boards()) {
          if ('${b['id']}' == boardId) {
            _pendingBoardName = '${b['name'] ?? '画布'}';
            break;
          }
        }
      } catch (_) {}
    }
    if (mounted) {
      setState(() {});
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _focus.requestFocus();
      });
    }
  }

  void _openAiCanvas() {
    final id = CanvasService.ensureAiBoard();
    Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => CanvasPage(boardId: id, boardName: 'AI 任务流')));
  }

  Future<void> _syncTurnToCanvas(String q, String answer,
      List<Map<String, Object?>> sources) async {
    final target = _pendingBoardId;
    final hadTarget = _pendingBoardId != null;
    _pendingBoardId = null;
    _pendingBoardName = null;
    if (hadTarget && mounted) setState(() {});
    await CanvasService.syncChatTurn(
      question: q,
      answer: answer,
      sources: sources,
      boardId: target,
    );
    if (mounted) widget.onChanged?.call();
  }

  Future<void> _load() async {
    try {
      _providers = ProviderService.list();
      final sp = await SharedPreferences.getInstance();
      if (_providers.isNotEmpty) {
        final saved = sp.getString(_modelKey);
        _providerId = _providers.any((p) => p.id == saved)
            ? saved
            : (_providers.any((p) => p.id == ProviderService.firstId())
                ? ProviderService.firstId()
                : _providers.first.id);
      }
      final raw = sp.getString(_msgKey);
      if (raw != null) {
        final list = jsonDecode(raw);
        if (list is List) {
          _msgs
            ..clear()
            ..addAll(list
                .whereType<Map>()
                .map((e) => _WbMsg.fromJson(Map<String, dynamic>.from(e))));
        }
      }
    } catch (_) {}
    if (!mounted) return;
    setState(() {});
  }

  ProviderInfo? get _provider {
    for (final p in _providers) {
      if (p.id == _providerId) return p;
    }
    return null;
  }

  Future<(String, List<Map<String, Object?>>)> _runLocalCommand(
      String q) async {
    final parts = q.trim().split(RegExp(r'\s+'));
    final cmd = parts.first.toLowerCase();
    final rest = q.trim().substring(parts.first.length).trim();
    try {
      if (cmd == '/help') {
        return (
          '本地工具：\n'
              '· /待办 <内容>：直接创建一条待办（24 小时后截止）\n'
              '· /记忆 <内容> 或 /记忆 <标题> | <内容>：把内容存为记忆\n'
              '· /search <关键词>：检索本地记忆，返回带来源的结果\n'
              '· /help：显示本帮助\n\n'
              '其余内容会交给模型，基于本地记忆与最近对话回答。',
          <Map<String, Object?>>[],
        );
      }
      if (cmd == '/todo' || cmd == '/待办') {
        if (rest.isEmpty) return ('用法：/待办 明天交周报', <Map<String, Object?>>[]);
        final id = ZyDb.instance.insertTodo(
          title: rest,
          due: DateTime.now()
              .add(const Duration(hours: 24))
              .millisecondsSinceEpoch,
        );
        await UndoService.instance.push('AI 工具创建待办：$rest', [
          {
            'sql': 'DELETE FROM todos WHERE id=? AND repo_id=?',
            'args': [id, ZyDb.instance.repoId]
          }
        ]);
        return ('已创建待办：$rest（24 小时后截止）', <Map<String, Object?>>[]);
      }
      if (cmd == '/note' || cmd == '/记忆') {
        if (rest.isEmpty) return ('用法：/记忆 标题 | 内容', <Map<String, Object?>>[]);
        final parts2 = rest.split('|');
        final title = parts2.length > 1
            ? parts2.first.trim()
            : (rest.length > 28 ? '${rest.substring(0, 28)}…' : rest);
        final body = parts2.length > 1 ? parts2.sublist(1).join('|').trim() : rest;
        final id = await MemoryService.save(
          layer: 'semantic',
          title: title.isEmpty ? '速记' : title,
          body: body,
        );
        await UndoService.instance.push('AI 工具存为记忆：$title', [
          {
            'sql': 'DELETE FROM memory_items WHERE id=? AND repo_id=?',
            'args': [id, ZyDb.instance.repoId]
          },
          {
            'sql': 'DELETE FROM embeddings WHERE memory_id=?',
            'args': [id]
          }
        ]);
        return ('已存为记忆：$title', <Map<String, Object?>>[]);
      }
      if (cmd == '/search' || cmd == '/搜' || cmd == '/s') {
        if (rest.isEmpty) return ('用法：/search 关键词', <Map<String, Object?>>[]);
        final hits = await MemorySearchService.retrieve(rest, limit: 6);
        if (hits.isEmpty) return ('本地记忆里没有找到「$rest」。', hits);
        final text = '找到 ${hits.length} 条相关记忆：\n${hits.map((m) => '· ${m['title'] ?? ''}').join('\n')}';
        return (text, hits);
      }
      return ('未知命令：$cmd。输入 /help 查看本地工具。',
          <Map<String, Object?>>[]);
    } catch (e) {
      return ('本地工具执行失败：$e', <Map<String, Object?>>[]);
    }
  }

  Future<void> _persist() async {
    try {
      final sp = await SharedPreferences.getInstance();
      final tail = _msgs.length > 30 ? _msgs.sublist(_msgs.length - 30) : _msgs;
      await sp.setString(_msgKey, jsonEncode(tail.map((e) => e.toJson()).toList()));
      if (_providerId != null) await sp.setString(_modelKey, _providerId!);
    } catch (_) {}
    if (mounted) widget.onChanged?.call();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.jumpTo(_scroll.position.maxScrollExtent);
    });
  }

  Future<void> _send([String? fixed]) async {
    final q = (fixed ?? _c.text).trim();
    if (q.isEmpty || _busy) return;
    if (fixed == null) _c.clear();
    final prior = _msgs.length > 6
        ? _msgs.sublist(_msgs.length - 6)
        : List<_WbMsg>.from(_msgs);
    final priorText = prior
        .map((m) => '${m.role == 'user' ? '用户' : '助手'}：${m.text}')
        .join('\n');
    setState(() {
      _msgs.add(_WbMsg(role: 'user', text: q));
      _busy = true;
      _cancel = false;
      _status = '检索本地记忆…';
    });
    _scrollToBottom();
    _persist();
    if (q.startsWith('/')) {
      final out = await _runLocalCommand(q);
      if (!mounted) return;
      setState(() {
        _msgs.add(_WbMsg(role: 'assistant', text: out.$1, sources: out.$2));
        _busy = false;
        _cancel = false;
        _status = '';
      });
      _scrollToBottom();
      _persist();
      if (!q.trim().toLowerCase().startsWith('/help')) {
        await _syncTurnToCanvas(q, out.$1, out.$2);
      }
      return;
    }

    List<Map<String, Object?>> memories;
    try {
      memories = await MemorySearchService.retrieve(q, limit: 5);
    } catch (_) {
      memories = const [];
    }
    if (!mounted) return;
    final pid = _providerId;
    if (pid == null) {
      final answer = memories.isEmpty
          ? '还没有配置模型，本地记忆里也没有找到相关内容。\n可以在右上方「模型」里添加自己的模型，或先去收件箱积累一些资料。'
          : '还没有配置模型。先在本地记忆里找到 ${memories.length} 条相关记录：\n${memories.map((m) => '· ${m['title'] ?? ''}').join('\n')}';
      setState(() {
        _msgs.add(_WbMsg(role: 'assistant', text: answer, sources: memories));
        _busy = false;
        _status = '';
      });
      _scrollToBottom();
      _persist();
      await _syncTurnToCanvas(q, answer, memories);
      return;
    }

    final context = memories.isEmpty
        ? '（没有检索到本地资料）'
        : memories
            .map((m) =>
                '- ${m['title'] ?? ''}：${'${m['body'] ?? ''}'.replaceAll('\n', ' ')}')
            .join('\n');
    final prompt =
        '问题：$q\n\n本地资料：\n$context\n\n最近对话：\n$priorText\n\n请只根据以上本地资料与对话回答，简洁、可执行、可溯源；资料不足时直说。';
    setState(() {
      _msgs.add(_WbMsg(role: 'assistant', text: '', sources: memories));
      _status = '组织上下文并生成回答…';
    });
    _scrollToBottom();
    final idx = _msgs.length - 1;
    final buf = StringBuffer();
    var canceled = false;
    try {
      await for (final chunk in ProviderService.chatStream(
        providerId: pid,
        prompt: prompt,
        system:
            '你是${AppSettings.instance.homeName}的 AI 工作台，一个本地优先的第二大脑助手。回答要准确、简洁，优先给可执行步骤；不得编造本地资料里没有的事实。',
      )) {
        if (_cancel) {
          canceled = true;
          break;
        }
        buf.write(chunk);
        if (!mounted) return;
        setState(() => _msgs[idx].text = buf.toString());
        _scrollToBottom();
      }
      if (buf.isEmpty && !canceled) throw StateError('empty');
    } catch (_) {
      if (mounted && buf.isEmpty && !canceled) {
        final fallback = memories.isEmpty
            ? '模型暂时不可用，本地也没有检索到相关资料。请检查模型配置或网络。'
            : '模型暂时不可用，先列出本地检索到的内容（共 ${memories.length} 条）：\n${memories.map((m) => '· ${m['title'] ?? ''}').join('\n')}';
        _msgs[idx].text = fallback;
      }
    }
    if (!mounted) return;
    if (canceled) {
      _msgs[idx].text =
          buf.isEmpty ? '已停止生成。' : '${buf.toString()}\n\n（已停止生成）';
    }
    final finalAnswer = _msgs[idx].text;
    setState(() {
      _busy = false;
      _cancel = false;
      _status = '';
    });
    _scrollToBottom();
    _persist();
    await _syncTurnToCanvas(q, finalAnswer, memories);
  }

  _WbMsg? get _lastAssistant {
    for (var i = _msgs.length - 1; i >= 0; i--) {
      if (_msgs[i].role == 'assistant' && _msgs[i].text.trim().isNotEmpty) {
        return _msgs[i];
      }
    }
    return null;
  }

  String get _lastQuestion {
    for (var i = _msgs.length - 1; i >= 0; i--) {
      if (_msgs[i].role == 'user') return _msgs[i].text;
    }
    return 'AI 回答';
  }

  Future<void> _copyAnswer() async {
    final a = _lastAssistant;
    if (a == null) return;
    await Clipboard.setData(ClipboardData(text: a.text));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('已复制回答')));
  }

  Future<void> _saveMemory() async {
    final a = _lastAssistant;
    if (a == null) return;
    final q = _lastQuestion;
    final title = q.length > 36 ? '${q.substring(0, 36)}…' : q;
    try {
      final id = await MemoryService.save(
          layer: 'semantic', title: 'AI · $title', body: a.text);
      await UndoService.instance.push('AI 回答存为记忆', [
        {
          'sql': 'DELETE FROM memory_items WHERE id=? AND repo_id=?',
          'args': [id, ZyDb.instance.repoId]
        },
        {
          'sql': 'DELETE FROM embeddings WHERE memory_id=?',
          'args': [id]
        }
      ]);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('已存为记忆')));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('保存失败')));
    }
  }

  Future<void> _makeTodo() async {
    final a = _lastAssistant;
    if (a == null) return;
    final q = _lastQuestion;
    final id = ZyDb.instance.insertTodo(
      title: 'AI：${q.length > 28 ? '${q.substring(0, 28)}…' : q}',
      note: a.text,
      due: DateTime.now().add(const Duration(hours: 24)).millisecondsSinceEpoch,
    );
    await UndoService.instance.push('AI 回答生成待办', [
      {
        'sql': 'DELETE FROM todos WHERE id=? AND repo_id=?',
        'args': [id, ZyDb.instance.repoId]
      }
    ]);
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('已生成待办')));
  }

  Future<void> _openModelSettings() async {
    await Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => const ModelSettingsPage()));
    if (!mounted) return;
    await _load();
  }

  Future<void> _clearHistory() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('清空工作台对话？'),
        content: const Text('只清除本机工作台里的对话记录，不影响记忆和模型配置。'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('取消')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('清空')),
        ],
      ),
    );
    if (ok != true) return;
    setState(() {
      _msgs.clear();
      _pendingBoardId = null;
      _pendingBoardName = null;
    });
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.remove('zy_ai_canvas_last_node');
    } catch (_) {}
    await _persist();
  }

  Widget _sourceChips(List<Map<String, Object?>> sources) {
    if (sources.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: sources.take(4).map((s) {
          final title = '${s['title'] ?? ''}';
          final eid = '${s['source_event_id'] ?? ''}';
          final label = title.length > 18 ? '${title.substring(0, 18)}…' : title;
          return InkWell(
            borderRadius: BorderRadius.circular(999),
            onTap: eid.isEmpty
                ? null
                : () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => EventDetailPage(eventId: eid))),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: Zc.accent.withOpacity(0.10),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: Zc.accent.withOpacity(0.2)),
              ),
              child: Text('来源 · $label',
                  style: const TextStyle(fontSize: 10, color: Zc.accent)),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _msgBubble(_WbMsg m) {
    final user = m.role == 'user';
    return Align(
      alignment: user ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        constraints: BoxConstraints(
            maxWidth: widget.compact ? 280 : 460),
        decoration: BoxDecoration(
          color: user
              ? Zc.accent.withOpacity(0.20)
              : Colors.white.withOpacity(0.62),
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(14),
            topRight: const Radius.circular(14),
            bottomLeft: Radius.circular(user ? 14 : 4),
            bottomRight: Radius.circular(user ? 4 : 14),
          ),
          border: Border.all(
              color: user
                  ? Zc.accent.withOpacity(0.35)
                  : Colors.white.withOpacity(0.85)),
        ),
        child: Column(
          crossAxisAlignment:
              user ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          children: [
            if (m.text.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 2),
                child: SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 1.6),
                ),
              )
            else
              SelectableText(m.text,
                  style: const TextStyle(fontSize: 12.5, height: 1.6)),
            if (!user) _sourceChips(m.sources),
          ],
        ),
      ),
    );
  }

  Widget _modelPicker() {
    final p = _provider;
    return PopupMenuButton<String>(
      tooltip: '切换模型',
      onSelected: (id) {
        setState(() => _providerId = id);
        _persist();
      },
      itemBuilder: (_) => _providers
          .map((x) => PopupMenuItem(
                value: x.id,
                child: Text('${x.name} · ${x.model}',
                    style: const TextStyle(fontSize: 12)),
              ))
          .toList(),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: Zc.inputFill,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: Zc.line),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.memory, size: 13, color: Zc.text2),
          if (!widget.compact) ...[
            const SizedBox(width: 4),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 92),
              child: Text(p?.name ?? '选择模型',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11, color: Zc.text2)),
            ),
          ],
          const Icon(Icons.arrow_drop_down, size: 16, color: Zc.text3),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final a = _lastAssistant;
    final suggestions = const [
      '汇总今天的收件与待办',
      '从最近记忆里提炼 3 条待办',
      '帮我复盘本周，并找出遗漏',
      '生成一份可执行的今日计划',
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            if (!widget.compact) ...[
              const Icon(Icons.auto_awesome, size: 16, color: Zc.accent),
              const SizedBox(width: 6),
            ],
            const Expanded(
              child: Text('AI 工作台',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: 14, fontWeight: FontWeight.w600)),
            ),
            if (_providers.isNotEmpty) _modelPicker() else
              TextButton(
                onPressed: _openModelSettings,
                child: const Text('配置模型', style: TextStyle(fontSize: 11)),
              ),
            PopupMenuButton<String>(
              tooltip: '更多',
              onSelected: (v) {
                if (v == 'clear') {
                  if (_msgs.isNotEmpty) _clearHistory();
                } else if (v == 'full') {
                  Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const ChatPage()));
                } else if (v == 'canvas') {
                  _openAiCanvas();
                }
              },
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: 'clear',
                  enabled: _msgs.isNotEmpty,
                  child: const Text('清空对话', style: TextStyle(fontSize: 12)),
                ),
                const PopupMenuItem(
                  value: 'full',
                  child: Text('打开完整对话', style: TextStyle(fontSize: 12)),
                ),
                const PopupMenuItem(
                  value: 'canvas',
                  child: Text('打开 AI 任务画布', style: TextStyle(fontSize: 12)),
                ),
              ],
              icon: const Icon(Icons.more_horiz, size: 19, color: Zc.text2),
              padding: const EdgeInsets.all(4),
            ),
          ]),
          Center(
              child: AiCore(size: widget.compact ? 70 : 86)),
          if (_busy)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Column(children: [
                const LinearProgressIndicator(minHeight: 1.4),
                const SizedBox(height: 5),
                Text(_status,
                    style: const TextStyle(fontSize: 10.5, color: Zc.text3)),
              ]),
            )
          else
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                  _provider == null
                      ? '本地检索可用 · 配置模型后可生成回答'
                      : '${_provider!.name} · 本地记忆 + 多轮上下文',
                  style: const TextStyle(fontSize: 10.5, color: Zc.text3)),
            ),
          const SizedBox(height: 8),
          if (_msgs.isEmpty)
            Container(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.52),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.white.withOpacity(0.82)),
              ),
              child: const Text(
                '把目标或一问丢进来：我会先检索你的本地记忆与最近对话，再给出可执行回答；回答可以一键存为记忆或生成待办。也可以直接用 /待办、/记忆、/search、/help 调用本地工具。',
                style: TextStyle(fontSize: 12, height: 1.65, color: Zc.text2),
              ),
            )
          else
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: widget.compact ? 170 : 235),
              child: ListView(
                controller: _scroll,
                shrinkWrap: true,
                children: _msgs.map(_msgBubble).toList(),
              ),
            ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: suggestions
                .map((s) => ActionChip(
                      visualDensity: VisualDensity.compact,
                      onPressed: _busy ? null : () => _send(s),
                      label: Text(s,
                          style: TextStyle(
                              fontSize: 10.5,
                              color: _busy ? Zc.text3 : Zc.text2)),
                      side: BorderSide(color: Zc.line),
                      backgroundColor: Colors.white.withOpacity(0.46),
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                    ))
                .toList(),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Row(children: [
              const Expanded(
                child: Text('本地工具：/待办 /记忆 /search /help · 对话自动同步到任务画布',
                    style: TextStyle(fontSize: 10, color: Zc.text3)),
              ),
              TextButton(
                onPressed: _openAiCanvas,
                style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 6)),
                child: const Text('任务画布',
                    style: TextStyle(fontSize: 10.5, color: Zc.accent)),
              ),
            ]),
          ),
          if (_pendingBoardId != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                  '本轮回答会同步到画布：${_pendingBoardName ?? '画布'}',
                  style: const TextStyle(
                      fontSize: 10.5, color: Zc.accent)),
            ),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(
              child: TextField(
                controller: _c,
                focusNode: _focus,
                enabled: !_busy,
                onSubmitted: _busy ? null : (_) => _send(),
                style: const TextStyle(fontSize: 13, color: Zc.text),
                decoration: InputDecoration(
                  hintText: '输入目标或问题…',
                  hintStyle: const TextStyle(fontSize: 12, color: Zc.text3),
                  filled: true,
                  fillColor: Zc.inputFill,
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(999),
                    borderSide: const BorderSide(color: Zc.line),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(999),
                    borderSide: const BorderSide(color: Zc.line),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filled(
              tooltip: _busy ? '停止生成' : '发送',
              onPressed: _busy
                  ? () => setState(() => _cancel = true)
                  : () => _send(),
              icon: Icon(_busy ? Icons.stop : Icons.arrow_upward, size: 18),
            ),
          ]),
          if (a != null && !_busy)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Wrap(
                alignment: WrapAlignment.end,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                const Text('上一段回答',
                    style: TextStyle(fontSize: 10.5, color: Zc.text3)),
                TextButton.icon(
                  onPressed: _copyAnswer,
                  icon: const Icon(Icons.copy, size: 14),
                  label: const Text('复制', style: TextStyle(fontSize: 11)),
                  style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact),
                ),
                TextButton.icon(
                  onPressed: _saveMemory,
                  icon: const Icon(Icons.psychology_outlined, size: 14),
                  label: const Text('存为记忆', style: TextStyle(fontSize: 11)),
                  style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact),
                ),
                TextButton.icon(
                  onPressed: _makeTodo,
                  icon: const Icon(Icons.checklist_outlined, size: 14),
                  label: const Text('生成待办', style: TextStyle(fontSize: 11)),
                  style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact),
                ),
              ]),
            ),
        ],
      ),
    );
  }
}
