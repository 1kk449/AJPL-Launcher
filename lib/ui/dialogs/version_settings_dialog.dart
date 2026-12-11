import 'dart:io';

import 'package:flutter/material.dart';

import '../../core/ajpl_colors.dart';
import '../../data/models/mc_instance.dart';

/// 单个版本的详细信息（首页「版本设置」与版本库齿轮共用）
class VersionSettingsDialog extends StatelessWidget {
  const VersionSettingsDialog({
    super.key,
    required this.instance,
    required this.mcDir,
  });

  final McInstance instance;
  final String mcDir;

  String get _versionDir {
    if (mcDir.isEmpty) return '';
    return '$mcDir${Platform.pathSeparator}versions'
        '${Platform.pathSeparator}${instance.version}';
  }

  Future<void> _openFolder(BuildContext context, String path) async {
    if (path.isEmpty) return;
    try {
      await Process.run('explorer.exe', [path]);
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('无法打开文件夹：$path')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final sep = Platform.pathSeparator;
    final jar = File('$_versionDir$sep${instance.version}.jar');
    final json = File('$_versionDir$sep${instance.version}.json');
    return Dialog(
      backgroundColor: AjplColors.bgSurface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Container(
        width: 420,
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              instance.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AjplColors.textPrimary,
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 12),
            _InfoRow('版本号', instance.version),
            _InfoRow(
                '状态',
                instance.status == InstanceStatus.installed
                    ? '已安装'
                    : '需要补全'),
            _InfoRow('客户端 jar', jar.existsSync() ? '存在' : '缺失'),
            _InfoRow('版本 json', json.existsSync() ? '存在' : '缺失'),
            _InfoRow('Mod 数量', '${instance.modCount}'),
            _InfoRow('路径', _versionDir, single: false),
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => _openFolder(context, _versionDir),
                  child: const Text('打开版本文件夹',
                      style:
                          TextStyle(color: AjplColors.lavender, fontSize: 12)),
                ),
                const SizedBox(width: 4),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('关闭',
                      style:
                          TextStyle(color: AjplColors.textMuted, fontSize: 12)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow(this.label, this.value, {this.single = true});

  final String label;
  final String value;
  final bool single;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment:
            single ? CrossAxisAlignment.center : CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 74,
            child: Text(
              label,
              style:
                  const TextStyle(color: AjplColors.textMuted, fontSize: 11.5),
            ),
          ),
          Expanded(
            child: Text(
              value,
              maxLines: single ? 1 : 3,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                  color: AjplColors.textSecondary,
                  fontSize: 11.5,
                  height: 1.45),
            ),
          ),
        ],
      ),
    );
  }
}