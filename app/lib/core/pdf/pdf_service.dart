import 'dart:io';

import 'package:syncfusion_flutter_pdf/pdf.dart';

/// PDF 正文抽取（纯 Dart，通过 Syncfusion 文本提取）
class PdfService {
  PdfService._();

  static Future<String> extractText(String path) async {
    final bytes = await File(path).readAsBytes();
    final doc = PdfDocument(inputBytes: bytes);
    try {
      final text = PdfTextExtractor(doc).extractText();
      return text
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
    } finally {
      try {
        doc.dispose();
      } catch (_) {}
    }
  }
}
