import 'package:flutter/material.dart';

/// 下载中心的分类定义。
///
/// 右侧导航栏的「下载」子项和下载页内部都从这里取，避免两处硬编码不一致。
class DownloadCategory {
  const DownloadCategory(this.type, this.label, this.icon);

  /// Modrinth 的 project_type；'vanilla' 走 Mojang 清单
  final String type;
  final String label;
  final IconData icon;
}

const List<DownloadCategory> downloadCategories = <DownloadCategory>[
  DownloadCategory('vanilla', '原版游戏', Icons.videogame_asset_rounded),
  DownloadCategory('mod', 'Mod', Icons.extension_rounded),
  DownloadCategory('modpack', '整合包', Icons.inventory_2_rounded),
  DownloadCategory('datapack', '数据包', Icons.data_object_rounded),
  DownloadCategory('resourcepack', '资源包', Icons.image_rounded),
  DownloadCategory('shaderpack', '光影包', Icons.wb_sunny_rounded),
];

/// 取分类的中文名；找不到时回退到第一个分类，避免 firstWhere 抛异常。
String downloadCategoryLabel(String type) {
  for (final c in downloadCategories) {
    if (c.type == type) return c.label;
  }
  return downloadCategories.first.label;
}