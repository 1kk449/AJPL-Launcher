import 'package:flutter/foundation.dart';

/// 主界面标签页索引（首页 / 版本库 / 下载中心 / 设置 / 日志）
/// 让页面内部（例如首页右上角的下载按钮）能切到别的标签页。
class ShellTabs extends ChangeNotifier {
  int _index = 0;

  int get index => _index;

  static const int home = 0;
  static const int library = 1;
  static const int download = 2;
  static const int settings = 3;
  static const int log = 4;

  void go(int i) {
    if (i == _index) return;
    _index = i;
    notifyListeners();
  }
}