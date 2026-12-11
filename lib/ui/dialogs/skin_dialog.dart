import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/ajpl_colors.dart';
import '../../core/ajpl_theme.dart';
import '../../data/models/account.dart';
import '../../data/services/skin_store.dart';
import '../widgets/amethyst_logo.dart';
import '../widgets/primary_button.dart';
import '../widgets/skin_avatar.dart';

/// 离线皮肤设置弹窗：选择 PNG、选模型、预览、保存到本地。
class SkinDialog extends StatefulWidget {
  const SkinDialog({super.key, required this.account});

  final OfflineAccount account;

  @override
  State<SkinDialog> createState() => _SkinDialogState();
}

class _SkinDialogState extends State<SkinDialog> {
  File? _picked;
  late bool _slim;
  late bool _hasSkin;
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final store = context.read<SkinStore>();
    _slim = store.isSlim(widget.account.uuid);
    _hasSkin = store.hasSkin(widget.account.uuid);
  }

  File? get _previewFile {
    if (_picked != null) return _picked;
    final store = context.read<SkinStore>();
    final f = store.fileFor(widget.account.uuid);
    return _hasSkin && f.existsSync() ? f : null;
  }

  Future<void> _pick() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: <String>['png'],
        dialogTitle: '选择皮肤 PNG',
      );
      final path = result?.files.single.path;
      if (path == null || path.isEmpty) return;
      setState(() {
        _picked = File(path);
        _error = null;
      });
    } catch (e) {
      setState(() => _error = '选择文件失败: $e');
    }
  }

  Future<void> _save() async {
    final file = _previewFile;
    if (file == null) {
      setState(() => _error = '请先选择一张皮肤 PNG 图片');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final store = context.read<SkinStore>();
      await store.importSkin(widget.account.uuid, file, slim: _slim);
      // 皮肤换了内容但路径不变, 清掉 Flutter 图片缓存才能立刻看到新皮肤
      PaintingBinding.instance.imageCache.clear();
      PaintingBinding.instance.imageCache.clearLiveImages();
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = '$e';
      });
    }
  }

  Future<void> _remove() async {
    try {
      await context.read<SkinStore>().removeSkin(widget.account.uuid);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = '移除失败: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final preview = _previewFile;
    return Dialog(
      backgroundColor: AjplColors.bgSurface,
      insetPadding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Container(
        padding: const EdgeInsets.fromLTRB(22, 24, 22, 18),
        constraints: const BoxConstraints(maxWidth: 440),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: AjplColors.amethyst.withOpacity(0.16),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AjplColors.amethyst.withOpacity(0.4)),
                  ),
                  child: const Icon(Icons.face_retouching_natural_rounded,
                      color: AjplColors.amethystBright, size: 22),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text(
                    '离线皮肤',
                    style: TextStyle(
                      color: AjplColors.textPrimary,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              '角色 ${widget.account.username} · 仅对离线账号生效',
              style: const TextStyle(color: AjplColors.textMuted, fontSize: 11),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AjplColors.bgCard,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AjplColors.border),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  if (preview != null) ...[
                    Container(
                      width: 64,
                      height: 64,
                      decoration: BoxDecoration(
                        color: AjplColors.bgElevated,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      alignment: Alignment.center,
                      child: SkinHead(file: preview, size: 56),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: SizedBox(
                        height: 120,
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: AspectRatio(
                            aspectRatio: 1,
                            child: Image.file(
                              preview,
                              fit: BoxFit.contain,
                              filterQuality: FilterQuality.none,
                              gaplessPlayback: true,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ] else
                    const Expanded(
                      child: SizedBox(
                        height: 96,
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.add_photo_alternate_outlined,
                                color: AjplColors.textMuted, size: 28),
                            SizedBox(height: 8),
                            Text(
                              '还没有皮肤, 点下方选择一张 PNG',
                              style: TextStyle(color: AjplColors.textMuted, fontSize: 11),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              '手臂模型',
              style: TextStyle(color: AjplColors.textSecondary, fontSize: 12, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                _ModelChip(
                  label: '经典 (4px)',
                  selected: !_slim,
                  onTap: () => setState(() => _slim = false),
                ),
                const SizedBox(width: 8),
                _ModelChip(
                  label: '纤细 (3px)',
                  selected: _slim,
                  onTap: () => setState(() => _slim = true),
                ),
                const Spacer(),
                TextButton.icon(
                  onPressed: _saving ? null : _pick,
                  icon: const Icon(Icons.folder_open_rounded, size: 16, color: AjplColors.lavender),
                  label: const Text('选择 PNG',
                      style: TextStyle(color: AjplColors.lavender, fontSize: 12)),
                ),
              ],
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AjplColors.statusError.withOpacity(0.08),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: AjplColors.statusError.withOpacity(0.35)),
                ),
                child: Text(
                  _error!,
                  style: const TextStyle(color: AjplColors.statusError, fontSize: 11, height: 1.5),
                ),
              ),
            ],
            const SizedBox(height: 16),
            AjplPrimaryButton(
              label: _saving ? '正在保存...' : '保存并应用',
              icon: Icons.check_rounded,
              onPressed: _saving ? null : _save,
              enabled: !_saving,
              height: 44,
            ),
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (_hasSkin || _picked != null)
                  TextButton(
                    onPressed: _saving ? null : _remove,
                    child: const Text('移除皮肤',
                        style: TextStyle(color: AjplColors.textMuted, fontSize: 12)),
                  ),
                TextButton(
                  onPressed: _saving ? null : () => Navigator.of(context).pop(false),
                  child: const Text('取消',
                      style: TextStyle(color: AjplColors.textMuted, fontSize: 12)),
                ),
              ],
            ),
            Center(
              child: Text(
                '保存后启动会通过 authlib-injector 注入本地皮肤服务',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: AjplColors.textMuted,
                  fontSize: 10,
                  fontFamily: AjplTheme.brandFamily,
                  letterSpacing: 0.4,
                ),
              ),
            ),
            const SizedBox(height: 6),
            const Align(alignment: Alignment.centerLeft, child: AmethystLogo(size: 16)),
          ],
        ),
      ),
    );
  }
}

class _ModelChip extends StatelessWidget {
  const _ModelChip({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: selected
                ? AjplColors.amethyst.withOpacity(0.18)
                : AjplColors.bgCard,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: selected ? AjplColors.amethyst : AjplColors.border,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: selected ? AjplColors.amethystBright : AjplColors.textSecondary,
              fontSize: 11.5,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }
}
