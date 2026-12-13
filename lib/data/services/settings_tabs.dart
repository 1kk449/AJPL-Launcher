import 'package:flutter/foundation.dart';

import '../../core/settings_sections.dart';

/// 设置页当前选中的分区（通用 / 个性化 / 其他）。
///
/// 侧栏点击子项写入，设置页监听后切换正文内容。
class SettingsTabs extends ChangeNotifier {
  String _section = settingsSections.first.type;

  String get section => _section;

  void go(String section) {
    if (section == _section) return;
    for (final s in settingsSections) {
      if (s.type == section) {
        _section = section;
        notifyListeners();
        return;
      }
    }
  }
}