import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'log_store.dart';

/// 微软正版登录（Minecraft Java Edition）。
///
/// 采用 **设备代码流（Device Code Flow）**：
/// 1. 向微软申请设备码，界面上显示 8 位 user_code，同时打开浏览器；
/// 2. 后台轮询 token 接口，直到用户在浏览器完成登录；
/// 3. 微软 access_token → Xbox Live → XSTS → Minecraft access_token；
/// 4. 拉取 Minecraft 玩家档案，得到正版 UUID 与玩家名。
///
/// 这里刻意 **不使用本地 HttpServer 回调**：设备码流没有本地监听端口，
/// 不涉及 StreamSink / StreamSubscription 生命周期，从结构上避免
/// 之前那类「StreamSink is bound to a stream」问题。
/// 网络层只用 dart:io HttpClient，不引入额外依赖。
const String kMsClientId = '514ef110-c225-41b9-bb4a-28e46ee02c92';

/// 必须走 **consumers**（个人微软账户，即 MSA）。
/// 用 /common 或租户专属端会报 AADSTS70011 invalid_scope：
/// 「The scope 'XboxLive.signin offline_access' is not configured for this tenant」，
/// 因为 XboxLive.signin 只在消费者平台上开放。
const String _authority = 'https://login.microsoftonline.com/consumers/oauth2/v2.0';
const String _msScope = 'XboxLive.signin offline_access';

class MsAuthException implements Exception {
  final String message;
  final String? code;
  const MsAuthException(this.message, {this.code});

  @override
  String toString() => message;
}

class DeviceCodeInfo {
  final String deviceCode;
  final String userCode;
  final String verificationUri;
  final int expiresInSeconds;
  final int intervalSeconds;
  final String message;

  const DeviceCodeInfo({
    required this.deviceCode,
    required this.userCode,
    required this.verificationUri,
    required this.expiresInSeconds,
    required this.intervalSeconds,
    required this.message,
  });
}

/// 一次完整的正版登录结果（Minecraft 侧凭据）
class MsSession {
  /// Minecraft 玩家名
  final String username;

  /// 正版 UUID（32 位十六进制，已带连字符）
  final String uuid;

  /// Minecraft access token（启动游戏用）
  final String accessToken;

  /// 微软 refresh_token（持久化保存，用于免登录刷新）
  final String? refreshToken;

  final DateTime expiresAt;

  const MsSession({
    required this.username,
    required this.uuid,
    required this.accessToken,
    required this.refreshToken,
    required this.expiresAt,
  });
}

class _Resp {
  final int status;
  final Map<String, dynamic> json;
  final String raw;
  const _Resp(this.status, this.json, this.raw);

  String get errorCode => (json['error'] as String?) ?? '';
  String get errorText {
    final desc = json['error_description'] as String?;
    if (desc != null && desc.isNotEmpty) return desc;
    final msg = json['errorMessage'] as String?;
    if (msg != null && msg.isNotEmpty) return msg;
    return raw.length > 300 ? raw.substring(0, 300) : raw;
  }
}

class MsAuthService {
  MsAuthService(this._log);

  final LogStore _log;
  final HttpClient _client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 20);

  bool _disposed = false;

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    try {
      _client.close(force: true);
    } catch (_) {}
  }

  // ---------------------------------------------------------------- 设备码

  Future<DeviceCodeInfo> requestDeviceCode() async {
    _log.info('[MSA] 正在向微软申请设备代码...');
    final resp = await _postForm('$_authority/devicecode', <String, String>{
      'client_id': kMsClientId,
      'scope': _msScope,
    });
    if (resp.status >= 400) {
      _throwHttp('申请设备代码失败', resp);
    }
    final deviceCode = resp.json['device_code'] as String?;
    final userCode = resp.json['user_code'] as String?;
    final uri = resp.json['verification_uri'] as String?;
    if (deviceCode == null || userCode == null || uri == null) {
      throw const MsAuthException('微软返回的设备代码数据不完整');
    }
    _log.info('[MSA] 设备代码: $userCode, 验证地址: $uri');
    return DeviceCodeInfo(
      deviceCode: deviceCode,
      userCode: userCode,
      verificationUri: uri,
      expiresInSeconds: (resp.json['expires_in'] as num?)?.toInt() ?? 900,
      intervalSeconds: (resp.json['interval'] as num?)?.toInt() ?? 5,
      message: (resp.json['message'] as String?) ?? '',
    );
  }

  /// 轮询等待用户在浏览器完成登录，成功后继续走 Xbox → Minecraft 链路。
  Future<MsSession> waitForDeviceLogin(
    DeviceCodeInfo info, {
    void Function(String status)? onStatus,
    bool Function()? isCancelled,
  }) async {
    var interval = info.intervalSeconds.clamp(3, 60);
    final deadline = DateTime.now().add(Duration(seconds: info.expiresInSeconds));
    onStatus?.call('等待在浏览器中完成登录...');

    while (DateTime.now().isBefore(deadline)) {
      if (_disposed || (isCancelled?.call() ?? false)) {
        throw const MsAuthException('登录已取消', code: 'cancelled');
      }
      await Future<void>.delayed(Duration(seconds: interval));
      if (_disposed || (isCancelled?.call() ?? false)) {
        throw const MsAuthException('登录已取消', code: 'cancelled');
      }

      final resp = await _postForm('$_authority/token', <String, String>{
        'grant_type': 'urn:ietf:params:oauth:grant-type:device_code',
        'client_id': kMsClientId,
        'device_code': info.deviceCode,
      });

      if (resp.status >= 200 && resp.status < 300) {
        final msToken = resp.json['access_token'] as String?;
        if (msToken == null || msToken.isEmpty) {
          throw const MsAuthException('微软未返回 access_token');
        }
        final refresh = resp.json['refresh_token'] as String?;
        _log.info('[MSA] 微软授权完成, 开始 Xbox Live 认证');
        onStatus?.call('微软授权完成, 正在验证 Xbox 账号...');
        return _exchangeForMinecraft(msToken, refresh);
      }

      switch (resp.errorCode) {
        case 'authorization_pending':
          continue;
        case 'slow_down':
          interval += 5;
          _log.debug('[MSA] 轮询过快, 间隔调整为 ${interval}s');
          continue;
        case 'authorization_declined':
          throw const MsAuthException('你已在浏览器中取消了微软登录');
        case 'expired_token':
        case 'bad_verification_code':
          throw const MsAuthException('设备代码已过期, 请重新发起登录');
        case '':
          _throwHttp('轮询登录状态失败', resp);
        default:
          _throwHttp('微软登录失败 (${resp.errorCode})', resp);
      }
    }
    throw const MsAuthException('等待登录超时, 请重新发起登录');
  }

  /// 用已保存的 refresh_token 静默刷新，返回全新的 Minecraft 凭据。
  Future<MsSession> refresh(String refreshToken) async {
    if (refreshToken.isEmpty) {
      throw const MsAuthException('refresh_token 为空, 请重新登录');
    }
    final resp = await _postForm('$_authority/token', <String, String>{
      'grant_type': 'refresh_token',
      'client_id': kMsClientId,
      'refresh_token': refreshToken,
      'scope': _msScope,
    });
    if (resp.status < 200 || resp.status >= 300) {
      if (resp.errorCode == 'invalid_grant') {
        throw const MsAuthException('微软登录已过期, 请在账号页重新登录');
      }
      _throwHttp('刷新微软令牌失败', resp);
    }
    final msToken = resp.json['access_token'] as String?;
    if (msToken == null || msToken.isEmpty) {
      throw const MsAuthException('刷新时微软未返回 access_token');
    }
    final newRefresh = resp.json['refresh_token'] as String? ?? refreshToken;
    _log.debug('[MSA] refresh_token 刷新成功, 继续换取 Minecraft 令牌');
    return _exchangeForMinecraft(msToken, newRefresh);
  }

  // ------------------------------------------------- Xbox → Minecraft 链路

  Future<MsSession> _exchangeForMinecraft(String msAccessToken, String? refreshToken) async {
    final xbl = await _postJson(
      'https://user.auth.xboxlive.com/user/authenticate',
      <String, dynamic>{
        'Properties': <String, dynamic>{
          'AuthMethod': 'RPS',
          'SiteName': 'user.auth.xboxlive.com',
          'RpsTicket': 'd=$msAccessToken',
          'UserTokens': <String>[],
        },
        'RelyingParty': 'http://auth.xboxlive.com',
        'TokenType': 'JWT',
      },
    );
    if (xbl.status < 200 || xbl.status >= 300) {
      _throwHttp('Xbox Live 认证失败', xbl);
    }
    final xblToken = xbl.json['Token'] as String?;
    final uhs = _displayClaimUhs(xbl.json);
    if (xblToken == null || uhs == null) {
      throw const MsAuthException('Xbox Live 返回数据不完整');
    }
    _log.debug('[MSA] Xbox Live 认证通过, uhs=$uhs');

    final xsts = await _postJson(
      'https://xsts.auth.xboxlive.com/xsts/authorize',
      <String, dynamic>{
        'Properties': <String, dynamic>{
          'SandboxId': 'RETAIL',
          'UserTokens': <String>[xblToken],
        },
        'RelyingParty': 'rp://api.minecraftservices.com/',
        'TokenType': 'JWT',
      },
    );

    if (xsts.status >= 400) {
      // XSTS 的业务错误放在 XErr 字段里
      final xerr = (xsts.json['XErr'] as num?)?.toInt();
      throw MsAuthException(_xstsErrorMessage(xerr, xsts.errorText));
    }
    final xstsToken = xsts.json['Token'] as String?;
    final xstsUhs = _displayClaimUhs(xsts.json) ?? uhs;
    if (xstsToken == null) {
      throw const MsAuthException('XSTS 返回数据不完整');
    }
    _log.debug('[MSA] XSTS 校验通过, 正在登录 Minecraft 服务');

    final mc = await _postJson(
      'https://api.minecraftservices.com/authentication/login_with_xbox',
      <String, dynamic>{'identityToken': 'XBL3.0 x=$xstsUhs;$xstsToken'},
    );
    if (mc.status == 403) {
      throw const MsAuthException(
        'Minecraft 服务拒绝了该应用 (403 Invalid app registration)。\n'
        '这通常意味着当前 Azure 应用未加入 Xbox 白名单, 个人自用可继续排查, 公开发布需申请 ID@Xbox',
      );
    }
    if (mc.status < 200 || mc.status >= 300) {
      _throwHttp('Minecraft 登录失败', mc);
    }
    final mcToken = mc.json['access_token'] as String?;
    if (mcToken == null || mcToken.isEmpty) {
      throw const MsAuthException('Minecraft 未返回 access_token');
    }
    final expiresIn = (mc.json['expires_in'] as num?)?.toInt() ?? 86400;
    _log.info('[MSA] 已获得 Minecraft 令牌, 正在拉取玩家档案');

    final profile = await _get(
      'https://api.minecraftservices.com/minecraft/profile',
      bearer: mcToken,
    );
    if (profile.status == 404) {
      throw const MsAuthException(
        '该微软账号未购买 Minecraft Java 版, 无法登录正版',
        code: 'noGame',
      );
    }
    if (profile.status == 401) {
      throw const MsAuthException('Minecraft 档案鉴权失败 (401), 请重新登录');
    }
    if (profile.status < 200 || profile.status >= 300) {
      _throwHttp('拉取 Minecraft 档案失败', profile);
    }
    final name = profile.json['name'] as String?;
    final id = profile.json['id'] as String?;
    if (name == null || id == null) {
      throw const MsAuthException('Minecraft 档案缺少玩家名或 UUID');
    }

    _log.info('[MSA] 正版登录成功: $name ($id)');
    return MsSession(
      username: name,
      uuid: _formatUuid(id),
      accessToken: mcToken,
      refreshToken: refreshToken,
      expiresAt: DateTime.now().add(Duration(seconds: expiresIn)),
    );
  }

  String? _displayClaimUhs(Map<String, dynamic> json) {
    final claims = json['DisplayClaims'] as Map<String, dynamic>?;
    final xui = claims?['xui'] as List<dynamic>?;
    if (xui == null || xui.isEmpty) return null;
    final first = xui.first as Map<String, dynamic>?;
    return first?['uhs'] as String?;
  }

  String _xstsErrorMessage(int? xerr, String fallback) {
    switch (xerr) {
      case 2148916233:
        return '该微软账号还没有 Xbox 档案。\n请先在浏览器打开 xbox.com 创建档案后再登录';
      case 2148916235:
        return '该账号所在地区不支持 Xbox Live';
      case 2148916236:
      case 2148916237:
        return '该账号需要完成成人验证 (韩国地区账号)';
      case 2148916238:
        return '未成年账号需要先加入 Xbox 家庭组才能登录';
      default:
        return 'XSTS 校验被拒绝${xerr != null ? ' (XErr=$xerr)' : ''}: $fallback';
    }
  }

  String _formatUuid(String id) {
    final hex = id.replaceAll('-', '');
    if (hex.length != 32) return id;
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-'
        '${hex.substring(16, 20)}-${hex.substring(20, 32)}';
  }

  Never _throwHttp(String what, _Resp resp) {
    _log.error('[MSA] $what: HTTP ${resp.status} ${resp.errorText}');
    if (resp.errorCode == 'invalid_scope' ||
        resp.errorText.contains('AADSTS70011')) {
      throw const MsAuthException(
        '微软拒绝了 scope (AADSTS70011)。\n'
        '请确认 Azure 应用「支持的账户类型」包含「个人 Microsoft 账户」, '
        '并且登录端点使用 /consumers 而不是 /common 或租户专属端点',
        code: 'invalid_scope',
      );
    }
    throw MsAuthException('$what: ${resp.errorText}', code: resp.errorCode);
  }

  // ------------------------------------------------------------- HTTP 基础

  Future<_Resp> _postForm(String url, Map<String, String> form) {
    return _send(() async {
      final req = await _client.postUrl(Uri.parse(url));
      req.headers.contentType =
          ContentType('application', 'x-www-form-urlencoded', charset: 'utf-8');
      req.write(Uri(queryParameters: form).query);
      return req;
    });
  }

  Future<_Resp> _postJson(String url, Object body) {
    return _send(() async {
      final req = await _client.postUrl(Uri.parse(url));
      req.headers.contentType = ContentType.json;
      req.headers.set('Accept', 'application/json');
      req.write(jsonEncode(body));
      return req;
    });
  }

  Future<_Resp> _get(String url, {String? bearer}) {
    return _send(() async {
      final req = await _client.getUrl(Uri.parse(url));
      req.headers.set('Accept', 'application/json');
      if (bearer != null) req.headers.set('Authorization', 'Bearer $bearer');
      return req;
    });
  }

  Future<_Resp> _send(Future<HttpClientRequest> Function() build) async {
    if (_disposed) throw const MsAuthException('登录服务已释放');
    try {
      final req = await build();
      final resp = await req.close();
      final text = await resp.transform(utf8.decoder).join();
      Map<String, dynamic> json = const <String, dynamic>{};
      if (text.isNotEmpty) {
        try {
          final decoded = jsonDecode(text);
          if (decoded is Map<String, dynamic>) json = decoded;
        } catch (_) {}
      }
      return _Resp(resp.statusCode, json, text);
    } on MsAuthException {
      rethrow;
    } on SocketException catch (e) {
      throw MsAuthException('网络连接失败: ${e.message}');
    } on TimeoutException {
      throw const MsAuthException('网络请求超时, 请检查网络后重试');
    } catch (e) {
      throw MsAuthException('网络请求异常: $e');
    }
  }
}
