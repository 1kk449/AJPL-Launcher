import 'dart:io';

/// 版本隔离（PCL 风格）：每个版本目录下有自己的 options.txt / mods / saves 等，
/// 游戏启动时 game_directory 指向 `versions/<版本>` 而不是 `.minecraft` 根目录。
///
/// 判定方式：版本目录里至少有 2 个“玩家数据”标志物，避免把只有 jar/json 的
/// 普通版本误判为隔离。
bool isVersionIsolated(String mcDir, String version) {
  final dir = Directory('$mcDir\\versions\\$version');
  if (!dir.existsSync()) return false;
  const markers = <String>[
    'options.txt',
    'mods',
    'saves',
    'resourcepacks',
    'shaderpacks',
    'config',
    'logs',
    'usercache.json',
  ];
  var hits = 0;
  for (final m in markers) {
    if (FileSystemEntity.typeSync('${dir.path}\\$m') !=
        FileSystemEntityType.notFound) {
      hits++;
    }
  }
  // 版本目录里已经有 mods 就明确是隔离实例
  if (FileSystemEntity.typeSync('${dir.path}\\mods') !=
      FileSystemEntityType.notFound) {
    return true;
  }
  return hits >= 2;
}

/// 该实例实际使用的游戏目录（版本隔离时为版本目录，否则为 .minecraft 根）。
String gameDirOf(String mcDir, String version) {
  if (version.isEmpty) return mcDir;
  final isolated = '$mcDir\\versions\\$version';
  return isVersionIsolated(mcDir, version) ? isolated : mcDir;
}

/// 该实例存放 mods / resourcepacks / shaderpacks 等资源的目录。
/// 说明：未隔离的版本仍然落在 .minecraft 根目录，此时与 gameDir 相同。
String modsDirOf(String mcDir, String version) => '${gameDirOf(mcDir, version)}\\mods';

/// 确保目录存在（用于安装资源前自动创建）。
void ensureDir(String path) {
  final dir = Directory(path);
  if (!dir.existsSync()) dir.createSync(recursive: true);
}
