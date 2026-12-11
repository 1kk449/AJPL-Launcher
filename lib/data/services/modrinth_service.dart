import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'log_store.dart';

class ModrinthProject {
  ModrinthProject({
    required this.id,
    required this.slug,
    required this.title,
    required this.description,
    required this.projectType,
    required this.downloads,
    required this.categories,
    required this.iconUrl,
    required this.updated,
    required this.author,
    required this.latestVersion,
  });

  final String id;
  final String slug;
  final String title;
  final String description;
  final String projectType;
  final int downloads;
  final List<String> categories;
  final String? iconUrl;
  final DateTime? updated;
  final String? author;
  final String? latestVersion;

  factory ModrinthProject.fromJson(Map<String, dynamic> json) {
    return ModrinthProject(
      id: (json['project_id'] ?? json['id'] ?? '') as String,
      slug: (json['slug'] ?? '') as String,
      title: (json['title'] ?? '') as String,
      description: (json['description'] ?? '') as String,
      projectType: (json['project_type'] ?? '') as String,
      downloads: (json['downloads'] as num?)?.toInt() ?? 0,
      categories: (json['categories'] as List?)?.cast<String>() ?? const <String>[],
      iconUrl: json['icon_url'] as String?,
      updated: DateTime.tryParse((json['date_modified'] ?? '') as String),
      author: json['author'] as String?,
      latestVersion: json['latest_version'] as String?,
    );
  }
}

class ModrinthSearchPage {
  const ModrinthSearchPage({
    required this.hits,
    required this.totalHits,
    required this.offset,
    required this.limit,
  });

  final List<ModrinthProject> hits;
  final int totalHits;
  final int offset;
  final int limit;
}

class ModrinthFile {
  const ModrinthFile({
    required this.url,
    required this.filename,
    required this.size,
    required this.primary,
  });

  final String url;
  final String filename;
  final int size;
  final bool primary;

  factory ModrinthFile.fromJson(Map<String, dynamic> json) {
    return ModrinthFile(
      url: (json['url'] ?? '') as String,
      filename: (json['filename'] ?? '') as String,
      size: (json['size'] as num?)?.toInt() ?? 0,
      primary: (json['primary'] as bool?) ?? false,
    );
  }
}

class ModrinthVersion {
  const ModrinthVersion({
    required this.id,
    required this.projectId,
    required this.name,
    required this.versionNumber,
    required this.gameVersions,
    required this.loaders,
    required this.published,
    required this.files,
    this.downloads = 0,
    this.versionType = 'release',
  });

  final String id;
  final String projectId;
  final String name;
  final String versionNumber;
  final List<String> gameVersions;
  final List<String> loaders;
  final DateTime? published;
  final List<ModrinthFile> files;
  final int downloads;

  /// release / beta / alpha
  final String versionType;

  bool get isPrerelease => versionType != 'release';

  String get channelLabel {
    switch (versionType) {
      case 'beta':
        return '预览版';
      case 'alpha':
        return '内测版';
      default:
        return '正式版';
    }
  }

  ModrinthFile? get primaryFile {
    if (files.isEmpty) return null;
    for (final f in files) {
      if (f.primary) return f;
    }
    return files.first;
  }

  factory ModrinthVersion.fromJson(Map<String, dynamic> json) {
    return ModrinthVersion(
      id: (json['id'] ?? '') as String,
      projectId: (json['project_id'] ?? '') as String,
      name: (json['name'] ?? '') as String,
      versionNumber: (json['version_number'] ?? '') as String,
      gameVersions:
          (json['game_versions'] as List?)?.cast<String>() ?? const <String>[],
      loaders: (json['loaders'] as List?)?.cast<String>() ?? const <String>[],
      published: DateTime.tryParse((json['date_published'] ?? '') as String),
      downloads: (json['downloads'] as num?)?.toInt() ?? 0,
      versionType: (json['version_type'] ?? 'release') as String,
      files: (json['files'] as List?)
              ?.map((e) => ModrinthFile.fromJson(e as Map<String, dynamic>))
              .toList() ??
          const <ModrinthFile>[],
    );
  }
}

class ModrinthService {
  ModrinthService(this._log);

  final LogStore _log;

  static const String base = 'https://api.modrinth.com/v2';
  static const String _userAgent = 'AJPL/0.1.0 (AmethystJavaPortableLauncher)';

  final HttpClient _client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 20);

  void dispose() {
    try {
      _client.close(force: true);
    } catch (_) {}
  }

  Future<ModrinthSearchPage> search({
    required String projectType,
    String query = '',
    String? gameVersion,
    String? loader,
    String sort = 'relevance',
    int offset = 0,
    int limit = 20,
  }) async {
    // Modrinth 的项目类型叫 shader，界面里用的是 shaderpack
    final apiType = projectType == 'shaderpack' ? 'shader' : projectType;
    final facets = <List<String>>[
      <String>['project_type:$apiType'],
      if (gameVersion != null && gameVersion.isNotEmpty)
        <String>['versions:$gameVersion'],
      if (loader != null && loader.isNotEmpty) <String>['categories:$loader'],
    ];
    final uri = Uri.parse('$base/search').replace(queryParameters: <String, String>{
      'query': query,
      'limit': '$limit',
      'offset': '$offset',
      'index': sort,
      if (facets.isNotEmpty) 'facets': jsonEncode(facets),
    });
    _log.debug('[Modrinth] 搜索: $uri');
    final json = await _getJson(uri);
    final hits = (json['hits'] as List?)
            ?.map((e) => ModrinthProject.fromJson(e as Map<String, dynamic>))
            .toList() ??
        <ModrinthProject>[];
    return ModrinthSearchPage(
      hits: hits,
      totalHits: (json['total_hits'] as num?)?.toInt() ?? hits.length,
      offset: (json['offset'] as num?)?.toInt() ?? offset,
      limit: (json['limit'] as num?)?.toInt() ?? limit,
    );
  }

  Future<List<ModrinthVersion>> versions(
    String projectId, {
    String? gameVersion,
    String? loader,
  }) async {
    final params = <String, String>{
      if (gameVersion != null && gameVersion.isNotEmpty)
        'game_versions': jsonEncode(<String>[gameVersion]),
      if (loader != null && loader.isNotEmpty) 'loaders': jsonEncode(<String>[loader]),
    };
    final uri = Uri.parse('$base/project/$projectId/version')
        .replace(queryParameters: params.isEmpty ? null : params);
    final resp = await _get(uri);
    final list = (resp.json as List?) ?? const [];
    return list
        .map((e) => ModrinthVersion.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  /// 下载文件到指定路径，带进度回调；用 RandomAccessFile 同步写入，
  /// 不走 IOSink，避免之前那类 StreamSink 绑定问题。
  Future<File> download(
    ModrinthFile file,
    File dest, {
    void Function(int received, int total)? onProgress,
  }) async {
    dest.parent.createSync(recursive: true);
    final tmp = File('${dest.path}.part');
    final req = await _client.getUrl(Uri.parse(file.url));
    req.headers.set('User-Agent', _userAgent);
    final resp = await req.close();
    if (resp.statusCode != 200) {
      throw Exception('下载失败: HTTP ${resp.statusCode} ${file.filename}');
    }
    final total = resp.contentLength > 0 ? resp.contentLength : file.size;
    final raf = tmp.openSync(mode: FileMode.write);
    var received = 0;
    try {
      await for (final chunk in resp) {
        raf.writeFromSync(chunk);
        received += chunk.length;
        onProgress?.call(received, total);
      }
    } finally {
      raf.closeSync();
    }
    if (total > 0 && received != total) {
      _log.warn('[Modrinth] 文件大小不符: $received / $total, 已保留但不一定完整');
    }
    try {
      if (dest.existsSync()) dest.deleteSync();
    } catch (_) {}
    tmp.renameSync(dest.path);
    _log.info('[Modrinth] 已下载 ${file.filename} -> ${dest.path} (${received ~/ 1024} KB)');
    return dest;
  }

  Future<Map<String, dynamic>> _getJson(Uri uri) async {
    final resp = await _get(uri);
    final json = resp.json;
    if (json is! Map<String, dynamic>) {
      throw Exception('Modrinth 返回了非对象 JSON');
    }
    return json;
  }

  Future<_Resp> _get(Uri uri) async {
    try {
      final req = await _client.getUrl(uri);
      req.headers.set('User-Agent', _userAgent);
      req.headers.set('Accept', 'application/json');
      final resp = await req.close();
      final text = await resp.transform(utf8.decoder).join();
      if (resp.statusCode != 200) {
        final brief = text.length > 200 ? text.substring(0, 200) : text;
        throw Exception('Modrinth API ${resp.statusCode}: $brief');
      }
      return _Resp(jsonDecode(text));
    } on SocketException catch (e) {
      throw Exception('连接 Modrinth 失败: ${e.message}');
    } on TimeoutException {
      throw Exception('请求 Modrinth 超时, 请检查网络或代理');
    }
  }
}

class _Resp {
  const _Resp(this.json);
  final dynamic json;
}

/// 人类可读的下载量（1.86 亿 → 1.86 亿 / 186.0M）
String formatCount(int value) {
  if (value >= 100000000) {
    return '${(value / 100000000).toStringAsFixed(2)} 亿';
  }
  if (value >= 10000) {
    return '${(value / 10000).toStringAsFixed(1)} 万';
  }
  return '$value';
}

/// 相对时间：3 天前 / 2 小时前
String formatRelative(DateTime? time) {
  if (time == null) return '';
  final diff = DateTime.now().difference(time);
  if (diff.inDays >= 365) return '${diff.inDays ~/ 365} 年前';
  if (diff.inDays >= 30) return '${diff.inDays ~/ 30} 个月前';
  if (diff.inDays >= 1) return '${diff.inDays} 天前';
  if (diff.inHours >= 1) return '${diff.inHours} 小时前';
  if (diff.inMinutes >= 1) return '${diff.inMinutes} 分钟前';
  return '刚刚';
}

String formatBytes(int bytes) {
  if (bytes <= 0) return '0 B';
  const units = <String>['B', 'KB', 'MB', 'GB'];
  var value = bytes.toDouble();
  var unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit++;
  }
  final digits = value >= 100 || unit == 0 ? 0 : 1;
  return '${value.toStringAsFixed(digits)} ${units[unit]}';
}

int pageCount(int total, int limit) {
  if (limit <= 0) return 1;
  return math.max(1, (total + limit - 1) ~/ limit);
}
