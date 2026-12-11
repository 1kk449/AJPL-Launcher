import 'package:flutter/material.dart';

import '../../core/ajpl_colors.dart';
class AjplBottomNav extends StatelessWidget {
 const AjplBottomNav({
 super.key,
 required this.currentIndex,
 required this.onTap,
 });

 final int currentIndex;
 final ValueChanged<int> onTap;

 static const _items = <_NavItem>[
 _NavItem(icon: Icons.home_rounded, label: '首页'),
 _NavItem(icon: Icons.layers_rounded, label: '版本库'),
 _NavItem(icon: Icons.download_rounded, label: '下载'),
 _NavItem(icon: Icons.settings_rounded, label: '设置'),
 _NavItem(icon: Icons.receipt_long_rounded, label: '日志'),
 ];

 @override
 Widget build(BuildContext context) {
 return Container(
 decoration: BoxDecoration(
 color: AjplColors.bgVoid,
 border: Border(
 top: BorderSide(color: AjplColors.border.withOpacity(0.6), width: 1),
 ),
 ),
 child: SafeArea(
 top: false,
 child: Padding(
 padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
 child: Row(
 mainAxisAlignment: MainAxisAlignment.spaceAround,
 children: [
 for (var i = 0; i < _items.length; i++)
 Expanded(
 child: _NavItemButton(
 item: _items[i],
 selected: i == currentIndex,
 onTap: () => onTap(i),
 ),
 ),
 ],
 ),
 ),
 ),
 );
 }
}

class _NavItem {
 const _NavItem({required this.icon, required this.label});
 final IconData icon;
 final String label;
}

class _NavItemButton extends StatelessWidget {
 const _NavItemButton({
 required this.item,
 required this.selected,
 required this.onTap,
 });

 final _NavItem item;
 final bool selected;
 final VoidCallback onTap;

 @override
 Widget build(BuildContext context) {
 final color = selected ? AjplColors.amethystBright : AjplColors.textMuted;
 return InkWell(
 onTap: onTap,
 borderRadius: BorderRadius.circular(12),
 child: Padding(
 padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
 child: Column(
 mainAxisSize: MainAxisSize.min,
 children: [
 Icon(item.icon, color: color, size: 22),
 const SizedBox(height: 4),
 Text(
 item.label,
 style: TextStyle(
 color: color,
 fontSize: 10,
 fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
 ),
 ),
 ],
 ),
 ),
 );
 }
}
