import 'package:flutter/material.dart';

import '../../core/ajpl_colors.dart';
import '../../core/ajpl_theme.dart';

class ModsPage extends StatelessWidget {
 const ModsPage({super.key});

 @override
 Widget build(BuildContext context) {
 return const _UnderConstruction(title: '下载');
 }
}

class _UnderConstruction extends StatelessWidget {
 const _UnderConstruction({required this.title});
 final String title;

 @override
 Widget build(BuildContext context) {
 return Scaffold(
 backgroundColor: AjplColors.bgVoid,
 body: Center(
 child: Column(
 mainAxisSize: MainAxisSize.min,
 children: [
 Icon(Icons.download_rounded, size: 64, color: AjplColors.lavender.withOpacity(0.5)),
 const SizedBox(height: 20),
 Text(
 '$title · 待开发',
 style: const TextStyle(
 color: AjplColors.textSecondary,
 fontSize: 16,
 fontWeight: FontWeight.w600,
 fontFamily: AjplTheme.brandFamily,
 letterSpacing: 1.2,
 ),
 ),
 ],
 ),
 ),
 );
 }
}
