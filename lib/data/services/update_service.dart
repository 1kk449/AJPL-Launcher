import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/update_version.dart';

/// 更新检查失败时抛出，message 可以直接展示给用户。
class UpdateCheckException implements Exception {
  const UpdateCheckException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// GitHub Releases 更新检查服务（只做检查，不下载、不安装）。
class UpdateService {
  UpdateService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  static const String repo = '1kk449/AJPL-Launcher';
  static const String apiUrl =
      'https://api.github.com/repos/$repo/releases?per_page=30';

  /// 接收测试版更新的开关，默认关闭。
  static const String betaPrefKey = 'check_beta_update';

  /// PackageInfo 读取失败时的兜底版本，需与 pubspec.yaml 的 version 保持一致。
  static const String _fallbackVersion = '1.0.2-beta';

  /// 当前启动器版本，形如 `0.1.0`（与 tag 去掉 v 前缀后一致）。
  Future<String> localVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      final version = info.version.trim();
      if (version.isNotEmpty && version != '0.0.0') return version;
    } catch (_) {
      // 忽略，走兜底版本
    }
    return _fallbackVersion;
  }

  /// 是否允许接收 -beta 预发布版本。
  Future<bool> isBetaEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(betaPrefKey) ?? false;
  }

  Future<void> setBetaEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(betaPrefKey, enabled);
  }

  /// 检查是否有比本地更新的版本。
  ///
  /// 返回值：
  ///   - 有新版本：对应的 [GithubRelease]
  ///   - 已是最新：null
  ///   - 请求或解析失败：抛出 [UpdateCheckException]
  Future<GithubRelease?> checkForUpdate() async {
    final localRaw = await localVersion();
    final local = Version.tryParse(localRaw);
    if (local == null) {
      throw UpdateCheckException('无法解析本地版本号：$localRaw');
    }

    final allowBeta = await isBetaEnabled();

    http.Response response;
    try {
      response = await _client
          .get(
            Uri.parse(apiUrl),
            headers: const {
              'Accept': 'application/vnd.github+json',
              'X-GitHub-Api-Version': '2022-11-28',
              // GitHub API 要求带 User-Agent，否则返回 403
              'User-Agent': 'AJPL-Launcher-UpdateChecker',
            },
          )
          .timeout(const Duration(seconds: 15));
    } on TimeoutException {
      throw const UpdateCheckException('请求超时，请检查网络连接后重试');
    } catch (e) {
      throw UpdateCheckException('网络请求失败：$e');
    }

    if (response.statusCode == 403 || response.statusCode == 429) {
      throw const UpdateCheckException('GitHub 接口访问受限（请求过于频繁），请稍后再试');
    }
    if (response.statusCode != 200) {
      throw UpdateCheckException('GitHub 返回异常状态码：${response.statusCode}');
    }

    List<dynamic> payload;
    try {
      // Release 正文是 UTF-8，必须按字节解码，否则中文会乱码
      payload = jsonDecode(utf8.decode(response.bodyBytes)) as List<dynamic>;
    } catch (_) {
      throw const UpdateCheckException('更新列表解析失败');
    }

    GithubRelease? newest;
    for (final item in payload) {
      if (item is! Map<String, dynamic>) continue;

      final release = parseGithubRelease(item);
      if (release == null) continue;

      // 没有可用的 Windows 安装包就跳过
      if (!release.hasInstaller) continue;

      // 关闭“接收测试版更新”时，跳过所有预发布版本
      if (release.isPrerelease && !allowBeta) continue;

      // 必须比本地版本新
      if (!release.version.isNewerThan(local)) continue;

      if (newest == null || release.version.isNewerThan(newest.version)) {
        newest = release;
      }
    }

    return newest;
  }

  void dispose() => _client.close();
}