import 'package:ajpl_launcher/data/models/update_version.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Version 解析与比较', () {
    test('解析带 v 前缀和 beta 后缀', () {
      final v = Version.tryParse('v1.2.3-beta');
      expect(v, isNotNull);
      expect(v!.major, 1);
      expect(v.minor, 2);
      expect(v.patch, 3);
      expect(v.isPrerelease, isTrue);
      expect(v.normalized, '1.2.3-beta');
    });

    test('依次比较主、次、修订', () {
      expect(
        Version.tryParse('v1.2.0')!.isNewerThan(Version.tryParse('v1.1.9')!),
        isTrue,
      );
      expect(
        Version.tryParse('v2.0.0')!.isNewerThan(Version.tryParse('v1.99.99')!),
        isTrue,
      );
      // 数字比较而不是字符串比较
      expect(
        Version.tryParse('v1.0.12')!.isNewerThan(Version.tryParse('v1.0.9')!),
        isTrue,
      );
    });

    test('版本号相同时正式版大于测试版', () {
      final stable = Version.tryParse('v1.0.1')!;
      final beta = Version.tryParse('v1.0.1-beta')!;
      expect(stable.isNewerThan(beta), isTrue);
      expect(beta.isNewerThan(stable), isFalse);
    });

    test('相同版本不认为更新', () {
      final a = Version.tryParse('0.1.0')!;
      final b = Version.tryParse('v0.1.0')!;
      expect(a.isNewerThan(b), isFalse);
      expect(b.isNewerThan(a), isFalse);
    });

    test('非法 tag 返回 null', () {
      expect(Version.tryParse('nightly'), isNull);
      expect(Version.tryParse(''), isNull);
      expect(Version.tryParse(null), isNull);
    });
  });

  group('安装包文件名匹配', () {
    test('匹配 AJPL.v1.0.1_Setup-Windows-x64.exe', () {
      final url = GithubRelease.pickInstallerUrl([
        {
          'name': 'AJPL.v1.0.1_Setup-Windows-x64.exe',
          'browser_download_url': 'https://example.com/setup.exe',
        },
      ]);
      expect(url, 'https://example.com/setup.exe');
    });

    test('忽略架构不符、非 exe、前缀不符的文件', () {
      final url = GithubRelease.pickInstallerUrl([
        {
          'name': 'AJPL.v1.0.1_Setup-Windows-arm64.exe',
          'browser_download_url': 'https://example.com/arm.exe',
        },
        {
          'name': 'source-code.zip',
          'browser_download_url': 'https://example.com/src.zip',
        },
        {
          'name': 'Other.v1.0.1_Setup-Windows-x64.exe',
          'browser_download_url': 'https://example.com/other.exe',
        },
      ]);
      expect(url, isEmpty);
    });
  });

  test('parseGithubRelease 解析正文、预发布标记与下载地址', () {
    final release = parseGithubRelease({
      'tag_name': 'v1.0.1-beta',
      'name': 'AJPL 1.0.1 Beta',
      'body': '- 修复启动问题\n- 新增更新检查',
      'prerelease': false, // tag 带 beta 时也应视为预发布
      'assets': [
        {
          'name': 'AJPL.v1.0.1_Setup-Windows-x64.exe',
          'browser_download_url': 'https://example.com/setup.exe',
        },
      ],
    });

    expect(release, isNotNull);
    expect(release!.isPrerelease, isTrue);
    expect(release.hasInstaller, isTrue);
    expect(release.hasNotes, isTrue);
    expect(release.body, contains('更新检查'));
    expect(release.downloadUrl, 'https://example.com/setup.exe');
  });

  test('tag 非法的 Release 被跳过', () {
    final release = parseGithubRelease({
      'tag_name': 'latest',
      'body': 'no version',
      'assets': const [],
    });
    expect(release, isNull);
  });
}