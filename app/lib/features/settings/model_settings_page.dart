import 'package:flutter/material.dart';

import '../../core/provider/provider_service.dart';
import '../../core/theme/zc.dart';
import '../../widgets/zc_widgets.dart';
import 'usage_page.dart';

class ModelSettingsPage extends StatefulWidget {
  const ModelSettingsPage({super.key});

  @override
  State<ModelSettingsPage> createState() => _ModelSettingsPageState();
}

class _ModelSettingsPageState extends State<ModelSettingsPage> {
  List<ProviderInfo> _list = const [];
  bool _loading = true;

  static const _presets = <String, List<String>>{
    'OpenAI': ['https://api.openai.com/v1', 'gpt-4o-mini'],
    'DeepSeek': ['https://api.deepseek.com/v1', 'deepseek-chat'],
    '通义千问': ['https://dashscope.aliyuncs.com/compatible-mode/v1', 'qwen-plus'],
    'Kimi': ['https://api.moonshot.cn/v1', 'moonshot-v1-8k'],
    'Ollama（本机/局域网）': ['http://127.0.0.1:11434/v1', 'llama3.1'],
    'Anthropic': ['https://api.anthropic.com/v1', 'claude-3-5-sonnet-latest'],
    'Gemini': ['https://generativelanguage.googleapis.com/v1beta', 'gemini-2.0-flash'],
  };

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    final l = ProviderService.list();
    if (!mounted) return;
    setState(() {
      _list = l;
      _loading = false;
    });
  }

  Future<void> _add() async {
    final name = TextEditingController();
    final base = TextEditingController(text: _presets['OpenAI']![0]);
    final model = TextEditingController(text: _presets['OpenAI']![1]);
    final key = TextEditingController();
    final price = TextEditingController();
    String preset = 'OpenAI';
    String adapter = 'openai';

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => AlertDialog(
          title: const Text('添加模型'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  value: preset,
                  items: _presets.keys
                      .map((k) => DropdownMenuItem(value: k, child: Text(k, style: const TextStyle(fontSize: 13))))
                      .toList(),
                  onChanged: (v) {
                    if (v == null) return;
                    setSheet(() {
                      preset = v;
                      adapter = v == 'Anthropic'
                          ? 'anthropic'
                          : (v == 'Gemini' ? 'gemini' : 'openai');
                      base.text = _presets[v]![0];
                      model.text = _presets[v]![1];
                      if (name.text.isEmpty) name.text = v;
                    });
                  },
                  decoration: const InputDecoration(hintText: '预设'),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  value: adapter,
                  items: const ['openai', 'anthropic', 'gemini']
                      .map((a) => DropdownMenuItem(
                          value: a,
                          child: Text(a,
                              style: const TextStyle(fontSize: 13))))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setSheet(() => adapter = v);
                  },
                  decoration: const InputDecoration(hintText: '适配器'),
                ),
                const SizedBox(height: 10),
                TextField(
                    controller: name,
                    decoration: const InputDecoration(hintText: '名字（显示用）')),
                const SizedBox(height: 10),
                TextField(
                    controller: base,
                    decoration:
                        const InputDecoration(hintText: 'Base URL（含 /v1）')),
                const SizedBox(height: 10),
                TextField(
                    controller: model,
                    decoration: const InputDecoration(hintText: '模型名')),
                const SizedBox(height: 10),
                TextField(
                    controller: key,
                    obscureText: true,
                    decoration:
                        const InputDecoration(hintText: 'API Key（仅存本机，不落库明文）')),
                const SizedBox(height: 10),
                TextField(
                    controller: price,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                        hintText: '参考价：元 / 1k tokens（可留空用内置估算）')),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('取消')),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('保存')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    if (base.text.trim().isEmpty || model.text.trim().isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Base URL 和模型名不能为空')));
      return;
    }
    try {
      await ProviderService.add(
        name: name.text.trim().isEmpty ? preset : name.text.trim(),
        baseUrl: base.text.trim(),
        model: model.text.trim(),
        apiKey: key.text.trim(),
        adapter: adapter,
        pricePer1k: double.tryParse(price.text.trim()),
      );
      _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('模型已保存')));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('没保存成功，稍后再试')));
    }
  }

  Future<void> _test(ProviderInfo p) async {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('正在测试连接…')));
    final r = await ProviderService.test(p);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(r)));
  }

  Future<void> _delete(ProviderInfo p) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除模型'),
        content: Text('确定删除「${p.name}」？密钥也会一并清除。'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('取消')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('删除')),
        ],
      ),
    );
    if (ok != true) return;
    await ProviderService.remove(p.id);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: const Text('模型配置（BYOK）'),
        actions: [
          IconButton(
            tooltip: '费用与调用明细',
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => const UsagePage())),
            icon: const Icon(Icons.receipt_long_outlined,
                size: 20, color: Zc.text2),
          ),
          IconButton(
            tooltip: '添加模型',
            onPressed: _add,
            icon: const Icon(Icons.add, size: 22, color: Zc.text),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
          : _list.isEmpty
              ? const ZcEmptyState(
                  icon: Icons.key_outlined,
                  title: '还没有配置模型',
                  hint: '用你自己的 Key 接入：OpenAI 兼容 / DeepSeek / 通义 / Kimi / Ollama\nKey 只存本机（Keystore 加密），不上传',
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
                  children: [
                    const Text('密钥只保存在本机，不会上传；未配置模型时 AI 节点会自动降级为规则。',
                        style: TextStyle(fontSize: 12, height: 1.6, color: Zc.text2)),
                    const SizedBox(height: 14),
                    ..._list.map((p) => ZcCard(
                          margin: const EdgeInsets.only(bottom: 12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(p.name,
                                          style: const TextStyle(
                                              fontSize: 15,
                                              fontWeight: FontWeight.w600)),
                                      Text(p.adapter,
                                          style: const TextStyle(
                                              fontSize: 10,
                                              color: Zc.text3)),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  tooltip: '删除',
                                  onPressed: () => _delete(p),
                                  icon: const Icon(Icons.delete_outline,
                                      size: 20, color: Zc.text2),
                                ),
                              ]),
                              Text(p.model,
                                  style: const TextStyle(
                                      fontSize: 12, color: Zc.text2)),
                              const SizedBox(height: 4),
                              Text(p.baseUrl,
                                  style: const TextStyle(
                                      fontSize: 11, color: Zc.text3)),
                              const SizedBox(height: 10),
                              SizedBox(
                                height: 36,
                                child: OutlinedButton.icon(
                                  onPressed: () => _test(p),
                                  icon: const Icon(Icons.wifi_tethering,
                                      size: 16),
                                  label: const Text('测试连接',
                                      style: TextStyle(fontSize: 12.5)),
                                ),
                              ),
                            ],
                          ),
                        )),
                  ],
                ),
    );
  }
}
