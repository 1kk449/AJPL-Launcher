import 'package:flutter/material.dart';

import '../../core/ajpl_colors.dart';
import '../../core/download_categories.dart';
import '../../core/settings_sections.dart';
import 'amethyst_logo.dart';

/// 右侧竖向导航栏。
///
/// 布局参考 PCL / VersePC 的窄图标栏：最上面是品牌水晶，中间是主导航，
/// 「下载」「设置」是带子项的大项 —— 只有点开时才把子项列出来，
/// 最下面单独放账号入口。栏贴在窗口右边，所以选中指示条画在靠内容一侧。
///
/// hover 效果交给 InkWell 处理，不自己 setState，避免整列频繁重建。
class AjplSideNav extends StatefulWidget {
  const AjplSideNav({
    super.key,
    required this.currentIndex,
    required this.onTap,
    required this.downloadType,
    required this.onSelectDownloadType,
    required this.settingsSection,
    required this.onSelectSettingsSection,
    required this.onOpenAccount,
  });

  final int currentIndex;
  final ValueChanged<int> onTap;

  /// 下载中心当前分类（vanilla / mod / modpack / datapack / resourcepack / shaderpack）
  final String downloadType;
  final ValueChanged<String> onSelectDownloadType;

  /// 设置页当前分区（general / personalize / other）
  final String settingsSection;
  final ValueChanged<String> onSelectSettingsSection;

  final VoidCallback onOpenAccount;

  /// 栏宽。够容纳 4 个汉字的子分类标签，又不会挤占内容区。
  static const double width = 86;

  /// 「下载」在主栏里的下标，子分类挂在它下面
  static const int downloadIndex = 2;

  /// 「设置」在主栏里的下标，分区挂在它下面
  static const int settingsIndex = 3;

  /// 与 [AjplAppShell] 的页面顺序一一对应：首页、版本库、下载、设置、日志。
  static const _items = <_SideNavItemData>[
    _SideNavItemData(icon: Icons.home_rounded, label: '首页'),
    _SideNavItemData(icon: Icons.layers_rounded, label: '版本库'),
    _SideNavItemData(icon: Icons.download_rounded, label: '下载'),
    _SideNavItemData(icon: Icons.settings_rounded, label: '设置'),
    _SideNavItemData(icon: Icons.receipt_long_rounded, label: '日志'),
  ];

  @override
  State<AjplSideNav> createState() => _AjplSideNavState();
}

class _AjplSideNavState extends State<AjplSideNav> {
  /// 当前展开的大项下标；null 表示全部收起
  int? _expanded;

  @override
  void initState() {
    super.initState();
    // 启动时停在下载/设置页，就把它展开
    _expanded = _groupOf(widget.currentIndex);
  }

  @override
  void didUpdateWidget(covariant AjplSideNav oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 从别处（例如首页的下载按钮）跳到下载/设置页时，自动展开对应分组
    if (widget.currentIndex != oldWidget.currentIndex) {
      final group = _groupOf(widget.currentIndex);
      if (group != null) _expanded = group;
    }
  }

  /// 有子项的大项返回自身下标，其余返回 null
  static int? _groupOf(int index) {
    if (index == AjplSideNav.downloadIndex || index == AjplSideNav.settingsIndex) {
      return index;
    }
    return null;
  }

  void _handleTap(int index) {
    final hasChildren = _groupOf(index) != null;
    setState(() {
      if (!hasChildren) {
        // 点无子项的页面时收起所有分组，保持栏面干净
        _expanded = null;
      } else {
        // 点大项：没展开就展开；已经展开再点一次收起
        _expanded = _expanded == index ? null : index;
      }
    });
    widget.onTap(index);
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AjplColors.bgVoid,
      // 栏在右侧，分隔线画在左边缘
      shape: Border(left: BorderSide(color: AjplColors.border.withOpacity(0.55))),
      child: SizedBox(
        width: AjplSideNav.width,
        child: Column(
          children: [
            const SizedBox(height: 16),
            const AmethystLogo(size: 30, glow: true),
            const SizedBox(height: 16),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 14),
              child: Divider(height: 1, color: AjplColors.divider),
            ),
            const SizedBox(height: 6),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(vertical: 2),
                children: [
                  for (var i = 0; i < AjplSideNav._items.length; i++) ...[
                    _SideNavButton(
                      icon: AjplSideNav._items[i].icon,
                      label: AjplSideNav._items[i].label,
                      selected: i == widget.currentIndex,
                      expandable: _groupOf(i) != null,
                      expanded: _expanded == i,
                      onTap: () => _handleTap(i),
                    ),
                    // 子项用高度动画展开/收起，避免整列突然跳动
                    AnimatedSize(
                      duration: const Duration(milliseconds: 180),
                      curve: Curves.easeOutCubic,
                      alignment: Alignment.topCenter,
                      child: _expanded == i
                          ? Column(children: _buildSubItems(i))
                          : const SizedBox(width: double.infinity, height: 0),
                    ),
                  ],
                ],
              ),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 14),
              child: Divider(height: 1, color: AjplColors.divider),
            ),
            const SizedBox(height: 6),
            _SideNavButton(
              icon: Icons.person_outline_rounded,
              label: '账户',
              selected: false,
              onTap: widget.onOpenAccount,
            ),
            const SizedBox(height: 10),
          ],
        ),
      ),
    );
  }

  /// 展开后要显示的子项
  List<Widget> _buildSubItems(int index) {
    if (index == AjplSideNav.downloadIndex) {
      return [
        const SizedBox(height: 2),
        for (final c in downloadCategories)
          _SideNavSubButton(
            icon: c.icon,
            label: c.label,
            selected: widget.currentIndex == AjplSideNav.downloadIndex &&
                c.type == widget.downloadType,
            onTap: () => widget.onSelectDownloadType(c.type),
          ),
        const SizedBox(height: 2),
      ];
    }
    if (index == AjplSideNav.settingsIndex) {
      return [
        const SizedBox(height: 2),
        for (final s in settingsSections)
          _SideNavSubButton(
            icon: s.icon,
            label: s.label,
            selected: widget.currentIndex == AjplSideNav.settingsIndex &&
                s.type == widget.settingsSection,
            onTap: () => widget.onSelectSettingsSection(s.type),
          ),
        const SizedBox(height: 2),
      ];
    }
    return const [];
  }
}

class _SideNavItemData {
  const _SideNavItemData({required this.icon, required this.label});
  final IconData icon;
  final String label;
}

/// 一级导航项：图标在上、标签在下；有子项时右上角带展开箭头。
class _SideNavButton extends StatelessWidget {
  const _SideNavButton({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.expandable = false,
    this.expanded = false,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final bool expandable;
  final bool expanded;

  @override
  Widget build(BuildContext context) {
    final color = selected ? AjplColors.amethystBright : AjplColors.textMuted;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      child: SizedBox(
        height: 56,
        child: Material(
          color: selected ? AjplColors.amethyst.withOpacity(0.14) : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            hoverColor: AjplColors.bgSurface,
            splashColor: AjplColors.amethyst.withOpacity(0.16),
            child: Stack(
              children: [
                if (selected)
                  Positioned(
                    left: 0,
                    top: 13,
                    bottom: 13,
                    child: Container(
                      width: 2,
                      decoration: BoxDecoration(
                        color: AjplColors.amethystBright,
                        borderRadius: BorderRadius.circular(1),
                      ),
                    ),
                  ),
                Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(icon, size: 21, color: color),
                      const SizedBox(height: 5),
                      Text(
                        label,
                        style: TextStyle(
                          color: color,
                          fontSize: 10,
                          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                          letterSpacing: 0.2,
                        ),
                      ),
                    ],
                  ),
                ),
                // 展开/收起指示，箭头朝向表达当前状态
                if (expandable)
                  Positioned(
                    right: 7,
                    top: 9,
                    child: Icon(
                      expanded ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                      size: 13,
                      color: selected
                          ? AjplColors.amethystBright.withOpacity(0.85)
                          : AjplColors.textMuted.withOpacity(0.7),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 二级分类项：比一级矮一些，图标在左、标签在右，形成缩进层级。
class _SideNavSubButton extends StatelessWidget {
  const _SideNavSubButton({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? AjplColors.amethystBright : AjplColors.textMuted;

    return Padding(
      padding: const EdgeInsets.only(left: 8, right: 8, bottom: 1),
      child: SizedBox(
        height: 34,
        child: Material(
          color: selected ? AjplColors.amethyst.withOpacity(0.10) : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            hoverColor: AjplColors.bgSurface,
            splashColor: AjplColors.amethyst.withOpacity(0.14),
            child: Stack(
              children: [
                if (selected)
                  Positioned(
                    left: 0,
                    top: 8,
                    bottom: 8,
                    child: Container(
                      width: 2,
                      decoration: BoxDecoration(
                        color: AjplColors.amethystBright,
                        borderRadius: BorderRadius.circular(1),
                      ),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.only(left: 8, right: 4),
                  child: Row(
                    children: [
                      Icon(icon, size: 12, color: color),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: color,
                            fontSize: 9.2,
                            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}