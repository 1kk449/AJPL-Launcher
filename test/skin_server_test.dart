import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:ajpl_launcher/data/services/log_store.dart';
import 'package:ajpl_launcher/data/services/skin_server.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('本地 Yggdrasil 皮肤服务接口自检', () async {
    final probe = LocalSkinServer(LogStore());
    final root = await probe.start(
      uuid: 'e8b9fb05-2123-3fd4-9e91-485e10989765',
      name: '411',
      skin: _fakeSkin(),
      slim: false,
    );

    final client = HttpClient();

    final meta = await _get(client, root);
    final metaJson = jsonDecode(meta) as Map<String, dynamic>;
    expect(metaJson.containsKey('skinDomains'), true);
    expect(metaJson.containsKey('signaturePublickey'), true);
    expect((metaJson['skinDomains'] as List).contains('127.0.0.1'), true);

    final profile = await _get(
      client,
      '${root}sessionserver/session/minecraft/profile/e8b9fb0521233fd49e91485e10989765',
    );
    final profileJson = jsonDecode(profile) as Map<String, dynamic>;
    expect(profileJson['name'], '411');
    expect(profileJson['id'], 'e8b9fb0521233fd49e91485e10989765');
    final props = profileJson['properties'] as List;
    expect(props.length, 1);
    final textures = jsonDecode(
      utf8.decode(base64Decode((props.first as Map)['value'] as String)),
    ) as Map<String, dynamic>;
    final url = ((textures['textures'] as Map)['SKIN'] as Map)['url'] as String;
    expect(url.startsWith('http://127.0.0.1:'), true);

    final skinBytes = await _getBytes(client, url);
    expect(skinBytes.length, greaterThan(0));

    final join = await _post204(
      client,
      '${root}sessionserver/session/minecraft/join',
      '{"accessToken":"x","selectedProfile":"e8b9fb0521233fd49e91485e10989765","serverId":"1"}',
    );
    expect(join, 204);

    expect(probe.prefetchedMeta.isNotEmpty, true);
    client.close(force: true);
    await probe.stop();
  });
}

File _fakeSkin() {
  final dir = Directory.systemTemp.createTempSync('ajpl_skin_test');
  final file = File('${dir.path}\\test.png');
  final bytes = Uint8List(64 * 64 * 4 + 200);
  bytes[0] = 0x89;
  bytes[1] = 0x50;
  bytes[2] = 0x4E;
  bytes[3] = 0x47;
  file.writeAsBytesSync(bytes);
  return file;
}

Future<String> _get(HttpClient client, String url) async {
  final req = await client.getUrl(Uri.parse(url));
  final resp = await req.close();
  expect(resp.statusCode, 200);
  return resp.transform(utf8.decoder).join();
}

Future<List<int>> _getBytes(HttpClient client, String url) async {
  final req = await client.getUrl(Uri.parse(url));
  final resp = await req.close();
  expect(resp.statusCode, 200);
  expect(resp.headers.contentType?.mimeType, 'image/png');
  return resp.fold<List<int>>(<int>[], (a, b) => a..addAll(b));
}

Future<int> _post204(HttpClient client, String url, String body) async {
  final req = await client.postUrl(Uri.parse(url));
  req.headers.contentType = ContentType.json;
  req.write(body);
  final resp = await req.close();
  return resp.statusCode;
}
