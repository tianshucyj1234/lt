import 'package:flutter/material.dart';

import '../../core/db/zy_db.dart';
import '../../core/theme/zc.dart';
import '../../widgets/zc_widgets.dart';

/// 闪卡复习：把记忆标题/正文做成卡片，间隔重复（ease 越大间隔越长）
class FlashcardPage extends StatefulWidget {
  const FlashcardPage({super.key});
  @override
  State<FlashcardPage> createState() => _FlashcardPageState();
}

class _FlashcardPageState extends State<FlashcardPage> {
  List<Map<String, Object?>> _cards = const [];
  int _index = 0;
  bool _revealed = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final raw = ZyDb.instance.raw;
    if (raw == null) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    try {
      final existing = raw.select(
          'SELECT COUNT(*) AS c FROM flashcards WHERE repo_id=?',
          [ZyDb.instance.repoId]);
      if (((existing.first['c'] as int?) ?? 0) == 0) {
        final mems = raw
            .select(
                "SELECT id, title, body FROM memory_items WHERE repo_id=? AND status='active' LIMIT 80",
                [ZyDb.instance.repoId])
            .map((r) => Map<String, Object?>.from(r))
            .toList();
        for (final m in mems) {
          raw.execute(
            'INSERT OR IGNORE INTO flashcards(id, repo_id, front, back, memory_id, ease, due, ts) '
            'VALUES(?,?,?,?,?,2.5,?,?)',
            ['fc_${m['id']}', ZyDb.instance.repoId, '${m['title'] ?? ''}',
             '${m['body'] ?? ''}', m['id'], now, now],
          );
        }
      }
      _load();
    } catch (_) {
      _load();
    }
  }

  void _load() {
    final raw = ZyDb.instance.raw;
    if (raw == null) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    try {
      final due = raw
          .select(
              'SELECT * FROM flashcards WHERE repo_id=? AND (due IS NULL OR due<=?) ORDER BY due ASC LIMIT 30',
              [ZyDb.instance.repoId, now])
          .map((r) => Map<String, Object?>.from(r))
          .toList();
      if (!mounted) return;
      setState(() {
        _cards = due;
        _index = 0;
        _revealed = false;
      });
    } catch (_) {}
  }

  void _review(bool remembered) {
    if (_cards.isEmpty) return;
    final card = _cards[_index];
    final raw = ZyDb.instance.raw;
    if (raw != null) {
      final ease = ((card['ease'] as num?)?.toDouble() ?? 2.5);
      final nextEase = remembered
          ? (ease + 0.2).clamp(1.3, 3.0)
          : (ease - 0.2).clamp(1.3, 3.0);
      final delay = remembered
          ? Duration(hours: (1 + nextEase * 24).round())
          : const Duration(minutes: 10);
      raw.execute(
          'UPDATE flashcards SET ease=?, due=? WHERE id=?',
          [nextEase, DateTime.now().add(delay).millisecondsSinceEpoch,
           card['id']]);
    }
    if (!mounted) return;
    setState(() {
      _index++;
      _revealed = false;
      if (_index >= _cards.length) {
        _cards = const [];
        _index = 0;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final has = _cards.isNotEmpty;
    final card = has ? _cards[_index] : null;
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: const Text('闪卡复习'),
        actions: [
          IconButton(
            tooltip: '重新安排全部卡',
            onPressed: () async {
              final raw = ZyDb.instance.raw;
              if (raw != null) {
                raw.execute(
                    'UPDATE flashcards SET due=? WHERE repo_id=?',
                    [DateTime.now().millisecondsSinceEpoch,
                     ZyDb.instance.repoId]);
              }
              _load();
            },
            icon: const Icon(Icons.refresh, size: 20, color: Zc.text2),
          ),
        ],
      ),
      body: has
          ? ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 100),
              children: [
                Text('${_index + 1} / ${_cards.length}',
                    style: const TextStyle(fontSize: 11, color: Zc.text3)),
                const SizedBox(height: 12),
                ZcCard(
                  padding: const EdgeInsets.all(22),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ZcPill('${card?['ease'] ?? 2.5} 间隔',
                          color: Zc.accent2),
                      const SizedBox(height: 14),
                      Text('${card?['front'] ?? ''}',
                          style: const TextStyle(
                              fontSize: 18, fontWeight: FontWeight.w700)),
                      if (_revealed) ...[
                        const Divider(color: Zc.line, height: 26),
                        Text('${card?['back'] ?? ''}',
                            style: const TextStyle(
                                fontSize: 13, height: 1.7, color: Zc.text2)),
                      ] else
                        const Padding(
                          padding: EdgeInsets.only(top: 16),
                          child: Text('点「显示答案」翻面',
                              style:
                                  TextStyle(fontSize: 11, color: Zc.text3)),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                if (!_revealed)
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: () {
                        setState(() => _revealed = true);
                      },
                      child: const Text('显示答案'),
                    ),
                  )
                else
                  Row(children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => _review(false),
                        child: const Text('忘了（10 分钟后再来）',
                            style: TextStyle(fontSize: 12)),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton(
                        onPressed: () => _review(true),
                        child: const Text('记得',
                            style: TextStyle(fontSize: 12)),
                      ),
                    ),
                  ]),
              ],
            )
          : const ZcEmptyState(
              icon: Icons.style_outlined,
              title: '今天没有要复习的闪卡',
              hint: '记忆会在这里变成闪卡\n也可以点右上角刷新，把全部卡重新安排到今天',
            ),
    );
  }
}
