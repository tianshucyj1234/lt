import 'package:flutter/material.dart';

import '../../core/db/zy_db.dart';
import '../../core/memory/memory_vector_service.dart';
import '../../core/theme/zc.dart';
import '../../widgets/zc_widgets.dart';

/// 检索调试：对比关键词命中与本地向量命中
class RetrievalDebugPage extends StatefulWidget {
  const RetrievalDebugPage({super.key});
  @override
  State<RetrievalDebugPage> createState() => _RetrievalDebugPageState();
}

class _RetrievalDebugPageState extends State<RetrievalDebugPage> {
  final _q = TextEditingController();
  List<Map<String, Object?>> _kw = const [];
  List<Map<String, Object?>> _vec = const [];
  bool _ran = false;
  bool _busy = false;
  int _indexed = 0;

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  Future<void> _run() async {
    final q = _q.text.trim();
    if (q.isEmpty || _busy) return;
    setState(() => _busy = true);
    final kw = ZyDb.instance.retrieveMemories(q, limit: 10);
    final n = await MemoryVectorService.indexAll();
    final vec = await MemoryVectorService.search(q, limit: 10);
    if (!mounted) return;
    setState(() {
      _kw = kw;
      _vec = vec;
      _indexed = n;
      _ran = true;
      _busy = false;
    });
  }

  Widget _list(List<Map<String, Object?>> items, {bool showScore = false}) {
    if (items.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 12),
        child: Text('没有命中', style: TextStyle(fontSize: 12, color: Zc.text3)),
      );
    }
    return Column(
      children: items
          .map((m) => ZcCard(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('${m['title'] ?? ''}',
                              style: const TextStyle(fontSize: 13)),
                          const SizedBox(height: 2),
                          Text('${m['layer'] ?? ''}',
                              style: const TextStyle(
                                  fontSize: 10.5, color: Zc.text3)),
                        ],
                      ),
                    ),
                    if (showScore)
                      Text(
                          ((m['score'] as num?) ?? 0).toStringAsFixed(2),
                          style: const TextStyle(
                              fontSize: 11, color: Zc.accent)),
                  ],
                ),
              ))
          .toList(),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(title: const Text('检索调试')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
        children: [
          const Text('本地混合检索：关键词（二元组/FTS5）+ 哈希向量的余弦相似度；不联网、不调用模型。',
              style: TextStyle(fontSize: 12, color: Zc.text2)),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(
              child: TextField(
                controller: _q,
                onSubmitted: (_) => _run(),
                style: const TextStyle(fontSize: 13, color: Zc.text),
                decoration: InputDecoration(
                  hintText: '输入测试问题…',
                  hintStyle: const TextStyle(fontSize: 12, color: Zc.text3),
                  filled: true,
                  fillColor: Colors.white.withOpacity(0.04),
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: Zc.line)),
                  enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: Zc.line)),
                ),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton(
              onPressed: _busy ? null : _run,
              child: Text(_busy ? '检索中…' : '检索',
                  style: const TextStyle(fontSize: 12.5)),
            ),
          ]),
          if (_ran) ...[
            const SizedBox(height: 10),
            Text(
                '向量模型：${MemoryVectorService.model} · 维度 ${MemoryVectorService.dim} · 已索引 $_indexed 条',
                style: const TextStyle(fontSize: 10.5, color: Zc.text3)),
            const SizedBox(height: 14),
            const ZcSectionTitle('关键词命中'),
            _list(_kw),
            const SizedBox(height: 10),
            const ZcSectionTitle('向量命中（score）'),
            _list(_vec, showScore: true),
          ],
        ],
      ),
    );
  }
}
