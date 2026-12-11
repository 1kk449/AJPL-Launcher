import 'package:flutter/material.dart';

import '../../core/ajpl_colors.dart';
import '../../core/ajpl_theme.dart';
import '../../data/models/mc_instance.dart';
import 'primary_button.dart';
class InstanceCard extends StatelessWidget {
 const InstanceCard({
 super.key,
 required this.instance,
 required this.selected,
 required this.onSelect,
 required this.onLaunch,
 });

 final McInstance instance;
 final bool selected;
 final VoidCallback onSelect;
 final VoidCallback onLaunch;

 @override
 Widget build(BuildContext context) {
 final borderColor = selected
 ? AjplColors.amethyst.withOpacity(0.85)
 : AjplColors.border;
 final bg = selected
 ? AjplColors.amethystDeep.withOpacity(0.18)
 : AjplColors.bgCard;

 return Material(
 color: Colors.transparent,
 child: InkWell(
 onTap: onSelect,
 borderRadius: BorderRadius.circular(16),
 child: Container(
 decoration: BoxDecoration(
 color: bg,
 borderRadius: BorderRadius.circular(16),
 border: Border.all(color: borderColor, width: selected ? 1.4 : 1),
 boxShadow: [
 BoxShadow(
 color: Colors.black.withOpacity(0.2),
 blurRadius: 12,
 offset: const Offset(0, 4),
 ),
 ],
 ),
 padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
 child: Row(
 crossAxisAlignment: CrossAxisAlignment.center,
 children: [
 _InstanceIcon(loader: instance.modLoader),
 const SizedBox(width: 14),
 Expanded(
 child: Column(
 crossAxisAlignment: CrossAxisAlignment.start,
 mainAxisSize: MainAxisSize.min,
 children: [
 Text(
 instance.name,
 style: const TextStyle(
 color: AjplColors.textPrimary,
 fontSize: 15,
 fontWeight: FontWeight.w700,
 ),
 maxLines: 1,
 overflow: TextOverflow.ellipsis,
 ),
 const SizedBox(height: 8),
 Wrap(
 spacing: 10,
 runSpacing: 4,
 children: [
 _meta('版本', instance.version),
 _meta('模组', '${instance.modCount}'),
 _meta('资源包', '${instance.resourcePackCount}'),
 ],
 ),
 const SizedBox(height: 8),
 _StatusChip(status: instance.status),
 ],
 ),
 ),
 AjplOutlineButton(
 label: '启动',
 icon: Icons.play_arrow_rounded,
 onPressed: onLaunch,
 height: 36,
 ),
 ],
 ),
 ),
 ),
 );
 }

 Widget _meta(String k, String v) {
 return Text.rich(
 TextSpan(
 children: [
 TextSpan(
 text: '$k: ',
 style: const TextStyle(
 color: AjplColors.textMuted,
 fontSize: 11,
 ),
 ),
 TextSpan(
 text: v,
 style: const TextStyle(
 color: AjplColors.textSecondary,
 fontSize: 11,
 fontWeight: FontWeight.w500,
 ),
 ),
 ],
 ),
 );
 }
}

class _InstanceIcon extends StatelessWidget {
 const _InstanceIcon({required this.loader});
 final String? loader;

 @override
 Widget build(BuildContext context) {
 return Container(
 width: 48,
 height: 48,
 decoration: BoxDecoration(
 gradient: const LinearGradient(
 begin: Alignment.topLeft,
 end: Alignment.bottomRight,
 colors: [
 AjplColors.amethystDeep,
 AjplColors.amethyst,
 AjplColors.amethystBright,
 ],
 ),
 borderRadius: BorderRadius.circular(10),
 border: Border.all(color: AjplColors.lavender.withOpacity(0.55), width: 1),
 boxShadow: [
 BoxShadow(
 color: AjplColors.amethyst.withOpacity(0.45),
 blurRadius: 10,
 offset: const Offset(0, 3),
 ),
 ],
 ),
 child: Center(
 child: Text(
 (loader == null || loader!.isEmpty) ? 'MC' : loader!.toUpperCase().substring(0, 3),
 style: const TextStyle(
 color: Colors.white,
 fontWeight: FontWeight.w800,
 fontFamily: AjplTheme.brandFamily,
 fontSize: 13,
 letterSpacing: 0.6,
 ),
 ),
 ),
 );
 }
}

class _StatusChip extends StatelessWidget {
 const _StatusChip({required this.status});
 final InstanceStatus status;

 @override
 Widget build(BuildContext context) {
 return Container(
 padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
 decoration: BoxDecoration(
 color: status.color.withOpacity(0.14),
 borderRadius: BorderRadius.circular(6),
 border: Border.all(color: status.color.withOpacity(0.4)),
 ),
 child: Row(
 mainAxisSize: MainAxisSize.min,
 children: [
 Container(
 width: 6,
 height: 6,
 decoration: BoxDecoration(
 color: status.color,
 shape: BoxShape.circle,
 ),
 ),
 const SizedBox(width: 6),
 Text(
 '状态：${status.label}',
 style: TextStyle(
 color: status.color,
 fontSize: 10,
 fontWeight: FontWeight.w600,
 ),
 ),
 ],
 ),
 );
 }
}
