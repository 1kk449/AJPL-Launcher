import 'package:flutter/foundation.dart';

/// 首次启动引导里提供的 Java 运行时。
///
/// 安装包放在 GitHub Release 的 `Java` 标签下，点击下载时只打开浏览器，
/// 启动器不替用户静默安装。
@immutable
class JavaPackage {
  const JavaPackage({
    required this.major,
    required this.label,
    required this.url,
  });

  /// 主版本号，用于和本机扫描到的 Java 比对
  final int major;

  /// 展示名，例如 JDK 21
  final String label;

  /// 安装包直链
  final String url;

  String get fileName {
    final seg = Uri.parse(url).pathSegments;
    return seg.isEmpty ? url : seg.last;
  }
}

const String javaReleaseBase =
    'https://github.com/1kk449/AJPL-Launcher/releases/download/Java';

const List<JavaPackage> javaPackages = <JavaPackage>[
  JavaPackage(
    major: 8,
    label: 'JDK 8',
    url: '$javaReleaseBase/jdk-8-windows-x64_bin.exe',
  ),
  JavaPackage(
    major: 17,
    label: 'JDK 17',
    url: '$javaReleaseBase/jdk-17-windows-x64_bin.exe',
  ),
  JavaPackage(
    major: 21,
    label: 'JDK 21',
    url: '$javaReleaseBase/jdk-21-windows-x64_bin.exe',
  ),
  JavaPackage(
    major: 25,
    label: 'JDK 25',
    url: '$javaReleaseBase/jdk-25-windows-x64_bin.exe',
  ),
  JavaPackage(
    major: 26,
    label: 'JDK 26',
    url: '$javaReleaseBase/jdk-26-windows-x64_bin.exe',
  ),
];