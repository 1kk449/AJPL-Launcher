import 'dart:convert';

import 'package:ajpl_launcher/data/services/update_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const releasesJson = '''
[
  {
    "tag_name": "v1.0.0",
    "name": "AJPL 1.0.0",
    "body": "- stable release",
    "prerelease": false,
    "assets": [
      {"name": "AJPL.v1.0.0_Setup-Windows-x64.exe", "browser_download_url": "https://example.com/stable.exe"}
    ]
  },
  {
    "tag_name": "v1.0.1-beta",
    "name": "AJPL 1.0.1 beta",
    "body": "- beta release",
    "prerelease": true,
    "assets": [
      {"name": "AJPL.v1.0.1-beta_Setup-Windows-x64.exe", "browser_download_url": "https://example.com/beta.exe"}
    ]
  },
  {
    "tag_name": "v0.9.0",
    "name": "old",
    "body": "- old",
    "prerelease": false,
    "assets": [
      {"name": "AJPL.v0.9.0_Setup-Windows-x64.exe", "browser_download_url": "https://example.com/old.exe"}
    ]
  },
  {
    "tag_name": "v2.0.0",
    "name": "no installer",
    "body": "- missing asset",
    "prerelease": false,
    "assets": []
  }
]
''';

  void mockLocalVersion(String version) {
    PackageInfo.setMockInitialValues(
      appName: 'AJPL',
      packageName: 'ajpl_launcher',
      version: version,
      buildNumber: '',
      buildSignature: '',
    );
  }

  UpdateService buildService({
    int statusCode = 200,
    String body = releasesJson,
  }) {
    final client = MockClient(
      (request) async => http.Response(body, statusCode),
    );
    return UpdateService(client: client);
  }

  test('关闭测试版时只看正式版', () async {
    SharedPreferences.setMockInitialValues({'check_beta_update': false});
    mockLocalVersion('0.1.0');

    final release = await buildService().checkForUpdate();
    expect(release, isNotNull);
    expect(release!.tagName, 'v1.0.0');
    expect(release.downloadUrl, 'https://example.com/stable.exe');
  });

  test('开启测试版时取最新的预发布版本', () async {
    SharedPreferences.setMockInitialValues({'check_beta_update': true});
    mockLocalVersion('0.1.0');

    final release = await buildService().checkForUpdate();
    expect(release, isNotNull);
    expect(release!.tagName, 'v1.0.1-beta');
    expect(release.isPrerelease, isTrue);
    expect(release.downloadUrl, 'https://example.com/beta.exe');
  });

  test('本地已是最新时返回 null（没有安装包的版本会被跳过）', () async {
    SharedPreferences.setMockInitialValues({'check_beta_update': false});
    mockLocalVersion('2.0.0');

    final release = await buildService().checkForUpdate();
    expect(release, isNull);
  });

  test('HTTP 异常状态码抛出 UpdateCheckException', () async {
    SharedPreferences.setMockInitialValues({'check_beta_update': false});
    mockLocalVersion('0.1.0');

    expect(
      () => buildService(statusCode: 500).checkForUpdate(),
      throwsA(isA<UpdateCheckException>()),
    );
  });

  test('返回内容不是 JSON 时抛出 UpdateCheckException', () async {
    SharedPreferences.setMockInitialValues({'check_beta_update': false});
    mockLocalVersion('0.1.0');

    expect(
      () => buildService(body: '<html>rate limited</html>').checkForUpdate(),
      throwsA(isA<UpdateCheckException>()),
    );
  });

  test('beta 开关读写走 check_beta_update', () async {
    SharedPreferences.setMockInitialValues({});
    final service = buildService();

    expect(await service.isBetaEnabled(), isFalse);
    await service.setBetaEnabled(true);
    expect(await service.isBetaEnabled(), isTrue);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('check_beta_update'), isTrue);
  });

  test('本地版本读取自 PackageInfo', () async {
    mockLocalVersion('1.2.3');
    expect(await buildService().localVersion(), '1.2.3');
  });
}