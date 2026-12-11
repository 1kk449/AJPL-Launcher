import 'package:flutter/material.dart';
class AjplColors {
 AjplColors._();
 static const Color bgVoid = Color(0xFF0A0911); // 几乎纯黑, 略带紫调
 static const Color bgDeep = Color(0xFF0F0D17); // 主背景
 static const Color bgSurface = Color(0xFF16131F); // 次背景
 static const Color bgCard = Color(0xFF1C1828); // 卡片底色 (深灰半透明质感)
 static const Color bgCardHover = Color(0xFF241F33);
 static const Color bgElevated = Color(0xFF2A2438); // 弹起层
 static const Color border = Color(0xFF2A2438); // 卡片细边框
 static const Color borderStrong = Color(0xFF3A3350);
 static const Color divider = Color(0xFF211C2E);
 static const Color amethyst = Color(0xFF9D4EDD); // 紫水晶主色
 static const Color amethystBright = Color(0xFFC77DFF); // 亮紫
 static const Color amethystDeep = Color(0xFF6B2BB5); // 深紫
 static const Color lavender = Color(0xFFB98CE0); // 薰衣草紫
 static const Color amethystDim = Color(0xFF5A3E80); // 暗紫
 static const Color textPrimary = Color(0xFFF2EBFF); // 主文本
 static const Color textSecondary = Color(0xFFA99FC0); // 次文本
 static const Color textMuted = Color(0xFF6E6483); // 弱化文本
 static const Color statusOk = Color(0xFF66D9A6); // 已安装/可启动
 static const Color statusWarn = Color(0xFFFFB668);
 static const Color statusError = Color(0xFFFF6B8A);
 static const Color statusInfo = Color(0xFF7FB3FF);
 static const LinearGradient amethystGradient = LinearGradient(
 begin: Alignment.topLeft,
 end: Alignment.bottomRight,
 colors: [Color(0xFF7B2CBF), Color(0xFF9D4EDD), Color(0xFFC77DFF)],
 );

 static const LinearGradient amethystButtonGradient = LinearGradient(
 begin: Alignment.centerLeft,
 end: Alignment.centerRight,
 colors: [Color(0xFF6B2BB5), Color(0xFF9D4EDD), Color(0xFFC77DFF)],
 );
 static const RadialGradient amethystGlow = RadialGradient(
 center: Alignment.center,
 radius: 0.8,
 colors: [Color(0xFF9D4EDD), Color(0xFF6B2BB5), Colors.transparent],
 stops: [0.0, 0.4, 1.0],
 );
}
