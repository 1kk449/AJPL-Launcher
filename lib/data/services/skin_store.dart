import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';

import '../../core/ajpl_paths.dart';
import 'log_store.dart';

/// 离线皮肤存储。
///
/// 皮肤图片按「UUID（去横线）」命名存放在 `%APPDATA%\AJPL\skins\`，
/// 模型（经典 default / 纤细 slim）记在 `meta.json`。
/// 另外负责按需下载 authlib-injector.jar（游戏内生效必需）。
class SkinStore extends ChangeNotifier {
  SkinStore(this._log);

  final LogStore _log;

  /// authlib-injector 最新构建（1.2.8 / build 56）
  static const String injectorUrl =
      'https://authlib-injector.yushi.moe/artifact/56/authlib-injector-1.2.8.jar';

  Directory get dir => Directory('${AjplPaths.rootDir.path}\\skins');
  File get _metaFile => File('${dir.path}\\meta.json');
  File get injectorJar => File('${AjplPaths.rootDir.path}\\authlib-injector.jar');

  static String keyOf(String uuid) => uuid.replaceAll('-', '').toLowerCase();

  File fileFor(String uuid) => File('${dir.path}\\${keyOf(uuid)}.png');

  bool hasSkin(String uuid) {
    try {
      return fileFor(uuid).existsSync() && fileFor(uuid).lengthSync() > 0;
    } catch (_) {
      return false;
    }
  }

  /// `default`（经典）或 `slim`（纤细）
  String modelOf(String uuid) {
    final meta = _readMeta();
    final entry = meta[keyOf(uuid)];
    if (entry is Map && entry['model'] is String) {
      return entry['model'] as String;
    }
    return 'default';
  }

  bool isSlim(String uuid) => modelOf(uuid) == 'slim';

  /// 从用户选择的 PNG 导入皮肤
  Future<void> importSkin(String uuid, File source, {required bool slim}) async {
    final bytes = await source.readAsBytes();
    _validatePng(bytes, source.path);
    dir.createSync(recursive: true);
    final dest = fileFor(uuid);
    await dest.writeAsBytes(bytes, flush: true);
    final meta = _readMeta();
    meta[keyOf(uuid)] = <String, dynamic>{
      'model': slim ? 'slim' : 'default',
      'updatedAt': DateTime.now().toIso8601String(),
    };
    _writeMeta(meta);
    _log.info(
      '[皮肤] 已导入离线皮肤 ${keyOf(uuid)}.png'
      '（${slim ? 'slim' : 'classic'}, ${_be32(bytes, 16)}x${_be32(bytes, 20)}）',
    );
    notifyListeners();
  }

  Future<void> removeSkin(String uuid) async {
    final f = fileFor(uuid);
    try {
      if (f.existsSync()) f.deleteSync();
    } catch (_) {}
    final meta = _readMeta();
    meta.remove(keyOf(uuid));
    _writeMeta(meta);
    _log.info('[皮肤] 已移除离线皮肤 ${keyOf(uuid)}.png');
    notifyListeners();
  }

  /// 确保 authlib-injector.jar 就绪，返回路径；失败返回 null（不阻断启动）
  Future<String?> ensureInjector() async {
    try {
      if (injectorJar.existsSync() && injectorJar.lengthSync() > 100000) {
        return injectorJar.path;
      }
      _log.info('[皮肤] 正在下载 authlib-injector ...');
      final client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 20);
      try {
        final req = await client.getUrl(Uri.parse(injectorUrl));
        final resp = await req.close();
        if (resp.statusCode != 200) {
          throw Exception('下载 authlib-injector 失败: HTTP ${resp.statusCode}');
        }
        final buffer = BytesBuilder(copy: false);
        await for (final chunk in resp) {
          buffer.add(chunk);
        }
        final bytes = buffer.toBytes();
        if (bytes.length < 100000) {
          throw Exception('authlib-injector 下载不完整 (${bytes.length} 字节)');
        }
        AjplPaths.rootDir.createSync(recursive: true);
        await injectorJar.writeAsBytes(bytes, flush: true);
        _log.info('[皮肤] authlib-injector 就绪: ${injectorJar.path} (${bytes.length} 字节)');
        return injectorJar.path;
      } finally {
        client.close(force: true);
      }
    } catch (e) {
      _log.warn('[皮肤] authlib-injector 准备失败: $e');
      return null;
    }
  }

  Map<String, dynamic> _readMeta() {
    try {
      if (!_metaFile.existsSync()) return <String, dynamic>{};
      final decoded = jsonDecode(_metaFile.readAsStringSync());
      if (decoded is Map<String, dynamic>) return decoded;
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (_) {}
    return <String, dynamic>{};
  }

  void _writeMeta(Map<String, dynamic> meta) {
    try {
      dir.createSync(recursive: true);
      _metaFile.writeAsStringSync(jsonEncode(meta));
    } catch (e) {
      _log.warn('[皮肤] 写入 meta.json 失败: $e');
    }
  }

  int _be32(Uint8List bytes, int offset) {
    return (bytes[offset] << 24) |
        (bytes[offset + 1] << 16) |
        (bytes[offset + 2] << 8) |
        bytes[offset + 3];
  }

  void _validatePng(Uint8List bytes, String path) {
    if (bytes.length < 24) throw Exception('文件太小, 不是有效 PNG: $path');
    if (bytes[0] != 0x89 ||
        bytes[1] != 0x50 ||
        bytes[2] != 0x4E ||
        bytes[3] != 0x47) {
      throw Exception('不是合法的 PNG 文件: $path');
    }
    if (String.fromCharCodes(bytes.sublist(12, 16)) != 'IHDR') {
      throw Exception('PNG 缺少 IHDR 头: $path');
    }
    final w = _be32(bytes, 16);
    final h = _be32(bytes, 20);
    // 皮肤尺寸必须是 64x32 的整数倍（含 64x64 现代皮肤、128x128 HD 皮肤）
    final k = w / 64;
    final valid = w > 0 && h > 0 && w % 64 == 0 && (h == 32 * k || h == 64 * k);
    if (!valid) {
      throw Exception('皮肤尺寸 $w x $h 不合法, 应为 64x32 / 64x64 / 128x128 等');
    }
  }
}
