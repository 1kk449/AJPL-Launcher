import 'dart:io';

import 'package:flutter/material.dart';

/// 从 64x64（或更高倍）皮肤图里裁出头部（含帽子/头发层）。
///
/// 皮肤贴图布局：头部皮肤在 (8,8) 起的 8x8，头部第二层（帽子层）在 (40,8)。
class SkinHead extends StatelessWidget {
  const SkinHead({
    super.key,
    required this.file,
    required this.size,
    this.showHat = true,
  });

  final File file;
  final double size;
  final bool showHat;

  @override
  Widget build(BuildContext context) {
    final scale = size / 8;
    return ClipRect(
      child: SizedBox(
        width: size,
        height: size,
        child: Stack(
          clipBehavior: Clip.hardEdge,
          children: [
            _layer(scale, Offset(-8 * scale, -8 * scale)),
            if (showHat) _layer(scale, Offset(-40 * scale, -8 * scale)),
          ],
        ),
      ),
    );
  }

  Widget _layer(double scale, Offset offset) {
    return Transform.translate(
      offset: offset,
      child: Image.file(
        file,
        width: 64 * scale,
        height: 64 * scale,
        fit: BoxFit.fill,
        filterQuality: FilterQuality.none,
        gaplessPlayback: true,
        errorBuilder: (_, __, ___) => SizedBox(
          width: size,
          height: size,
          child: const Icon(Icons.person_rounded),
        ),
      ),
    );
  }
}
