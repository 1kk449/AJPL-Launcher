import 'package:flutter/material.dart';

import '../../core/ajpl_colors.dart';
import '../../core/ajpl_theme.dart';
import '../widgets/amethyst_logo.dart';
class AboutPage extends StatelessWidget {
 const AboutPage({super.key});

 @override
 Widget build(BuildContext context) {
 return Scaffold(
 backgroundColor: AjplColors.bgDeep,
 appBar: AppBar(
 backgroundColor: Colors.transparent,
 elevation: 0,
 leading: IconButton(
 icon: const Icon(Icons.arrow_back_rounded, color: AjplColors.lavender),
 onPressed: () => Navigator.of(context).pop(),
 ),
 title: const Text(
 '关于',
 style: TextStyle(
 color: AjplColors.textPrimary,
 fontSize: 14,
 fontWeight: FontWeight.w700,
 letterSpacing: 1.2,
 ),
 ),
 ),
 body: Container(
 decoration: AjplTheme.backgroundDecoration(),
 child: SafeArea(
 child: Column(
 children: [
 const SizedBox(height: 40),
 const AmethystLogo(size: 80, glow: true),
 const SizedBox(height: 16),
 const Text(
 'AJPL',
 style: TextStyle(
 color: AjplColors.textPrimary,
 fontSize: 32,
 fontWeight: FontWeight.w800,
 fontFamily: AjplTheme.brandFamily,
 letterSpacing: 2.6,
 ),
 ),
 const SizedBox(height: 6),
 Text(
 'Amethyst Java Portable Launcher',
 style: TextStyle(
 color: AjplColors.lavender.withOpacity(0.78),
 fontSize: 12,
 letterSpacing: 0.6,
 ),
 ),
 const SizedBox(height: 8),
 const Text(
 'v0.1.0',
 style: TextStyle(color: AjplColors.textMuted, fontSize: 11),
 ),
 const SizedBox(height: 32),
 const Padding(
 padding: EdgeInsets.symmetric(horizontal: 28),
 child: Text(
 '一个简单的 Minecraft Java 启动器 UI 框架.\n'
 '当前阶段聚焦 UI 还原与离线登录, 微软 OAuth 后续接入.\n'
 '紫水晶主题, 现代深色科技风, 扁平化圆角卡片.',
 textAlign: TextAlign.center,
 style: TextStyle(color: AjplColors.textSecondary, fontSize: 12, height: 1.6),
 ),
 ),
 const Spacer(),
 const Text(
 'Powered by Flutter · 2026',
 style: TextStyle(color: AjplColors.textMuted, fontSize: 10),
 ),
 const SizedBox(height: 28),
 ],
 ),
 ),
 ),
 );
 }
}
