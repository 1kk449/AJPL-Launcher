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

/// 更新检查服务（只做检查，不下载、不安装）。
///
/// 主源是 GitHub Releases；GitHub 不可用（超时 / 限流 / 状态码异常 /
/// 解析失败）时自动切到 Gitee 的同名仓库做备用检测。
/// Gitee 没有 release 时不会报错，只是当作「没有新版本」。
class UpdateService {
  UpdateService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  static const String repo = '1kk449/AJPL-Launcher';
  static const String apiUrl =
      'https://api.github.com/repos/$repo/releases?per_page=30';

  /// Gitee 备用源，仓库地址 https://gitee.com/kk1449/ajpl-launcher
  static const String giteeRepo = 'kk1449/ajpl-launcher';
  static const String giteeApiUrl =
      'https://gitee.com/api/v5/repos/$giteeRepo/releases'
      '?page=1&per_page=30&direction=desc';

  /// 接收测试版更新的开关，默认关闭。
  static const String betaPrefKey = 'check_beta_update';

  /// PackageInfo 读取失败时的兜底版本，需与 pubspec.yaml 的 version 保持一致。
  static const String _fallbackVersion = '1.0.5-beta';

  /// 最近一次成功取到数据的源：`github` / `gitee`，没成功过为 null。
  /// 仅用于日志展示，界面不依赖它。
  String? lastSource;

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
  ///   - 两个源都请求/解析失败：抛出 [UpdateCheckException]
  Future<GithubRelease?> checkForUpdate() async {
    final localRaw = await localVersion();
    final local = Version.tryParse(localRaw);
    if (local == null) {
      throw UpdateCheckException('无法解析本地版本号：$localRaw');
    }

    final allowBeta = await isBetaEnabled();
    final releases = await _fetchReleases();

    GithubRelease? newest;
    for (final release in releases) {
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

  /// 先 GitHub，失败再 Gitee。
  Future<List<GithubRelease>> _fetchReleases() async {
    lastSource = null;
    try {
      final list = await _fetchGithub();
      lastSource = 'github';
      return list;
    } on UpdateCheckException catch (ghError) {
      try {
        final list = await _fetchGitee();
        lastSource = 'gitee';
        return list;
      } on UpdateCheckException catch (giteeError) {
        throw UpdateCheckException(
          '${ghError.message}\n备用源 Gitee 也不可用：${giteeError.message}',
        );
      }
    }
  }

  Future<List<GithubRelease>> _fetchGithub() async {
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
          .timeout(const Duration(seconds: 10));
    } on TimeoutException {
      throw const UpdateCheckException('GitHub 请求超时');
    } catch (e) {
      throw UpdateCheckException('GitHub 网络请求失败：$e');
    }

    if (response.statusCode == 403 || response.statusCode == 429) {
      throw const UpdateCheckException('GitHub 接口访问受限（请求过于频繁）');
    }
    if (response.statusCode != 200) {
      throw UpdateCheckException('GitHub 返回异常状态码：${response.statusCode}');
    }

    return _parseReleases(_decodeList(response, 'GitHub'));
  }

  Future<List<GithubRelease>> _fetchGitee() async {
    http.Response response;
    try {
      response = await _client
          .get(
            Uri.parse(giteeApiUrl),
            headers: const {
              'Accept': 'application/json',
              'User-Agent': 'AJPL-Launcher-UpdateChecker',
            },
          )
          .timeout(const Duration(seconds: 10));
    } on TimeoutException {
      throw const UpdateCheckException('Gitee 请求超时');
    } catch (e) {
      throw UpdateCheckException('Gitee 网络请求失败：$e');
    }

    if (response.statusCode == 401 || response.statusCode == 403) {
      throw UpdateCheckException('Gitee 拒绝访问（${response.statusCode}）');
    }
    if (response.statusCode == 404) {
      // 仓库还没有 release，或者仓库不存在；都当作「没有新版本」
      return const <GithubRelease>[];
    }
    if (response.statusCode != 200) {
      throw UpdateCheckException('Gitee 返回异常状态码：${response.statusCode}');
    }

    final payload = _decodeList(response, 'Gitee');
    final normalized = <Map<String, dynamic>>[];
    for (final item in payload) {
      if (item is Map) normalized.add(_normalizeGitee(item));
    }
    return _parseReleases(normalized);
  }

  /// Release 正文是 UTF-8，必须按字节解码，否则中文会乱码。
  List<dynamic> _decodeList(http.Response response, String source) {
    try {
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is List) return decoded;
      throw UpdateCheckException('$source 更新列表格式不正确');
    } on UpdateCheckException {
      rethrow;
    } catch (_) {
      throw UpdateCheckException('$source 更新列表解析失败');
    }
  }

  List<GithubRelease> _parseReleases(List<dynamic> payload) {
    final out = <GithubRelease>[];
    for (final item in payload) {
      if (item is! Map<String, dynamic>) continue;
      final release = parseGithubRelease(item);
      if (release != null) out.add(release);
    }
    return out;
  }

  /// Gitee 的附件可能挂在 `assets` 或 `attach_files` 下，
  /// 统一成 GitHub 的 `assets` 结构，复用同一个解析函数。
  Map<String, dynamic> _normalizeGitee(Map<dynamic, dynamic> raw) {
    final json = <String, dynamic>{};
    raw.forEach((key, value) => json['$key'] = value);

    final assets = <dynamic>[];
    final rawAssets = json['assets'];
    if (rawAssets is List) assets.addAll(rawAssets);
    final rawAttach = json['attach_files'];
    if (rawAttach is List) assets.addAll(rawAttach);
    json['assets'] = assets;
    return json;
  }

  void dispose() => _client.close();
}