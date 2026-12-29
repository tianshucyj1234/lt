import 'package:flutter_test/flutter_test.dart';
import 'package:zhiyi/core/l10n/zh_material_localizations.dart';

void main() {
  test('常用 Material 文案为中文化', () {
    const l = ZhMaterialLocalizations();
    expect(l.backButtonTooltip, '返回');
    expect(l.closeButtonTooltip, '关闭');
    expect(l.cancelButtonLabel, '取消');
    expect(l.okButtonLabel, '确定');
    expect(l.copyButtonLabel, '复制');
    expect(l.pasteButtonLabel, '粘贴');
    expect(l.modalBarrierDismissLabel, '关闭');
    expect(l.datePickerHelpText, '选择日期');
  });
}
