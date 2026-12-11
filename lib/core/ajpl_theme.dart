import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'ajpl_colors.dart';
class AjplTheme {
 AjplTheme._();
 static const String brandFamily = 'Orbitron';

 static TextTheme _buildTextTheme() {
 final base = GoogleFonts.interTextTheme();
 return base.copyWith(
 displayLarge: GoogleFonts.orbitron(
 textStyle: const TextStyle(
 fontSize: 28,
 fontWeight: FontWeight.w700,
 letterSpacing: 1.2,
 color: AjplColors.textPrimary,
 ),
 ),
 displayMedium: GoogleFonts.orbitron(
 textStyle: const TextStyle(
 fontSize: 22,
 fontWeight: FontWeight.w600,
 letterSpacing: 1.0,
 color: AjplColors.textPrimary,
 ),
 ),
 titleLarge: GoogleFonts.orbitron(
 textStyle: const TextStyle(
 fontSize: 18,
 fontWeight: FontWeight.w600,
 letterSpacing: 0.6,
 color: AjplColors.textPrimary,
 ),
 ),
 titleMedium: GoogleFonts.inter(
 textStyle: const TextStyle(
 fontSize: 15,
 fontWeight: FontWeight.w600,
 color: AjplColors.textPrimary,
 ),
 ),
 bodyMedium: GoogleFonts.inter(
 textStyle: const TextStyle(
 fontSize: 13,
 fontWeight: FontWeight.w400,
 color: AjplColors.textSecondary,
 height: 1.45,
 ),
 ),
 bodySmall: GoogleFonts.inter(
 textStyle: const TextStyle(
 fontSize: 11,
 fontWeight: FontWeight.w400,
 color: AjplColors.textMuted,
 ),
 ),
 labelLarge: GoogleFonts.inter(
 textStyle: const TextStyle(
 fontSize: 13,
 fontWeight: FontWeight.w600,
 letterSpacing: 0.4,
 color: AjplColors.textPrimary,
 ),
 ),
 );
 }

 static ThemeData dark() {
 final textTheme = _buildTextTheme();
 return ThemeData(
 useMaterial3: true,
 brightness: Brightness.dark,
 scaffoldBackgroundColor: AjplColors.bgDeep,
 colorScheme: const ColorScheme.dark(
 primary: AjplColors.amethyst,
 onPrimary: Colors.white,
 secondary: AjplColors.lavender,
 onSecondary: Colors.white,
 surface: AjplColors.bgSurface,
 onSurface: AjplColors.textPrimary,
 error: AjplColors.statusError,
 ),
 fontFamily: 'Inter',
 textTheme: textTheme,
 appBarTheme: AppBarTheme(
 backgroundColor: AjplColors.bgDeep,
 elevation: 0,
 centerTitle: false,
 titleTextStyle: GoogleFonts.orbitron(
 textStyle: const TextStyle(
 fontSize: 18,
 fontWeight: FontWeight.w700,
 letterSpacing: 1.2,
 color: AjplColors.textPrimary,
 ),
 ),
 iconTheme: const IconThemeData(color: AjplColors.lavender, size: 22),
 ),
 cardTheme: CardThemeData(
 color: AjplColors.bgCard,
 elevation: 0,
 margin: EdgeInsets.zero,
 shape: RoundedRectangleBorder(
 borderRadius: BorderRadius.circular(16),
 side: const BorderSide(color: AjplColors.border, width: 1),
 ),
 ),
 bottomNavigationBarTheme: const BottomNavigationBarThemeData(
 backgroundColor: AjplColors.bgVoid,
 selectedItemColor: AjplColors.amethystBright,
 unselectedItemColor: AjplColors.textMuted,
 type: BottomNavigationBarType.fixed,
 showUnselectedLabels: true,
 ),
 dividerTheme: const DividerThemeData(
 color: AjplColors.divider,
 thickness: 1,
 space: 1,
 ),
 iconTheme: const IconThemeData(
 color: AjplColors.lavender,
 size: 22,
 ),
 );
 }
 static BoxDecoration cardDecoration({
 bool hover = false,
 double radius = 16,
 Color? borderColor,
 }) {
 return BoxDecoration(
 color: hover ? AjplColors.bgCardHover : AjplColors.bgCard,
 borderRadius: BorderRadius.circular(radius),
 border: Border.all(
 color: borderColor ?? AjplColors.border,
 width: 1,
 ),
 boxShadow: [
 BoxShadow(
 color: Colors.black.withOpacity(0.25),
 blurRadius: 12,
 offset: const Offset(0, 4),
 ),
 ],
 );
 }
 static BoxDecoration backgroundDecoration() {
 return const BoxDecoration(
 gradient: LinearGradient(
 begin: Alignment.topCenter,
 end: Alignment.bottomCenter,
 colors: [AjplColors.bgDeep, AjplColors.bgVoid],
 ),
 );
 }
 static BoxDecoration launchButtonDecoration({double radius = 18}) {
 return BoxDecoration(
 gradient: AjplColors.amethystButtonGradient,
 borderRadius: BorderRadius.circular(radius),
 boxShadow: [
 BoxShadow(
 color: AjplColors.amethyst.withOpacity(0.45),
 blurRadius: 22,
 offset: const Offset(0, 8),
 ),
 BoxShadow(
 color: AjplColors.amethystDeep.withOpacity(0.35),
 blurRadius: 12,
 offset: const Offset(0, 2),
 ),
 ],
 );
 }
}
