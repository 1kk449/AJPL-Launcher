import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'log_store.dart';

/// 本地最小 Yggdrasil 皮肤服务（配合 authlib-injector 使用）。
///
/// 只实现皮肤相关的最小接口，用来把「离线账号 + 本地皮肤 PNG」
/// 喂给客户端：
///   - `GET /`                                     API 元数据（含 skinDomains）
///   - `POST /authserver/authenticate|refresh`      返回绑定角色的令牌
///   - `POST /authserver/validate|invalidate|signout` 一律 204
///   - `POST /sessionserver/session/minecraft/join`   204
///   - `GET  /sessionserver/session/minecraft/profile/{uuid}`  带 textures 属性
///   - `GET  /textures/{hash}.png`                皮肤文件本体
///
/// 生命周期纪律（踩过 StreamSink 那个坑之后刻意照这个来写）：
/// 先 cancel 订阅，再 close force；绝不复用同一个 sink 反复 flush。
class LocalSkinServer {
  LocalSkinServer(this._log);

  final LogStore _log;

  HttpServer? _server;
  StreamSubscription<HttpRequest>? _sub;

  String _profileKey = '';
  String _profileName = '';
  File? _skinFile;
  bool _slim = false;
  String _skinVersion = '';
  String _metaJson = '';

  bool get isRunning => _server != null;

  String? get apiRoot {
    final server = _server;
    if (server == null) return null;
    return 'http://127.0.0.1:${server.port}/';
  }

  /// 启动器技术规范要求的配置预获取参数（Base64 后的 API 元数据）
  String get prefetchedMeta => base64Encode(utf8.encode(_metaJson));

  Future<String> start({
    required String uuid,
    required String name,
    required File skin,
    required bool slim,
  }) async {
    await stop();
    _profileKey = uuid.replaceAll('-', '').toLowerCase();
    _profileName = name;
    _skinFile = skin;
    _slim = slim;
    // 客户端以 URL 最后一段的字符串作为材质缓存键，
    // 换皮肤后必须让它变化，否则会一直用旧缓存
    _skinVersion = _readVersion(skin);

    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _server = server;

    _metaJson = jsonEncode(<String, dynamic>{
      'meta': <String, dynamic>{
        'serverName': 'AJPL 本地皮肤',
        'implementationName': 'AJPL',
        'implementationVersion': '0.1.0',
      },
      'skinDomains': <String>['127.0.0.1', 'localhost'],
      'signaturePublickey': _publicKeyPem,
    });

    _sub = server.listen((request) {
      unawaited(_handle(request));
    });

    _log.info('[皮肤] 本地 Yggdrasil 已启动: ${apiRoot!} 角色=$name');
    return apiRoot!;
  }

  Future<void> stop() async {
    final sub = _sub;
    _sub = null;
    final server = _server;
    _server = null;
    try {
      await sub?.cancel();
    } catch (_) {}
    try {
      await server?.close(force: true);
    } catch (_) {}
    if (server != null) _log.debug('[皮肤] 本地 Yggdrasil 已关闭');
  }

  Future<void> _handle(HttpRequest request) async {
    final response = request.response;
    try {
      response.headers.set('Cache-Control', 'no-store');
      final path = request.uri.path;

      if (request.method == 'GET' && (path == '/' || path.isEmpty)) {
        await _sendJson(response, _metaJson);
        return;
      }

      if (request.method == 'POST') {
        switch (path) {
          case '/authserver/authenticate':
          case '/authserver/refresh':
            await _sendJson(
              response,
              jsonEncode(<String, dynamic>{
                'accessToken': _token,
                'clientToken': 'ajpl-local',
                'selectedProfile': <String, dynamic>{
                  'id': _profileKey,
                  'name': _profileName,
                },
                'availableProfiles': <dynamic>[
                  <String, dynamic>{'id': _profileKey, 'name': _profileName},
                ],
                'userType': 'legacy',
              }),
            );
            return;
          case '/authserver/validate':
          case '/authserver/invalidate':
          case '/authserver/signout':
          case '/sessionserver/session/minecraft/join':
            response.statusCode = HttpStatus.noContent;
            await response.close();
            return;
        }
      }

      const prefix = '/sessionserver/session/minecraft/profile/';
      if (request.method == 'GET' && path.startsWith(prefix)) {
        final requested = path.substring(prefix.length).toLowerCase();
        if (requested != _profileKey && requested != _profileName.toLowerCase()) {
          response.statusCode = HttpStatus.noContent;
          await response.close();
          return;
        }
        await _sendJson(
          response,
          jsonEncode(<String, dynamic>{
            'id': _profileKey,
            'name': _profileName,
            'properties': <dynamic>[
              <String, dynamic>{
                'name': 'textures',
                'value': base64Encode(utf8.encode(_texturesPayload())),
              },
            ],
          }),
        );
        return;
      }

      if (request.method == 'GET' &&
          (path.startsWith('/textures/') ||
              path.startsWith('/skins/MinecraftSkins/'))) {
        await _sendSkin(response);
        return;
      }

      response.statusCode = HttpStatus.notFound;
      await response.close();
    } catch (e) {
      _log.warn('[皮肤] 处理 ${request.uri} 失败: $e');
      try {
        response.statusCode = HttpStatus.internalServerError;
        await response.close();
      } catch (_) {}
    }
  }

  String _texturesPayload() {
    final port = _server?.port ?? 0;
    final skinNode = <String, dynamic>{
      'url': 'http://127.0.0.1:$port/textures/$_profileKey-$_skinVersion.png',
    };
    if (_slim) {
      skinNode['metadata'] = <String, dynamic>{'model': 'slim'};
    }
    return jsonEncode(<String, dynamic>{
      'timestamp': DateTime.now().millisecondsSinceEpoch,
      'profileId': _profileKey,
      'profileName': _profileName,
      'textures': <String, dynamic>{'SKIN': skinNode},
    });
  }

  Future<void> _sendSkin(HttpResponse response) async {
    final file = _skinFile;
    if (file == null || !file.existsSync()) {
      response.statusCode = HttpStatus.notFound;
      await response.close();
      return;
    }
    final bytes = await file.readAsBytes();
    response.headers.contentType = ContentType('image', 'png');
    response.headers.contentLength = bytes.length;
    response.add(bytes);
    await response.close();
  }

  Future<void> _sendJson(HttpResponse response, String body) async {
    response.headers.contentType = ContentType('application', 'json', charset: 'utf-8');
    response.write(body);
    await response.close();
  }

  String _readVersion(File file) {
    try {
      return file.lastModifiedSync().millisecondsSinceEpoch.toString();
    } catch (_) {
      return '0';
    }
  }

  static const String _token = 'ajpl-local-skin-token';

  /// Yggdrasil 元数据要求提供一个 PEM 公钥。
  /// 我们只在本地分发皮肤、不签发带签名的 textures（客户端对本地面板不做强制校验），
  /// 这里放一份结构合法的公钥以满足解析要求。
  static const String _publicKeyPem = '''-----BEGIN PUBLIC KEY-----
MIICIjANBgkqhkiG9w0BAQEFAAOCAg8AMIICCgKCAgEArGcNOOFIqLJSqoE3u0hj
tOEnOcET3wj9Drss1BE6sBqgPo0bMulOULhqjkc/uH/wyosYnzw3xaazJt87jTHh
J8BPMxCeQMoyEdRoS3Jnj1G0Kezj4A2b61PJJM1DpvDAcqQBYsrSdpBJ+52MjoGS
vJoeQO5XUlJVQm21/HmJnqsPhzcA6HgY71RHYE5xnhpWJiPxLKUPtmt6CNYUQQoS
o2v36XWgMmLBZhAbNOPxYX+1ioxKamjhLO29UhwtgY9U6PWEO7/SBfXzyRPTzhPV
2nHq7KJqd8IIrltslv6i/4FEM81ivS/mm+PN3hYlIYK6z6Ymii1nrQAplsJ67OGq
YHtWKOvpfTzOollugsRihkAG4OB6hM0Pr45jjC3TIc7eO7kOgIcGUGUQGuuugDEz
J1N9FFWnN/H6P9ukFeg5SmGC5+wmUPZZCtNBLr8o8sI5H7QhK7NgwCaGFoYuiAGL
gz3k/3YwJ40BbwQayQ2gIqenz+XOFIAlajv+/nyfcDvZH9vGNKP9lVcHXUT5YRnS
ZSHo5lwvVrYUrqEAbh/zDz8QMEyiujWvUkPhZs9fh6fimUGxtm8mFIPCtPJVXjeY
wD3Lvt3aIB1JHdUTJR3eEc4eIaTKMwMPyJRzVn5zKsitaZz3nn/cOA/wZC9oqyEU
mc9h6ZMRTRUEE4TtaJyg9lMCAwEAAQ==
-----END PUBLIC KEY-----''';
}
