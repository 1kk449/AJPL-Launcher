import 'package:flutter/material.dart';

import '../../core/ajpl_colors.dart';
class SettingGroupCard extends StatelessWidget {
 const SettingGroupCard({
 super.key,
 required this.title,
 required this.icon,
 this.trailing,
 required this.children,
 });

 final String title;
 final IconData icon;
 final Widget? trailing;
 final List<Widget> children;

 @override
 Widget build(BuildContext context) {
 return Container(
 margin: const EdgeInsets.only(bottom: 14),
 decoration: BoxDecoration(
 color: AjplColors.bgCard,
 borderRadius: BorderRadius.circular(16),
 border: Border.all(color: AjplColors.border, width: 1),
 boxShadow: [
 BoxShadow(
 color: Colors.black.withOpacity(0.18),
 blurRadius: 12,
 offset: const Offset(0, 4),
 ),
 ],
 ),
 child: Column(
 crossAxisAlignment: CrossAxisAlignment.start,
 children: [
 Padding(
 padding: const EdgeInsets.fromLTRB(16, 14, 12, 10),
 child: Row(
 children: [
 Container(
 width: 28,
 height: 28,
 decoration: BoxDecoration(
 color: AjplColors.amethyst.withOpacity(0.16),
 borderRadius: BorderRadius.circular(8),
 border: Border.all(color: AjplColors.amethyst.withOpacity(0.4)),
 ),
 child: Icon(icon, color: AjplColors.amethystBright, size: 16),
 ),
 const SizedBox(width: 10),
 Text(
 title,
 style: const TextStyle(
 color: AjplColors.textPrimary,
 fontSize: 14,
 fontWeight: FontWeight.w700,
 letterSpacing: 0.5,
 ),
 ),
 const Spacer(),
 if (trailing != null) trailing!,
 ],
 ),
 ),
 const Divider(height: 1, color: AjplColors.divider, indent: 14, endIndent: 14),
 ...children,
 ],
 ),
 );
 }
}
class SettingRow extends StatelessWidget {
 const SettingRow({
 super.key,
 required this.label,
 required this.value,
 this.onTap,
 this.valueColor,
 this.icon,
 });

 final String label;
 final String value;
 final VoidCallback? onTap;
 final Color? valueColor;
 final IconData? icon;

 @override
 Widget build(BuildContext context) {
 return InkWell(
 onTap: onTap,
 child: Padding(
 padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
 child: Row(
 children: [
 if (icon != null) ...[
 Icon(icon, color: AjplColors.textMuted, size: 18),
 const SizedBox(width: 10),
 ],
 Expanded(
 child: Text(
 label,
 style: const TextStyle(
 color: AjplColors.textSecondary,
 fontSize: 13,
 ),
 ),
 ),
 const SizedBox(width: 12),
 Text(
 value,
 style: TextStyle(
 color: valueColor ?? AjplColors.textPrimary,
 fontSize: 13,
 fontWeight: FontWeight.w600,
 ),
 ),
 if (onTap != null) ...[
 const SizedBox(width: 6),
 const Icon(Icons.chevron_right_rounded, color: AjplColors.textMuted, size: 18),
 ],
 ],
 ),
 ),
 );
 }
}
class SettingToggleRow extends StatelessWidget {
 const SettingToggleRow({
 super.key,
 required this.label,
 required this.value,
 required this.onChanged,
 this.icon,
 this.subtitle,
 });

 final String label;
 final bool value;
 final ValueChanged<bool> onChanged;
 final IconData? icon;
 final String? subtitle;

 @override
 Widget build(BuildContext context) {
 return Padding(
 padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
 child: Row(
 children: [
 if (icon != null) ...[
 Icon(icon, color: AjplColors.textMuted, size: 18),
 const SizedBox(width: 10),
 ],
 Expanded(
 child: Column(
 crossAxisAlignment: CrossAxisAlignment.start,
 mainAxisSize: MainAxisSize.min,
 children: [
 Text(
 label,
 style: const TextStyle(color: AjplColors.textSecondary, fontSize: 13),
 ),
 if (subtitle != null) ...[
 const SizedBox(height: 2),
 Text(
 subtitle!,
 style: const TextStyle(color: AjplColors.textMuted, fontSize: 10.5),
 ),
 ],
 ],
 ),
 ),
 Switch.adaptive(
 value: value,
 onChanged: onChanged,
 activeColor: AjplColors.amethyst,
 activeTrackColor: AjplColors.amethystDeep,
 inactiveTrackColor: AjplColors.bgElevated,
 ),
 ],
 ),
 );
 }
}
