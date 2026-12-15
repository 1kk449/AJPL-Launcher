import 'dart:io';

import 'package:flutter/foundation.dart';

/// 本机探测到的一个 Java 运行时
@immutable
class DetectedJava {
  const DetectedJava({
    required this.path,
    required this.versionString,
    required this.major,
    required this.source,
  });

  final String path;
  final String versionString;
  final int major;
  final String source;

  String get fileName => path.replaceAll('/', '\\').split('\\').last;
}

/// 轻量的 Java 扫描器：首次启动引导用，只要判断「某个大版本装没装」。
///
/// 不依赖设置里的候选池，直接看磁盘、注册表和 PATH；
/// 和 Java 管理页的扫描互相独立，避免那边改动影响引导流程。
///
/// 实现上分两步：先廉价地收集候选路径（不启动进程），
/// 再并发跑 `java -version`，这样 5 个版本能在 1 秒左右出结果。
class JavaProbe {
  const JavaProbe._();

  static const List<String> _commonRoots = <String>[
    r'C:\Program Files\Java',
    r'C:\Program Files (x86)\Java',
    r'C:\Program Files\Eclipse Adoptium',
    r'C:\Program Files (x86)\Eclipse Adoptium',
    r'C:\Program Files\Microsoft',
    r'C:\Program Files\Zulu',
    r'C:\Program Files\BellSoft',
  ];

  static const List<String> _regKeys = <String>[
    r'HKEY_LOCAL_MACHINE\SOFTWARE\JavaSoft\Java Runtime Environment',
    r'HKEY_LOCAL_MACHINE\SOFTWARE\JavaSoft\JDK',
    r'HKEY_LOCAL_MACHINE\SOFTWARE\JavaSoft\Java Development Kit',
    r'HKEY_LOCAL_MACHINE\SOFTWARE\Eclipse Adoptium\JDK',
    r'HKEY_LOCAL_MACHINE\SOFTWARE\Eclipse Adoptium\JRE',
    r'HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\JDK',
    r'HKEY_LOCAL_MACHINE\SOFTWARE\WOW6432Node\JavaSoft\Java Runtime Environment',
    r'HKEY_LOCAL_MACHINE\SOFTWARE\WOW6432Node\JavaSoft\JDK',
  ];

  static Future<List<DetectedJava>> scan({required String mcDir}) async {
    // key = 小写路径，value = (原始路径, 来源)
    final candidates = <String, (String, String)>{};

    void add(String path, String source) {
      final p = path.trim();
      if (p.isEmpty) return;
      final key = p.toLowerCase().replaceAll('/', '\\');
      candidates.putIfAbsent(key, () => (p, source));
    }

    // 1. .minecraft/runtime（官方启动器下载的 JRE）
    //    只下探两层：runtime/<name>/bin/java.exe 与 runtime/<name>/<sub>/bin/java.exe
    try {
      final runtime = Directory('$mcDir\\runtime');
      if (runtime.existsSync()) {
        for (final entry in runtime.listSync(followLinks: false)) {
          if (entry is! Directory) continue;
          add('${entry.path}\\bin\\java.exe', 'MC Runtime');
          try {
            for (final inner in entry.listSync(followLinks: false)) {
              if (inner is Directory) {
                add('${inner.path}\\bin\\java.exe', 'MC Runtime');
              }
            }
          } catch (_) {}
        }
      }
    } catch (_) {}

    // 2. 常见安装目录（只下探两层，别把整个盘扫了）
    for (final root in _commonRoots) {
      final dir = Directory(root);
      if (!dir.existsSync()) continue;
      add('$root\\bin\\java.exe', '系统安装');
      List<FileSystemEntity> subs;
      try {
        subs = dir.listSync(followLinks: false);
      } catch (_) {
        continue;
      }
      for (final sub in subs) {
        if (sub is! Directory) continue;
        add('${sub.path}\\bin\\java.exe', '系统安装');
        try {
          for (final inner in sub.listSync(followLinks: false)) {
            if (inner is Directory) {
              add('${inner.path}\\bin\\java.exe', '系统安装');
            }
          }
        } catch (_) {}
      }
    }

    // 3. 注册表 JavaHome（并发查询，避免 8 次串行 reg 卡住 UI）
    final regOuts = await Future.wait(_regKeys.map((key) async {
      try {
        final r = await Process.run('reg', ['query', key, '/s', '/f', 'JavaHome']);
        return (r.stdout as String?) ?? '';
      } catch (_) {
        return '';
      }
    }));
    for (final out in regOuts) {
      for (final line in out.split(RegExp(r'[\r\n]+'))) {
        final m = RegExp(r'JavaHome\s+REG_SZ\s+(.+)').firstMatch(line.trim());
        if (m == null) continue;
        add('${m.group(1)!.trim()}\\bin\\java.exe', '注册表');
      }
    }

    // 4. PATH 里的 java
    try {
      final r = await Process.run('where', ['java']);
      final out = (r.stdout as String?) ?? '';
      for (final line in out.split(RegExp(r'[\r\n]+'))) {
        add(line, 'PATH');
      }
    } catch (_) {}

    // 第二阶段：并发探测，每一条都是一个独立进程，串行会很慢
    final entries = candidates.values.toList();
    final probed = await Future.wait(entries.map((c) async {
      final parsed = await _probe(c.$1);
      return (c.$1, c.$2, parsed);
    }));

    // 同一个大版本只留一个（版本号最高的那个）
    final byMajor = <int, DetectedJava>{};
    for (final item in probed) {
      final parsed = item.$3;
      if (parsed == null) continue;
      final major = parsed.$1;
      final candidate = DetectedJava(
        path: item.$1,
        versionString: parsed.$2,
        major: major,
        source: item.$2,
      );
      final exist = byMajor[major];
      if (exist == null ||
          _compareVersion(candidate.versionString, exist.versionString) > 0) {
        byMajor[major] = candidate;
      }
    }

    final result = byMajor.values.toList()
      ..sort((a, b) => b.major.compareTo(a.major));
    return result;
  }

  /// 返回 (major, versionString)，探测失败返回 null
  static Future<(int, String)?> _probe(String javaPath) async {
    try {
      if (!File(javaPath).existsSync()) return null;
      final r = await Process.run(javaPath, ['-version']);
      final out = '${r.stderr ?? ''}\n${r.stdout ?? ''}';
      final m = RegExp(r'version "([^"]+)"').firstMatch(out);
      if (m == null) return null;
      final version = m.group(1)!;
      final major = _parseMajor(version);
      if (major == null) return null;
      return (major, version);
    } catch (_) {
      return null;
    }
  }

  static int? _parseMajor(String version) {
    final m = RegExp(r'^(\d+)(?:\.(\d+))?').firstMatch(version);
    if (m == null) return null;
    final first = int.tryParse(m.group(1)!);
    if (first == null) return null;
    if (first == 1) return int.tryParse(m.group(2) ?? '') ?? 8;
    return first;
  }

  /// 只比较前面几段数字，够用了
  static int _compareVersion(String a, String b) {
    List<int> parts(String v) => v
        .split(RegExp(r'[._+-]'))
        .map((s) => int.tryParse(s) ?? 0)
        .toList();
    final pa = parts(a);
    final pb = parts(b);
    for (var i = 0; i < 4; i++) {
      final x = i < pa.length ? pa[i] : 0;
      final y = i < pb.length ? pb[i] : 0;
      if (x != y) return x.compareTo(y);
    }
    return 0;
  }
}