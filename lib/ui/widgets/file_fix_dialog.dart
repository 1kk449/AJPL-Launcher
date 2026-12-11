import 'package:flutter/material.dart';

import '../../core/ajpl_colors.dart';

/// 启动前「检查 / 补全文件」进度弹窗
class FileFixDialog extends StatelessWidget {
  const FileFixDialog({
    super.key,
    required this.title,
    required this.stage,
    required this.progress,
    required this.onCancel,
  });

  final String title;
  final ValueNotifier<String> stage;
  final ValueNotifier<double> progress;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: AjplColors.bgSurface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: SizedBox(
        width: 400,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      color: AjplColors.textPrimary,
                      fontSize: 13,
                      fontWeight: FontWeight.w600)),
              const SizedBox(height: 14),
              ValueListenableBuilder<double>(
                valueListenable: progress,
                builder: (_, value, __) => ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: value <= 0 ? null : value.clamp(0.0, 1.0),
                    minHeight: 6,
                    backgroundColor: AjplColors.bgCard,
                    valueColor: const AlwaysStoppedAnimation<Color>(
                        AjplColors.amethystBright),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              ValueListenableBuilder<String>(
                valueListenable: stage,
                builder: (_, value, __) => Text(value,
                    style: const TextStyle(
                        color: AjplColors.textMuted, fontSize: 11)),
              ),
              const SizedBox(height: 6),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: onCancel,
                  child: const Text('取消',
                      style: TextStyle(
                          color: AjplColors.textSecondary, fontSize: 12)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}