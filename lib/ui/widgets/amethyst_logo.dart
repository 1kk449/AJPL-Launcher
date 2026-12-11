import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/ajpl_colors.dart';
class AmethystLogo extends StatelessWidget {
 const AmethystLogo({
 super.key,
 this.size = 28,
 this.glow = false,
 });

 final double size;
 final bool glow;

 @override
 Widget build(BuildContext context) {
 return RepaintBoundary(
 child: SizedBox(
 width: size,
 height: size,
 child: CustomPaint(
 painter: _AmethystPainter(
 size: size,
 glow: glow,
 ),
 ),
 ),
 );
 }
}

class _AmethystPainter extends CustomPainter {
 _AmethystPainter({
 required this.size,
 required this.glow,
 });

 final double size;
 final bool glow;

 @override
 void paint(Canvas canvas, Size size) {
 final cx = size.width / 2;
 final cy = size.height / 2;
 final r = size.width * 0.5;
 if (glow) {
 final glowPaint = Paint()
 ..shader = RadialGradient(
 center: Alignment.center,
 radius: 1.0,
 colors: [
 AjplColors.amethyst.withOpacity(0.45),
 AjplColors.amethystDeep.withOpacity(0.20),
 Colors.transparent,
 ],
 ).createShader(Rect.fromCircle(center: Offset(cx, cy), radius: r * 1.6));
 canvas.drawCircle(Offset(cx, cy), r * 1.6, glowPaint);
 }
 final outerPath = Path()
 ..moveTo(cx, cy - r)
 ..lineTo(cx + r, cy)
 ..lineTo(cx, cy + r)
 ..lineTo(cx - r, cy)
 ..close();

 final outerPaint = Paint()
 ..shader = const LinearGradient(
 begin: Alignment.topLeft,
 end: Alignment.bottomRight,
 colors: [
 AjplColors.amethystBright,
 AjplColors.amethyst,
 AjplColors.amethystDeep,
 ],
 ).createShader(Offset.zero & Size(size.width, size.width))
 ..style = PaintingStyle.fill;

 canvas.drawPath(outerPath, outerPaint);
 final outerStroke = Paint()
 ..color = AjplColors.lavender.withOpacity(0.9)
 ..style = PaintingStyle.stroke
 ..strokeWidth = size.width * 0.04;
 canvas.drawPath(outerPath, outerStroke);
 final innerR = r * 0.55;
 final innerPath = Path()
 ..moveTo(cx, cy - innerR)
 ..lineTo(cx + innerR, cy)
 ..lineTo(cx, cy + innerR)
 ..lineTo(cx - innerR, cy)
 ..close();

 final innerPaint = Paint()
 ..shader = const LinearGradient(
 begin: Alignment.topCenter,
 end: Alignment.bottomCenter,
 colors: [AjplColors.amethystBright, AjplColors.amethyst],
 ).createShader(Offset.zero & Size(size.width, size.width))
 ..style = PaintingStyle.fill;
 canvas.drawPath(innerPath, innerPaint);
 final facetPaint = Paint()
 ..color = Colors.white.withOpacity(0.55)
 ..style = PaintingStyle.fill
 ..blendMode = BlendMode.screen;
 final facetPath = Path()
 ..moveTo(cx, cy - r)
 ..lineTo(cx + r * 0.5, cy - r * 0.5)
 ..lineTo(cx, cy)
 ..lineTo(cx - r * 0.5, cy - r * 0.5)
 ..close();
 canvas.drawPath(facetPath, facetPaint);
 canvas.save();
 canvas.translate(cx, cy);
 canvas.rotate(math.pi / 4);
 final hi = r * 0.12;
 final highlight = Paint()..color = Colors.white.withOpacity(0.85);
 canvas.drawRRect(
 RRect.fromRectXY(
 Rect.fromCenter(center: Offset.zero, width: hi * 0.5, height: hi * 4),
 hi * 0.25,
 hi * 0.25,
 ),
 highlight,
 );
 canvas.restore();
 }

 @override
 bool shouldRepaint(covariant _AmethystPainter oldDelegate) {
 return oldDelegate.size != size || oldDelegate.glow != glow;
 }
}
