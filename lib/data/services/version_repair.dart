import 'dart:convert';
import 'dart:io';

import 'log_store.dart';
import 'vanilla_service.dart';

/// 启动前文件完整性检查的结果
class RepairReport {
  const RepairReport({
    required this.total,
    required this.missing,
    required this.failed,
  });

  /// 清单里一共多少项
  final int total;

  /// 缺失/损坏，需要补全的项数
  final int missing;

  /// 补全失败项数
  final int failed;

  bool get ok => failed == 0;
}

/// 启动前扫描 version json，把缺的 client jar / libraries / assets 补齐。
/// 行为对齐 PCL：找出缺失项 → 用与原版安装同一套下载池补全。
class VersionRepair {
  VersionRepair(this._log, this._vanilla);

  final LogStore _log;
  final VanillaService _vanilla;

  Future<RepairReport> ensureFiles({
    required String versionId,
    required String mcDir,
    required String source,
    required bool verifyHash,
    required void Function(String stage, double progress) onProgress,
    required bool Function() cancelled,
    int parallel = 8,
  }) async {
    final sep = Platform.pathSeparator;
    final verDir = '$mcDir${sep}versions$sep$versionId';
    final jsonFile = File('$verDir$sep$versionId.json');
    if (!jsonFile.existsSync()) {
      throw Exception('缺少 $versionId.json，请到下载中心重新安装该版本');
    }

    onProgress('检查版本文件…', 0.01);
    final root = jsonDecode(await jsonFile.readAsString()) as Map<String, dynamic>;
    final meta = await _mergeInherits(root, mcDir, 0);

    final jobs = <_Job>[];

    // 客户端 jar
    final client = (meta['downloads'] as Map<String, dynamic>?)?['client']
        as Map<String, dynamic>?;
    final clientUrl = client?['url'] as String?;
    if (clientUrl != null && clientUrl.isNotEmpty) {
      jobs.add(_Job(
        clientUrl,
        File('$verDir$sep$versionId.jar'),
        (client?['size'] as num?)?.toInt() ?? 0,
        (client?['sha1'] as String?) ?? '',
      ));
    }

    // 依赖库
    final libs = (meta['libraries'] as List<dynamic>? ?? <dynamic>[]);
    for (final raw in libs) {
      final lib = raw as Map<String, dynamic>;
      if (!_libAllowed(lib)) continue;
      final downloads = lib['downloads'] as Map<String, dynamic>?;
      if (downloads == null) continue;

      final artifact = downloads['artifact'] as Map<String, dynamic>?;
      final artPath = artifact?['path'] as String?;
      final artUrl = artifact?['url'] as String?;
      if (artPath != null && artUrl != null) {
        jobs.add(_Job(
          artUrl,
          File('$mcDir${sep}libraries$sep${artPath.replaceAll('/', sep)}'),
          (artifact?['size'] as num?)?.toInt() ?? 0,
          (artifact?['sha1'] as String?) ?? '',
        ));
      }

      final classifiers = downloads['classifiers'] as Map<String, dynamic>?;
      if (classifiers != null) {
        for (final entry in classifiers.entries) {
          if (!entry.key.startsWith('natives-windows')) continue;
          final info = entry.value as Map<String, dynamic>;
          final p = info['path'] as String?;
          final u = info['url'] as String?;
          if (p == null || u == null) continue;
          jobs.add(_Job(
            u,
            File('$mcDir${sep}libraries$sep${p.replaceAll('/', sep)}'),
            (info['size'] as num?)?.toInt() ?? 0,
            (info['sha1'] as String?) ?? '',
          ));
        }
      }
    }

    // 资源文件
    final assetIdx = meta['assetIndex'] as Map<String, dynamic>?;
    final idxId = assetIdx?['id'] as String?;
    final idxUrl = assetIdx?['url'] as String?;
    if (idxId != null && idxUrl != null) {
      final idxFile = File(
          '$mcDir${sep}assets${sep}indexes$sep$idxId.json');
      Map<String, dynamic>? idxJson;
      if (idxFile.existsSync()) {
        try {
          idxJson = jsonDecode(await idxFile.readAsString())
              as Map<String, dynamic>;
        } catch (_) {
          idxJson = null;
        }
      }
      if (idxJson == null) {
        // 索引本身缺了，先补索引
        try {
          await _vanilla.downloadTo(idxUrl, idxFile, source);
          idxJson = jsonDecode(await idxFile.readAsString())
              as Map<String, dynamic>;
        } catch (e) {
          _log.warn('[补全] 资源索引下载失败：$e');
        }
      }
      final objects = idxJson?['objects'] as Map<String, dynamic>? ??
          <String, dynamic>{};
      final seen = <String>{};
      for (final v in objects.values) {
        final obj = v as Map<String, dynamic>;
        final hash = obj['hash'] as String?;
        if (hash == null || hash.length < 2 || !seen.add(hash)) continue;
        final sub = hash.substring(0, 2);
        jobs.add(_Job(
          'https://resources.download.minecraft.net/$sub/$hash',
          File('$mcDir${sep}assets${sep}objects$sep$sub$sep$hash'),
          (obj['size'] as num?)?.toInt() ?? 0,
          hash,
        ));
      }
    }

    // 日志配置
    final logging = meta['logging'] as Map<String, dynamic>?;
    final logClient = logging?['client'] as Map<String, dynamic>?;
    final logFile = logClient?['file'] as Map<String, dynamic>?;
    final logUrl = logFile?['url'] as String?;
    final logId = logFile?['id'] as String?;
    if (logUrl != null && logId != null) {
      jobs.add(_Job(
        logUrl,
        File('$mcDir${sep}assets${sep}log_configs$sep$logId'),
        0,
        '',
      ));
    }

    // 挑出缺失的
    final todo = <_Job>[];
    for (final j in jobs) {
      if (j.file.existsSync()) {
        final len = j.file.lengthSync();
        if (len > 0 && (j.size <= 0 || len == j.size)) continue;
      }
      todo.add(j);
    }

    if (todo.isEmpty) {
      onProgress('文件完整', 1.0);
      _log.info('[补全] $versionId 文件完整，共 ${jobs.length} 项');
      return RepairReport(total: jobs.length, missing: 0, failed: 0);
    }

    _log.info('[补全] $versionId 缺 ${todo.length} / ${jobs.length} 项，开始补全（源：$source）');
    onProgress('补全文件 0 / ${todo.length}', 0.02);

    final failed = await _vanilla.runRepairJobs(
      todo.map((e) => e.file).toList(),
      todo.map((e) => e.url).toList(),
      todo.map((e) => e.size).toList(),
      source,
      cancelled,
      parallel,
      (done, total) => onProgress(
          '补全文件 $done / $total', 0.02 + 0.95 * (done / total)),
    );

    return RepairReport(
      total: jobs.length,
      missing: todo.length,
      failed: failed,
    );
  }

  Future<Map<String, dynamic>> _mergeInherits(
    Map<String, dynamic> json,
    String mcDir,
    int depth,
  ) async {
    if (depth > 4) return json;
    final parent = json['inheritsFrom'] as String?;
    if (parent == null || parent.isEmpty) return json;
    final sep = Platform.pathSeparator;
    final parentFile =
        File('$mcDir${sep}versions$sep$parent$sep$parent.json');
    if (!parentFile.existsSync()) return json;
    try {
      final parentJson = jsonDecode(await parentFile.readAsString())
          as Map<String, dynamic>;
      final mergedParent = await _mergeInherits(parentJson, mcDir, depth + 1);
      final childLibs = (json['libraries'] as List<dynamic>? ?? <dynamic>[]);
      final parentLibs =
          (mergedParent['libraries'] as List<dynamic>? ?? <dynamic>[]);
      return <String, dynamic>{
        ...mergedParent,
        ...json,
        'libraries': <dynamic>[...parentLibs, ...childLibs],
        'downloads': <String, dynamic>{
          ...(mergedParent['downloads'] as Map<String, dynamic>? ??
              <String, dynamic>{}),
          ...(json['downloads'] as Map<String, dynamic>? ?? <String, dynamic>{}),
        },
      };
    } catch (_) {
      return json;
    }
  }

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
}

class _Job {
  _Job(this.url, this.file, this.size, this.sha1);
  final String url;
  final File file;
  final int size;
  final String sha1;
}