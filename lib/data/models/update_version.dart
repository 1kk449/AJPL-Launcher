/// GitHub Release 的版本号与实体解析。
///
/// tag 约定：`v主.次.修订`，测试版追加 `-beta`，例如：
///   v1.0.0
///   v1.0.1-beta
///
/// 比较规则：依次比较主、次、修订；三者都相同时，正式版 > 预发布版。
library;

/// 语义化版本（仅覆盖启动器需要的部分）。
class Version implements Comparable<Version> {
  const Version({
    required this.major,
    required this.minor,
    required this.patch,
    this.prerelease,
  });

  final int major;
  final int minor;
  final int patch;

  /// 非空表示预发布版本，例如 `beta`。目前 tag 约定只用 beta，
  /// 其他后缀也按预发布处理，保证正式版始终优先。
  final String? prerelease;

  bool get isPrerelease => prerelease != null && prerelease!.isNotEmpty;

  static final RegExp _pattern = RegExp(
    r'^(\d+)(?:\.(\d+))?(?:\.(\d+))?(?:-([0-9A-Za-z][0-9A-Za-z.\-]*))?$',
  );

  /// 解析 `v1.0.1`、`1.0.1`、`v1.0.1-beta` 等写法，无法识别时返回 null。
  static Version? tryParse(String? raw) {
    if (raw == null) return null;
    var text = raw.trim();
    if (text.isEmpty) return null;

    // 允许带前缀 v / V
    if (text.startsWith('v') || text.startsWith('V')) {
      text = text.substring(1);
    }
    // 去掉 build metadata，例如 1.0.1+12
    text = text.split('+').first;

    final match = _pattern.firstMatch(text);
    if (match == null) return null;
    return Version(
      major: int.parse(match.group(1)!),
      minor: int.tryParse(match.group(2) ?? '') ?? 0,
      patch: int.tryParse(match.group(3) ?? '') ?? 0,
      prerelease: match.group(4),
    );
  }

  @override
  int compareTo(Version other) {
    if (major != other.major) return major.compareTo(other.major);
    if (minor != other.minor) return minor.compareTo(other.minor);
    if (patch != other.patch) return patch.compareTo(other.patch);

    // 数字完全相同：正式版 > 测试版
    if (isPrerelease != other.isPrerelease) {
      return isPrerelease ? -1 : 1;
    }
    return 0;
  }

  /// this 是否比 other 新。
  bool isNewerThan(Version other) => compareTo(other) > 0;

  /// 归一化字符串，例如 `1.0.1-beta`。
  String get normalized =>
      '$major.$minor.$patch${isPrerelease ? '-$prerelease' : ''}';

  @override
  String toString() => normalized;
}

/// 一条 GitHub Release。
class GithubRelease {
  const GithubRelease({
    required this.tagName,
    required this.name,
    required this.body,
    required this.isPrerelease,
    required this.downloadUrl,
    required this.version,
  });

  /// 原始 tag，例如 `v1.0.1-beta`。
  final String tagName;

  /// Release 标题，可能为空。
  final String name;

  /// 更新内容（Markdown 原文）。
  final String body;

  /// 是否为预发布版本。tag 带 -beta 或 GitHub 标记 prerelease 时为 true。
  final bool isPrerelease;

  /// 匹配到的 Windows 安装包直链；未匹配到为空字符串。
  final String downloadUrl;

  final Version version;

  bool get hasInstaller => downloadUrl.isNotEmpty;

  bool get hasNotes => body.trim().isNotEmpty;

  String get displayName => name.trim().isEmpty ? tagName : name.trim();

  /// 安装包文件名要求（全部满足）：
  ///   - 小写后以 `ajpl` 开头
  ///   - 包含 `_setup-windows-x64`
  ///   - 以 `.exe` 结尾
  static const String _installerMarker = '_setup-windows-x64';

  /// 从 Release 的 assets 中挑出安装包下载地址，找不到返回空字符串。
  static String pickInstallerUrl(List<dynamic> assets) {
    for (final asset in assets) {
      if (asset is! Map<String, dynamic>) continue;

      final rawName = asset['name'];
      final rawUrl = asset['browser_download_url'];
      if (rawName is! String || rawUrl is! String || rawUrl.isEmpty) continue;

      final lower = rawName.toLowerCase();
      if (!lower.startsWith('ajpl')) continue;
      if (!lower.contains(_installerMarker)) continue;
      if (!lower.endsWith('.exe')) continue;

      return rawUrl;
    }
    return '';
  }
}

/// 把 GitHub API 返回的单条 Release JSON 解析成实体，tag 非法时返回 null。
GithubRelease? parseGithubRelease(Map<String, dynamic> json) {
  final rawTag = json['tag_name'];
  if (rawTag is! String) return null;

  final version = Version.tryParse(rawTag);
  if (version == null) return null;

  final rawAssets = json['assets'];
  final downloadUrl =
      rawAssets is List ? GithubRelease.pickInstallerUrl(rawAssets) : '';

  final rawBody = json['body'];
  final rawName = json['name'];

  return GithubRelease(
    tagName: rawTag,
    name: rawName is String ? rawName : '',
    body: rawBody is String ? rawBody : '',
    // tag 写 -beta 但作者忘了勾 prerelease 时，也按测试版处理
    isPrerelease: (json['prerelease'] as bool? ?? false) || version.isPrerelease,
    downloadUrl: downloadUrl,
    version: version,
  );
}