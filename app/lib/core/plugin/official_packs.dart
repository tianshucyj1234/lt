import 'dart:convert';

import 'package:crypto/crypto.dart';

class OfficialPack {
  final String key;
  final String name;
  final String version;
  final String type;
  final String description;
  final List<String> permissions;

  const OfficialPack({
    required this.key,
    required this.name,
    required this.version,
    required this.type,
    required this.description,
    required this.permissions,
  });

  Map<String, dynamic> manifest() => {
        'plugin_key': key,
        'name': name,
        'version': version,
        'type': type,
        'author': 'official',
        'permissions': permissions,
        'description': description,
        'bundled': true,
      };

  String get sha256Hex => sha256
      .convert(utf8.encode(jsonEncode(manifest())))
      .toString();

  String get shortHash => sha256Hex.substring(0, 12);
}

/// 官方模板包（随 App 内置，随版本校验完整性）
const officialPacks = <OfficialPack>[
  OfficialPack(
    key: 'official.verify_code',
    name: '验证码速取',
    version: '1.0.0',
    type: 'template',
    description: '通知 / 分享里识别验证码，存为情景记忆并置顶提醒',
    permissions: ['notifications'],
  ),
  OfficialPack(
    key: 'official.screenshot_diagnose',
    name: '截图报错诊断',
    version: '1.0.0',
    type: 'template',
    description: '截图 OCR 后匹配本地诊断知识，给排查步骤',
    permissions: ['notifications'],
  ),
  OfficialPack(
    key: 'official.voice_minutes',
    name: '语音纪要',
    version: '1.0.0',
    type: 'template',
    description: '语音转写 → 纪要 → 行动项 → 待办（需配置模型；否则降级）',
    permissions: ['notifications', 'http.network'],
  ),
  OfficialPack(
    key: 'official.web_pdf_clip',
    name: '网页 / PDF 剪藏',
    version: '1.0.0',
    type: 'template',
    description: '分享链接抓正文 / 导入 PDF 提取正文，存为记忆',
    permissions: ['http.network'],
  ),
  OfficialPack(
    key: 'official.bill_express',
    name: '账单 · 快递 · 日程',
    version: '1.0.0',
    type: 'template',
    description: '金额 / 单号抽取，归档并生成跟进待办',
    permissions: ['notifications'],
  ),
];
