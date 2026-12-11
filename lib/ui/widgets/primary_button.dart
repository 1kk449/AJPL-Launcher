import 'package:flutter/material.dart';

import '../../core/ajpl_colors.dart';
import '../../core/ajpl_theme.dart';
class AjplPrimaryButton extends StatelessWidget {
 const AjplPrimaryButton({
 super.key,
 required this.label,
 required this.onPressed,
 this.icon,
 this.height = 56,
 this.fontSize = 16,
 this.enabled = true,
 });

 final String label;
 final IconData? icon;
 final VoidCallback? onPressed;
 final double height;
 final double fontSize;
 final bool enabled;

 @override
 Widget build(BuildContext context) {
 final dec = AjplTheme.launchButtonDecoration();
 return Opacity(
 opacity: enabled ? 1 : 0.45,
 child: Material(
 color: Colors.transparent,
 child: InkWell(
 onTap: enabled ? onPressed : null,
 borderRadius: BorderRadius.circular(18),
 child: Ink(
 decoration: dec,
 child: Container(
 height: height,
 alignment: Alignment.center,
 padding: const EdgeInsets.symmetric(horizontal: 24),
 child: Row(
 mainAxisSize: MainAxisSize.min,
 children: [
 if (icon != null) ...[
 Icon(icon, color: Colors.white, size: fontSize + 4),
 const SizedBox(width: 10),
 ],
 Text(
 label,
 style: TextStyle(
 color: Colors.white,
 fontSize: fontSize,
 fontWeight: FontWeight.w700,
 letterSpacing: 2.0,
 fontFamily: AjplTheme.brandFamily,
 ),
 ),
 ],
 ),
 ),
 ),
 ),
 ),
 );
 }
}
class AjplOutlineButton extends StatelessWidget {
 const AjplOutlineButton({
 super.key,
 required this.label,
 required this.onPressed,
 this.icon,
 this.height = 40,
 });

 final String label;
 final VoidCallback? onPressed;
 final IconData? icon;
 final double height;

 @override
 Widget build(BuildContext context) {
 return Material(
 color: Colors.transparent,
 child: InkWell(
 onTap: onPressed,
 borderRadius: BorderRadius.circular(12),
 child: Container(
 height: height,
 padding: const EdgeInsets.symmetric(horizontal: 14),
 alignment: Alignment.center,
 decoration: BoxDecoration(
 color: AjplColors.bgElevated,
 borderRadius: BorderRadius.circular(12),
 border: Border.all(color: AjplColors.borderStrong),
 ),
 child: Row(
 mainAxisSize: MainAxisSize.min,
 children: [
 if (icon != null) ...[
 Icon(icon, color: AjplColors.lavender, size: 16),
 const SizedBox(width: 6),
 ],
 Text(
 label,
 style: const TextStyle(
 color: AjplColors.textPrimary,
 fontSize: 12,
 fontWeight: FontWeight.w600,
 ),
 ),
 ],
 ),
 ),
 ),
 );
 }
}
