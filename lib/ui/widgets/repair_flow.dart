import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/ajpl_colors.dart';
import '../../data/models/mc_instance.dart';
import '../../data/services/instance_store.dart';
import '../../data/services/log_store.dart';
import '../../data/services/settings_store.dart';
import '../../data/services/version_repair.dart';
import 'file_fix_dialog.dart';

/// 启动前补全运行文件（对齐 PCL：缺什么补什么），返回是否继续启动。
/// 首页与版本库共用同一套流程。
Future<bool> ensureVersionFiles(
  BuildContext context,
  McInstance instance,
) async {
  final settings = context.read<LauncherSettings>();
  final store = context.read<InstanceStore>();
  final repair = context.read<VersionRepair>();
  final logger = context.read<LogStore>();
  final mcDir = store.mcDir;
  if (mcDir.isEmpty) return true;

  final stage = ValueNotifier<String>('检查版本文件…');
  final progress = ValueNotifier<double>(0.01);
  var cancelled = false;

  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => FileFixDialog(
      title: '检查 ${instance.version} 的运行文件',
      stage: stage,
      progress: progress,
      onCancel: () => cancelled = true,
    ),
  );

  RepairReport? report;
  String? error;
  try {
    report = await repair.ensureFiles(
      versionId: instance.version,
      mcDir: mcDir,
      source: settings.downloadSource,
      verifyHash: settings.verifyMd5,
      onProgress: (s, p) {
        stage.value = s;
        progress.value = p;
      },
      cancelled: () => cancelled,
      parallel: settings.parallelDownloads,
    );
  } catch (e) {
    error = e.toString().replaceFirst('Exception: ', '');
  }

  if (context.mounted) Navigator.of(context, rootNavigator: true).pop();
  if (!context.mounted) return false;

  if (cancelled) {
    _toast(context, '已取消启动');
    return false;
  }
  if (error != null) {
    logger.warn('[补全] ${instance.version} 检查失败：$error');
    _toast(context, '文件检查失败：$error');
    return false;
  }
  if (report != null && report.failed > 0) {
    _toast(context, '有 ${report.failed} 个文件补全失败，可能影响启动');
  } else if (report != null && report.missing > 0) {
    _toast(context, '已补全 ${report.missing} 个缺失文件');
  }
  return true;
}

void _toast(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(message),
      backgroundColor: AjplColors.amethystDeep,
    ),
  );
}