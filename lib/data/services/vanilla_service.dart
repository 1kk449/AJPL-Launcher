import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'log_store.dart';

/// 下载源选项（与设置页「下载设置 - 下载源」一致）
class DlSource {
  DlSource._();
  static const String auto = '自动选择';
  static const String official = '官方源';
  static const String mirror = '镜像源';
  static const List<String> all = <String>[auto, official, mirror];
}

/// 版本清单里的一条（来自 Mojang version_manifest_v2）
class VanillaVersion {
  const VanillaVersion({
    required this.id,
    required this.type,
    required this.releaseTime,
    required this.url,
  });

  final String id;

  /// release / snapshot / old_beta / old_alpha
  final String type;
  final DateTime? releaseTime;
  final String url;

  String get channelLabel {
    switch (type) {
      case 'release':
        return '正式版';
      case 'snapshot':
        return '快照';
      case 'old_beta':
      case 'old_alpha':
        return '远古版';
      default:
        return type;
    }
  }

  /// 通道筛选用的键：release / snapshot / ancient
  String get channelKey {
    switch (type) {
      case 'snapshot':
        return 'snapshot';
      case 'old_beta':
      case 'old_alpha':
        return 'ancient';
      default:
        return 'release';
    }
  }

  factory VanillaVersion.fromJson(Map<String, dynamic> j) => VanillaVersion(
        id: (j['id'] ?? '') as String,
        type: (j['type'] ?? 'release') as String,
        releaseTime: DateTime.tryParse((j['releaseTime'] ?? '') as String),
        url: (j['url'] ?? '') as String,
      );
}

class _Job {
  _Job(this.url, this.file, this.size);
  final String url;
  final File file;
  final int size;
}

/// 原版游戏下载：版本清单、版本 JSON、客户端 jar、依赖库、资源文件。
///
/// 下载源：官方源走 Mojang，镜像源走 BMCLAPI，自动选择先试镜像再回落官方。
class VanillaService {
  VanillaService(this._log);

  final LogStore _log;

  static const String _officialManifest =
      'https://launchermeta.mojang.com/mc/game/version_manifest_v2.json';
  static const String _mirrorManifest =
      'https://bmclapi2.bangbang93.com/mc/game/version_manifest_v2.json';
  static const String _mirrorHost = 'bmclapi2.bangbang93.com';

  final HttpClient _client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 20)
    ..userAgent = 'AJPL/0.1.0 (AmethystJavaPortableLauncher)';

  int _conc = 8;

  /// BMCLAPI 现在会 302 跳到 14000 端口的节点，TLS 握手会失败；
  /// 一旦确认镜像不通就记住，后面不再每个文件都去试一遍。
  static bool _mirrorDead = false;

  /// 拉版本清单
  Future<List<VanillaVersion>> manifest(String source) async {
    final urls = <String>[];
    if (source == DlSource.official) {
      urls.add(_officialManifest);
    } else if (source == DlSource.mirror) {
      urls.add(_mirrorManifest);
    } else {
      // 官方优先：镜像当前跳转到 14000 端口会握手失败，放在后面兜底
      urls.addAll(<String>[_officialManifest, _mirrorManifest]);
    }

    Object? lastError;
    for (final url in urls) {
      try {
        final json = await _getJson(url);
        final list = (json['versions'] as List<dynamic>? ?? <dynamic>[])
            .map((e) => VanillaVersion.fromJson(e as Map<String, dynamic>))
            .toList();
        if (list.isEmpty) continue;
        _log.info('[原版] 版本清单加载成功 ${list.length} 条：$url');
        return list;
      } catch (e) {
        lastError = e;
        _log.warn('[原版] 版本清单失败 $url：$e');
      }
    }
    throw Exception('版本清单拉取失败：$lastError');
  }

  /// 官方地址 → 镜像地址
  static String mirrorize(String official) {
    try {
      final u = Uri.parse(official);
      final h = u.host;
      if (h == 'libraries.minecraft.net') {
        return 'https://$_mirrorHost/maven${u.path}';
      }
      if (h == 'resources.download.minecraft.net') {
        return 'https://$_mirrorHost/assets${u.path}';
      }
      if (h.contains('mojang.com')) {
        return 'https://$_mirrorHost${u.path}';
      }
      return official;
    } catch (_) {
      return official;
    }
  }

  /// 安装一个原版版本到 [mcDir]/versions/<id>
  Future<void> install({
    required VanillaVersion version,
    required String mcDir,
    required String source,
    required void Function(String stage, double progress) onProgress,
    required bool Function() cancelled,
    int parallel = 8,
  }) async {
    _conc = parallel.clamp(1, 32);
    final verDir = '$mcDir${Platform.pathSeparator}versions${Platform.pathSeparator}${version.id}';
    _ensure(verDir);

    onProgress('读取版本信息…', 0.01);
    // 1) 版本 json
    final metaJson = await _fetchJsonWithFallback(version.url, source);
    final metaFile = File('$verDir${Platform.pathSeparator}${version.id}.json');
    await metaFile.writeAsString(const JsonEncoder.withIndent('  ').convert(metaJson));

    // 2) 客户端 jar
    onProgress('下载客户端…', 0.05);
    final client = (metaJson['downloads'] as Map<String, dynamic>?)?['client']
        as Map<String, dynamic>?;
    final clientUrl = client?['url'] as String?;
    final jarFile = File('$verDir${Platform.pathSeparator}${version.id}.jar');
    if (clientUrl != null && clientUrl.isNotEmpty) {
      await _fetchFileWithFallback(
        clientUrl,
        jarFile,
        source,
        expectSize: (client?['size'] as num?)?.toInt() ?? 0,
      );
    } else {
      _log.warn('[原版] ${version.id} 没有 client 下载地址');
    }
    if (cancelled()) return;

    // 3) 依赖库
    final libJobs = <_Job>[];
    final libs = (metaJson['libraries'] as List<dynamic>? ?? <dynamic>[]);
    for (final raw in libs) {
      final lib = raw as Map<String, dynamic>;
      if (!_libAllowed(lib)) continue;
      final downloads = lib['downloads'] as Map<String, dynamic>?;
      if (downloads == null) continue;

      final artifact = downloads['artifact'] as Map<String, dynamic>?;
      final artPath = artifact?['path'] as String?;
      final artUrl = artifact?['url'] as String?;
      if (artPath != null && artUrl != null) {
        libJobs.add(_Job(
          artUrl,
          File('$mcDir${Platform.pathSeparator}libraries${Platform.pathSeparator}'
              '${artPath.replaceAll('/', Platform.pathSeparator)}'),
          (artifact?['size'] as num?)?.toInt() ?? 0,
        ));
      }

      // 老版本的原生库走 classifiers（natives-windows / natives-windows-64）
      final classifiers = downloads['classifiers'] as Map<String, dynamic>?;
      if (classifiers != null) {
        for (final entry in classifiers.entries) {
          if (!entry.key.startsWith('natives-windows')) continue;
          final info = entry.value as Map<String, dynamic>;
          final p = info['path'] as String?;
          final u = info['url'] as String?;
          if (p == null || u == null) continue;
          libJobs.add(_Job(
            u,
            File('$mcDir${Platform.pathSeparator}libraries${Platform.pathSeparator}'
                '${p.replaceAll('/', Platform.pathSeparator)}'),
            (info['size'] as num?)?.toInt() ?? 0,
          ));
        }
      }
    }
    _log.info('[原版] 依赖库 ${libJobs.length} 个');
    await _runJobs(
      libJobs,
      source,
      cancelled,
      (done, total) => onProgress('下载依赖库 $done / $total', 0.08 + 0.22 * (done / total)),
    );
    if (cancelled()) return;

    // 4) 资源文件
    final assetIdx = metaJson['assetIndex'] as Map<String, dynamic>?;
    final idxId = assetIdx?['id'] as String?;
    var assetJobs = <_Job>[];
    if (assetIdx != null && idxId != null) {
      final idxJson = await _fetchJsonWithFallback(assetIdx['url'] as String, source);
      final idxFile =
          File('$mcDir${Platform.pathSeparator}assets${Platform.pathSeparator}indexes'
              '${Platform.pathSeparator}$idxId.json');
      _ensure(idxFile.parent.path);
      await idxFile.writeAsString(jsonEncode(idxJson));

      final objects = idxJson['objects'] as Map<String, dynamic>? ?? <String, dynamic>{};
      final seen = <String>{};
      for (final v in objects.values) {
        final hash = (v as Map<String, dynamic>)['hash'] as String?;
        if (hash == null || hash.length < 2 || !seen.add(hash)) continue;
        final sub = hash.substring(0, 2);
        assetJobs.add(_Job(
          'https://resources.download.minecraft.net/$sub/$hash',
          File('$mcDir${Platform.pathSeparator}assets${Platform.pathSeparator}objects'
              '${Platform.pathSeparator}$sub${Platform.pathSeparator}$hash'),
          0,
        ));
      }
      _log.info('[原版] 资源文件 ${assetJobs.length} 个（索引 $idxId）');
    } else {
      _log.warn('[原版] ${version.id} 没有 assetIndex，跳过资源下载');
    }

    if (assetJobs.isNotEmpty) {
      await _runJobs(
        assetJobs,
        source,
        cancelled,
        (done, total) => onProgress(
            '下载资源文件 $done / $total', 0.30 + 0.66 * (done / total)),
      );
    }
    if (cancelled()) return;

    // 5) 日志配置（现代版本可选，缺了不影响启动）
    final logging = metaJson['logging'] as Map<String, dynamic>?;
    final loggingClient = logging?['client'] as Map<String, dynamic>?;
    final logFile = loggingClient?['file'] as Map<String, dynamic>?;
    final logUrl = logFile?['url'] as String?;
    final logId = logFile?['id'] as String?;
    if (logUrl != null && logId != null) {
      try {
        await _fetchFileWithFallback(
          logUrl,
          File('$mcDir${Platform.pathSeparator}assets${Platform.pathSeparator}log_configs'
              '${Platform.pathSeparator}$logId'),
          source,
        );
      } catch (e) {
        _log.warn('[原版] 日志配置下载失败（可忽略）：$e');
      }
    }

    onProgress('安装完成', 1.0);
    _log.info('[原版] ${version.id} 安装完成 → $verDir');
  }

  /// 单文件下载（补全流程用）
  Future<void> downloadTo(String url, File dest, String source) =>
      _fetchFileWithFallback(url, dest, source);

  /// 批量补全：返回失败数量
  Future<int> runRepairJobs(
    List<File> files,
    List<String> urls,
    List<int> sizes,
    String source,
    bool Function() cancelled,
    int parallel,
    void Function(int done, int total) onProgress,
  ) async {
    _conc = parallel.clamp(1, 32);
    final total = urls.length;
    if (total == 0) return 0;
    var idx = 0;
    var done = 0;
    var failed = 0;
    onProgress(0, total);

    Future<void> worker() async {
      while (true) {
        if (cancelled()) return;
        final i = idx++;
        if (i >= total) return;
        try {
          await _fetchFileWithFallback(urls[i], files[i], source,
              expectSize: sizes[i]);
        } catch (e) {
          failed++;
          _log.warn('[补全] 失败 ${urls[i]}：$e');
        }
        done++;
        onProgress(done, total);
      }
    }

    await Future.wait(List<Future<void>>.generate(_conc, (_) => worker()));
    return failed;
  }

  // ---------------- 内部实现 ----------------

  bool _libAllowed(Map<String, dynamic> lib) {
    final rules = lib['rules'] as List<dynamic>?;
    if (rules == null || rules.isEmpty) return true;
    var allowed = false;
    for (final raw in rules) {
      final rule = raw as Map<String, dynamic>;
      final action = (rule['action'] ?? 'allow') as String;
      final os = rule['os'] as Map<String, dynamic>?;
      final osName = os?['name'] as String?;
      final matches = osName == null || osName == 'windows';
      if (matches) allowed = action == 'allow';
    }
    return allowed;
  }

  Future<void> _runJobs(
    List<_Job> jobs,
    String source,
    bool Function() cancelled,
    void Function(int done, int total) onProgress,
  ) async {
    if (jobs.isEmpty) return;
    var idx = 0;
    var done = 0;
    final total = jobs.length;
    onProgress(0, total);

    Future<void> worker() async {
      while (true) {
        if (cancelled()) return;
        final i = idx++;
        if (i >= total) return;
        final job = jobs[i];
        try {
          await _fetchFileWithFallback(job.url, job.file, source,
              expectSize: job.size);
        } catch (e) {
          _log.warn('[原版] 下载失败 ${job.url}：$e');
        }
        done++;
        onProgress(done, total);
      }
    }

    await Future.wait(List<Future<void>>.generate(_conc, (_) => worker()));
  }

  Future<void> _fetchFileWithFallback(
    String url,
    File dest,
    String source, {
    int expectSize = 0,
  }) async {
    if (dest.existsSync()) {
      final len = dest.lengthSync();
      if (len > 0 && (expectSize <= 0 || len == expectSize)) return;
    }
    final urls = <String>[];
    final m = mirrorize(url);
    if (source == DlSource.official) {
      urls.add(url);
      if (m != url) urls.add(m);
    } else if (source == DlSource.mirror) {
      if (m != url && !_mirrorDead) urls.add(m);
      urls.add(url);
    } else {
      urls.add(url);
      if (m != url && !_mirrorDead) urls.add(m);
    }

    Object? last;
    for (final u in urls) {
      final isMirror = u.startsWith('https://$_mirrorHost');
      try {
        await _downloadOne(u, dest);
        if (expectSize > 0 && dest.existsSync() && dest.lengthSync() != expectSize) {
          throw Exception('大小不符 ${dest.lengthSync()} != $expectSize');
        }
        return;
      } catch (e) {
        last = e;
        if (isMirror) _mirrorDead = true;
        try {
          if (dest.existsSync()) dest.deleteSync();
        } catch (_) {}
      }
    }
    throw Exception('下载失败 $url：$last');
  }

  Future<void> _downloadOne(String url, File dest) async {
    _ensure(dest.parent.path);
    final req = await _client.getUrl(Uri.parse(url));
    final resp = await req.close().timeout(const Duration(seconds: 60));
    if (resp.statusCode != HttpStatus.ok) {
      await resp.drain<void>();
      throw Exception('HTTP ${resp.statusCode}');
    }
    final tmp = File('${dest.path}.part');
    final sink = tmp.openWrite();
    try {
      await resp.pipe(sink);
    } finally {
      try {
        await sink.close();
      } catch (_) {}
    }
    if (tmp.existsSync()) {
      if (dest.existsSync()) dest.deleteSync();
      tmp.renameSync(dest.path);
    }
  }

  Future<Map<String, dynamic>> _fetchJsonWithFallback(
      String url, String source) async {
    final urls = <String>[];
    final m = mirrorize(url);
    if (source == DlSource.official) {
      urls.add(url);
      if (m != url) urls.add(m);
    } else if (source == DlSource.mirror) {
      if (m != url && !_mirrorDead) urls.add(m);
      urls.add(url);
    } else {
      urls.add(url);
      if (m != url && !_mirrorDead) urls.add(m);
    }
    Object? last;
    for (final u in urls) {
      final isMirror = u.startsWith('https://$_mirrorHost');
      try {
        return await _getJson(u);
      } catch (e) {
        last = e;
        if (isMirror) _mirrorDead = true;
      }
    }
    throw Exception('拉取失败 $url：$last');
  }

  Future<Map<String, dynamic>> _getJson(String url) async {
    final req = await _client.getUrl(Uri.parse(url));
    final resp = await req.close().timeout(const Duration(seconds: 30));
    if (resp.statusCode != HttpStatus.ok) {
      await resp.drain<void>();
      throw Exception('HTTP ${resp.statusCode}');
    }
    final text = await resp.transform(utf8.decoder).join();
    return jsonDecode(text) as Map<String, dynamic>;
  }

  static void _ensure(String dir) {
    final d = Directory(dir);
    if (!d.existsSync()) d.createSync(recursive: true);
  }
}