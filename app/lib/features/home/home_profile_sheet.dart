import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../core/settings/app_settings.dart';
import '../../core/theme/zc.dart';
import '../../core/ui/holo_panel.dart';

class HomeProfileSheet extends StatefulWidget {
  const HomeProfileSheet({super.key});

  @override
  State<HomeProfileSheet> createState() => _HomeProfileSheetState();
}

class _HomeProfileSheetState extends State<HomeProfileSheet> {
  late final TextEditingController _name =
      TextEditingController(text: AppSettings.instance.homeName);
  late final TextEditingController _slogan =
      TextEditingController(text: AppSettings.instance.homeSlogan);
  late final TextEditingController _tagline =
      TextEditingController(text: AppSettings.instance.homeTagline);
  String? _avatar = AppSettings.instance.avatarPath;
  String? _cover = AppSettings.instance.coverPath;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _slogan.dispose();
    _tagline.dispose();
    super.dispose();
  }

  bool _exists(String? path) =>
      path != null && path.isNotEmpty && File(path).existsSync();

  Future<String?> _pick(String slot) async {
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: slot == 'cover' ? 2048 : 1024,
        imageQuality: 86,
      );
      if (picked == null) return null;
      final dir = await getApplicationSupportDirectory();
      var ext = p.extension(picked.name).toLowerCase();
      if (ext.isEmpty) ext = '.jpg';
      final file = File(p.join(dir.path,
          'home_${slot}_${DateTime.now().millisecondsSinceEpoch}$ext'));
      await file.writeAsBytes(await picked.readAsBytes(), flush: true);
      return file.path;
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('没有选到图片，请检查相册权限后重试')));
      }
      return null;
    }
  }

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('名称不能为空')));
      return;
    }
    setState(() => _busy = true);
    await AppSettings.instance.setHomeProfile(
      name: _name.text,
      slogan: _slogan.text,
      tagline: _tagline.text,
      avatarPath: _avatar,
      coverPath: _cover,
      removeAvatar: _avatar == null,
      removeCover: _cover == null,
    );
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  Future<void> _reset() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('恢复默认外观？'),
        content: const Text('头像与背景将被移除，名称/标语恢复为默认值。'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('取消')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('恢复默认')),
        ],
      ),
    );
    if (ok != true) return;
    await AppSettings.instance.setHomeProfile(
      name: '知忆',
      slogan: '知人间冷暖，忆大爱无疆',
      tagline: '记录温暖，连接善意，让每一份记忆都有意义',
      removeAvatar: true,
      removeCover: true,
    );
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  Widget _preview(String? path, {double? height, bool avatar = false}) {
    final child = _exists(path)
        ? Image.file(File(path!), fit: BoxFit.cover,
            errorBuilder: (_, __, ___) =>
                avatar ? Image.asset('assets/app_icon.png', fit: BoxFit.cover) : const SizedBox.shrink())
        : (avatar
            ? Image.asset('assets/app_icon.png', fit: BoxFit.cover)
            : const Center(
                child: Text('未设置封面（使用星河玻璃背景）',
                    style: TextStyle(fontSize: 11, color: Zc.text3))));
    if (avatar) {
      return ClipOval(
          child: SizedBox(width: 62, height: 62, child: child));
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: SizedBox(
        height: height ?? 116,
        width: double.infinity,
        child: child,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(12, 10, 12, 10 + bottom),
        child: SingleChildScrollView(
          child: HoloPanel(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(children: [
                  const Expanded(
                    child: Text('主页外观与名称',
                        style: TextStyle(
                            fontSize: 17, fontWeight: FontWeight.w600)),
                  ),
                  IconButton(
                    tooltip: '关闭',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close, size: 20, color: Zc.text2),
                  ),
                ]),
                const SizedBox(height: 4),
                Row(children: [
                  _preview(_avatar, avatar: true),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Wrap(spacing: 8, runSpacing: 4, children: [
                      OutlinedButton(
                        onPressed: _busy
                            ? null
                            : () async {
                                final path = await _pick('avatar');
                                if (path != null && mounted) {
                                  setState(() => _avatar = path);
                                }
                              },
                        child: const Text('更换头像',
                            style: TextStyle(fontSize: 12)),
                      ),
                      TextButton(
                        onPressed: _avatar == null
                            ? null
                            : () => setState(() => _avatar = null),
                        child: const Text('移除', style: TextStyle(fontSize: 12)),
                      ),
                    ]),
                  ),
                ]),
                const SizedBox(height: 14),
                _preview(_cover),
                const SizedBox(height: 6),
                Wrap(spacing: 8, children: [
                  OutlinedButton(
                    onPressed: _busy
                        ? null
                        : () async {
                            final path = await _pick('cover');
                            if (path != null && mounted) {
                              setState(() => _cover = path);
                            }
                          },
                    child: const Text('更换主页背景', style: TextStyle(fontSize: 12)),
                  ),
                  TextButton(
                    onPressed: _cover == null
                        ? null
                        : () => setState(() => _cover = null),
                    child: const Text('移除背景', style: TextStyle(fontSize: 12)),
                  ),
                ]),
                const SizedBox(height: 10),
                TextField(
                  controller: _name,
                  maxLength: 18,
                  decoration: const InputDecoration(
                      labelText: '名字', hintText: '知忆'),
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: _slogan,
                  maxLength: 30,
                  decoration: const InputDecoration(
                      labelText: '标语', hintText: '知人间冷暖，忆大爱无疆'),
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: _tagline,
                  maxLength: 64,
                  decoration: const InputDecoration(
                      labelText: '副标语',
                      hintText: '记录温暖，连接善意，让每一份记忆都有意义'),
                ),
                const SizedBox(height: 8),
                const Text('图片与文字只保存在本机，不会自动上传。',
                    style: TextStyle(fontSize: 10.5, color: Zc.text3)),
                const SizedBox(height: 12),
                Row(children: [
                  TextButton(
                    onPressed: _busy ? null : _reset,
                    child: const Text('恢复默认', style: TextStyle(fontSize: 12)),
                  ),
                  const Spacer(),
                  FilledButton(
                    onPressed: _busy ? null : _save,
                    child: Text(_busy ? '保存中…' : '保存',
                        style: const TextStyle(fontSize: 13)),
                  ),
                ]),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
