import 'package:flutter/foundation.dart';

import '../../core/download_categories.dart';

/// 下载中心当前选中的分类。
///
/// 提到 App 级别是因为右侧导航栏要能直接切到「Mod」「整合包」等子项，
/// 下载页再监听它做同步，两边共用一个状态。
class DownloadTabs extends ChangeNotifier {
  String _type = 'mod';

  String get type => _type;

  /// 切换分类；分类值来自 [downloadCategories]
  void go(String type) {
    if (type == _type) return;
    if (!downloadCategories.any((c) => c.type == type)) return;
    _type = type;
    notifyListeners();
  }
}