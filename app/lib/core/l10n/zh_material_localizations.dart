import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// 轻量中文 Material 文案：不引入 flutter_localizations（避免与 PDF 库的 intl 约束冲突）
class ZhMaterialLocalizations extends DefaultMaterialLocalizations {
  const ZhMaterialLocalizations();

  @override
  String get backButtonTooltip => '返回';
  @override
  String get closeButtonTooltip => '关闭';
  @override
  String get openAppDrawerTooltip => '打开导航菜单';
  @override
  String get cancelButtonLabel => '取消';
  @override
  String get closeButtonLabel => '关闭';
  @override
  String get continueButtonLabel => '继续';
  @override
  String get okButtonLabel => '确定';
  @override
  String get copyButtonLabel => '复制';
  @override
  String get cutButtonLabel => '剪切';
  @override
  String get pasteButtonLabel => '粘贴';
  @override
  String get selectAllButtonLabel => '全选';
  @override
  String get clearButtonTooltip => '清除';
  @override
  String get deleteButtonTooltip => '删除';
  @override
  String get moreButtonTooltip => '更多';
  @override
  String get showMenuTooltip => '显示菜单';
  @override
  String get drawerLabel => '导航菜单';
  @override
  String get popupMenuLabel => '菜单';
  @override
  String get menuDismissLabel => '关闭菜单';
  @override
  String get modalBarrierDismissLabel => '关闭';
  @override
  String get dialogLabel => '对话框';
  @override
  String get alertDialogLabel => '提示';
  @override
  String get bottomSheetLabel => '底部面板';
  @override
  String get searchFieldLabel => '搜索';
  @override
  String get datePickerHelpText => '选择日期';
  @override
  String get dateRangePickerHelpText => '选择日期范围';
  @override
  String get dateInputLabel => '输入日期';
  @override
  String get dateRangeStartLabel => '开始日期';
  @override
  String get dateRangeEndLabel => '结束日期';
  @override
  String get timePickerDialHelpText => '选择时间';
  @override
  String get timePickerInputHelpText => '输入时间';
  @override
  String get saveButtonLabel => '保存';
  @override
  String get refreshIndicatorSemanticLabel => '刷新';
}

class ZhMaterialLocalizationsDelegate
    extends LocalizationsDelegate<MaterialLocalizations> {
  const ZhMaterialLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) => locale.languageCode == 'zh';

  @override
  Future<MaterialLocalizations> load(Locale locale) =>
      SynchronousFuture<MaterialLocalizations>(
          const ZhMaterialLocalizations());

  @override
  bool shouldReload(covariant LocalizationsDelegate<MaterialLocalizations> old) =>
      false;
}
