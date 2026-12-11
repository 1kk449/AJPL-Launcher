import 'dart:io';

import 'package:ajpl_launcher/data/services/instance_paths.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory root;

  setUp(() {
    root = Directory.systemTemp.createTempSync('ajpl_instance_');
  });

  tearDown(() {
    if (root.existsSync()) root.deleteSync(recursive: true);
  });

  test('只有 jar/json 的普通版本不算隔离', () {
    Directory('${root.path}\\versions\\1.21.10').createSync(recursive: true);
    File('${root.path}\\versions\\1.21.10\\1.21.10.json').writeAsStringSync('{}');
    expect(isVersionIsolated(root.path, '1.21.10'), isFalse);
    expect(gameDirOf(root.path, '1.21.10'), root.path);
  });

  test('有 options.txt + mods 的版本算隔离', () {
    final v = '${root.path}\\versions\\1.20.1-Fabric';
    Directory('$v\\mods').createSync(recursive: true);
    File('$v\\options.txt').writeAsStringSync('fov:0.0');
    expect(isVersionIsolated(root.path, '1.20.1-Fabric'), isTrue);
    expect(gameDirOf(root.path, '1.20.1-Fabric'), v);
    expect(modsDirOf(root.path, '1.20.1-Fabric'), '$v\\mods');
  });

  test('版本目录不存在时回落 .minecraft 根', () {
    expect(isVersionIsolated(root.path, '不存在的版本'), isFalse);
    expect(gameDirOf(root.path, '不存在的版本'), root.path);
  });
}
