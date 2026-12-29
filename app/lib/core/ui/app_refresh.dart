import 'package:flutter/foundation.dart';

/// 首页数据刷新信号：底部导航回到首页、后台数据变化时触发
final ValueNotifier<int> appDataRevision = ValueNotifier<int>(0);

void notifyAppDataChanged() {
  appDataRevision.value++;
}
