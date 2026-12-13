import 'package:flutter/material.dart';

/// 设置页的三个分区。
///
/// 右侧导航栏「设置」的子项和设置页正文都从这里取，保证两边一致。
class SettingsSection {
  const SettingsSection(this.type, this.label, this.icon, this.hint);

  final String type;
  final String label;
  final IconData icon;

  /// 分区副标题，显示在设置页标题旁边
  final String hint;
}

const List<SettingsSection> settingsSections = <SettingsSection>[
  SettingsSection('general', '通用', Icons.tune_rounded, '游戏目录、下载与资源来源'),
  SettingsSection('personalize', '个性化', Icons.palette_outlined, '窗口行为与更新'),
  SettingsSection('other', '其他', Icons.memory_rounded, 'JVM 内存与本地数据'),
];

SettingsSection settingsSectionOf(String type) {
  for (final s in settingsSections) {
    if (s.type == type) return s;
  }
  return settingsSections.first;
}