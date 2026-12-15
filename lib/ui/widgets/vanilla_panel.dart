import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/ajpl_colors.dart';
import '../../core/version_rules.dart';
import '../../data/services/instance_store.dart';
import '../../data/services/settings_store.dart';
import '../../data/services/vanilla_service.dart';

/// 原版游戏下载面板（PCL 风格：通道切换 + 版本列表 + 单行安装）
class VanillaPanel extends StatefulWidget {
  const VanillaPanel({super.key, this.onInstalled});

  final VoidCallback? onInstalled;

  @override
  State<VanillaPanel> createState() => _VanillaPanelState();
}

class _VanillaPanelState extends State<VanillaPanel> {
  final TextEditingController _filterCtrl = TextEditingController();

  List<VanillaVersion> _all = <VanillaVersion>[];
  bool _loading = true;
  String? _error;
  String _channel = 'all';
  String _keyword = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _filterCtrl.dispose();
    super.dispose();
  }

  VanillaService get _api => context.read<VanillaService>();

  String get _mcDir {
    final dir = context.read<LauncherSettings>().gameDirectory.trim();
    if (dir.isEmpty || dir.contains('默认')) {
      return '${Platform.environment['APPDATA']}\\.minecraft';
    }
    return dir;
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final src = context.read<LauncherSettings>().downloadSource;
      final list = await _api.manifest(src);
      if (!mounted) return;
      setState(() {
        _all = list;
        _loading = false;
      });
      // 顺带同步已安装列表，列表里才能显示「已安装」
      try {
        await context.read<InstanceStore>().setMcDirAndRefresh(_mcDir);
      } catch (_) {}
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '$e';
        _loading = false;
      });
    }
  }

  List<VanillaVersion> get _visible {
    final kw = _keyword.trim().toLowerCase();
    return _all.where((v) {
      if (_channel != 'all' && v.channelKey != _channel) return false;
      if (kw.isNotEmpty && !v.id.toLowerCase().contains(kw)) return false;
      return true;
    }).toList();
  }

  String get _channelLabel {
    switch (_channel) {
      case 'release':
        return '正式版';
      case 'snapshot':
        return '快照';
      case 'ancient':
        return '远古版';
      default:
        return '全部通道';
    }
  }

  @override
  Widget build(BuildContext context) {
    final installed = context.watch<InstanceStore>().instances
        .map((e) => e.version)
        .toSet();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Text(
              '原版游戏',
              style: TextStyle(
                color: AjplColors.textPrimary,
                fontSize: 20,
                fontWeight: FontWeight.w700,
                letterSpacing: 1,
              ),
            ),
            const SizedBox(width: 10),
            Text(
              '来源 Mojang · ${_all.length} 个版本',
              style: const TextStyle(color: AjplColors.textMuted, fontSize: 11.5),
            ),
            const Spacer(),
            _miniButton(
              icon: Icons.refresh_rounded,
              label: '刷新',
              onTap: _loading ? null : _load,
            ),
          ],
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
          decoration: BoxDecoration(
            color: AjplColors.bgSurface,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: AjplColors.border),
          ),
          child: Row(
            children: [
              _ChannelDropdown(
                value: _channelLabel,
                onPick: (v) => setState(() {
                  _channel = v == '正式版'
                      ? 'release'
                      : v == '快照'
                          ? 'snapshot'
                          : v == '远古版'
                              ? 'ancient'
                              : 'all';
                }),
              ),
              const SizedBox(width: 10),
              SizedBox(
                width: 220,
                height: 30,
                child: TextField(
                  controller: _filterCtrl,
                  onChanged: (v) => setState(() => _keyword = v),
                  style: const TextStyle(color: AjplColors.textPrimary, fontSize: 12),
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: '筛选版本号，如 1.21',
                    hintStyle: const TextStyle(color: AjplColors.textMuted, fontSize: 11.5),
                    prefixIcon: const Icon(Icons.search_rounded,
                        size: 15, color: AjplColors.textMuted),
                    prefixIconConstraints:
                        const BoxConstraints(minWidth: 30, minHeight: 30),
                    filled: true,
                    fillColor: AjplColors.bgCard,
                    contentPadding: const EdgeInsets.symmetric(vertical: 6),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(6),
                      borderSide: const BorderSide(color: AjplColors.border),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(6),
                      borderSide: const BorderSide(color: AjplColors.amethyst),
                    ),
                  ),
                ),
              ),
              const Spacer(),
              Text(
                '${_visible.length} 条',
                style: const TextStyle(color: AjplColors.textMuted, fontSize: 11),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Expanded(
          child: _loading
              ? const Center(
                  child: SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      valueColor:
                          AlwaysStoppedAnimation<Color>(AjplColors.amethystBright),
                    ),
                  ),
                )
              : _error != null
                  ? _errorBox()
                  : _list(installed),
        ),
      ],
    );
  }

  Widget _errorBox() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AjplColors.bgSurface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AjplColors.statusError.withOpacity(0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('版本清单拉取失败',
              style: TextStyle(
                  color: AjplColors.statusError,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Text(_error!,
              style: const TextStyle(color: AjplColors.textMuted, fontSize: 11)),
          const SizedBox(height: 10),
          _miniButton(icon: Icons.refresh_rounded, label: '重试', onTap: _load),
        ],
      ),
    );
  }

  Widget _list(Set<String> installed) {
    final items = _visible;
    if (items.isEmpty) {
      return const Center(
        child: Text('该条件下没有可用版本',
            style: TextStyle(color: AjplColors.textMuted, fontSize: 12)),
      );
    }
    return Container(
      decoration: BoxDecoration(
        color: AjplColors.bgSurface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AjplColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: ListView.separated(
        padding: EdgeInsets.zero,
        itemCount: items.length,
        separatorBuilder: (_, __) =>
            const Divider(height: 1, color: AjplColors.divider),
        itemBuilder: (context, i) {
          final v = items[i];
          final has = installed.contains(v.id);
          return _row(v, has);
        },
      ),
    );
  }

  Widget _row(VanillaVersion v, bool installed) {
    final date = v.releaseTime == null
        ? '—'
        : '${v.releaseTime!.year}-'
            '${v.releaseTime!.month.toString().padLeft(2, '0')}-'
            '${v.releaseTime!.day.toString().padLeft(2, '0')}';
    return InkWell(
      // 已安装的版本也保留按钮：点下去会提示「已存在同名版本」，
      // 而不是把按钮藏起来让人以为没法装。
      onTap: () => _install(v),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 11, 14, 11),
        child: Row(
          children: [
            SizedBox(
              width: 150,
              child: Text(
                v.id,
                style: TextStyle(
                  color: installed ? AjplColors.textSecondary : AjplColors.textPrimary,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            _badge(v),
            const SizedBox(width: 12),
            Text(date,
                style: const TextStyle(color: AjplColors.textMuted, fontSize: 11)),
            const Spacer(),
            _installButton(),
          ],
        ),
      ),
    );
  }

  Widget _badge(VanillaVersion v) {
    final isRelease = v.channelKey == 'release';
    final color = isRelease ? AjplColors.amethystBright : AjplColors.statusWarn;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: color.withOpacity(0.45)),
      ),
      child: Text(v.channelLabel,
          style: TextStyle(color: color, fontSize: 9.5, fontWeight: FontWeight.w600)),
    );
  }

  Widget _installButton() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
      decoration: BoxDecoration(
        gradient: AjplColors.amethystButtonGradient,
        borderRadius: BorderRadius.circular(5),
      ),
      child: const Text('下载',
          style: TextStyle(
              color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w700)),
    );
  }

  Widget _miniButton({
    required IconData icon,
    required String label,
    VoidCallback? onTap,
  }) {
    return Material(
      color: AjplColors.bgCard,
      borderRadius: BorderRadius.circular(6),
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: AjplColors.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 14, color: AjplColors.lavender),
              const SizedBox(width: 5),
              Text(label,
                  style: const TextStyle(
                      color: AjplColors.textSecondary, fontSize: 11.5)),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _install(VanillaVersion v) async {
    // 1.7.3 ~ 1.8.9：参数体系没兼容，直接不给下载
    if (isUnsupportedLegacyVersion(v.id)) {
      await _notice(
        title: '${v.id} 暂不支持下载',
        message: unsupportedLegacyMessage,
      );
      return;
    }

    // 同名版本目录已存在：不允许重复下载，避免把已有存档/配置覆盖掉
    final targetDir = Directory('$_mcDir\\versions\\${v.id}');
    if (targetDir.existsSync()) {
      await _notice(
        title: '已存在同名版本',
        message: '目录 $_mcDir\\versions\\${v.id} 已经存在。\n'
            '不能重复下载同名版本。如需重装，请先到版本库删除这个版本。',
      );
      return;
    }

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AjplColors.bgSurface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        title: Text('安装 ${v.id}',
            style: const TextStyle(
                color: AjplColors.textPrimary, fontSize: 14)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('将安装到 $_mcDir\\versions\\${v.id}',
                style: const TextStyle(color: AjplColors.textMuted, fontSize: 11.5)),
            const SizedBox(height: 8),
            Text('下载源：${context.read<LauncherSettings>().downloadSource}',
                style: const TextStyle(color: AjplColors.textMuted, fontSize: 11.5)),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消',
                style: TextStyle(color: AjplColors.textSecondary, fontSize: 12)),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('开始安装',
                style: TextStyle(color: AjplColors.amethystBright, fontSize: 12)),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    final progress = ValueNotifier<double>(0);
    final stage = ValueNotifier<String>('准备中…');
    var cancelled = false;

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => _InstallDialog(
        title: '正在安装 ${v.id}',
        progress: progress,
        stage: stage,
        onCancel: () => cancelled = true,
      ),
    );

    try {
      final settings = context.read<LauncherSettings>();
      await _api.install(
        version: v,
        mcDir: _mcDir,
        source: settings.downloadSource,
        parallel: settings.parallelDownloads,
        cancelled: () => cancelled,
        onProgress: (s, p) {
          stage.value = s;
          progress.value = p.clamp(0.0, 1.0);
        },
      );
      if (!mounted) return;
      Navigator.of(context, rootNavigator: true).pop();
      await context.read<InstanceStore>().setMcDirAndRefresh(_mcDir);
      widget.onInstalled?.call();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${v.id} 安装完成'),
          backgroundColor: AjplColors.bgElevated,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      Navigator.of(context, rootNavigator: true).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('安装失败：$e'),
          backgroundColor: AjplColors.statusError,
        ),
      );
    }
  }

  /// 统一的提示弹窗（不支持下载 / 已存在同名版本）
  Future<void> _notice({required String title, required String message}) async {
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => _NoticeDialog(title: title, message: message),
    );
  }
}

class _ChannelDropdown extends StatelessWidget {
  const _ChannelDropdown({required this.value, required this.onPick});

  final String value;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    const items = <String>['全部通道', '正式版', '快照', '远古版'];
    return PopupMenuButton<String>(
      tooltip: '版本通道',
      color: AjplColors.bgElevated,
      position: PopupMenuPosition.under,
      onSelected: onPick,
      itemBuilder: (context) => [
        for (final it in items)
          PopupMenuItem<String>(
            value: it,
            height: 34,
            child: Text(
              it,
              style: TextStyle(
                fontSize: 12,
                color: it == value
                    ? AjplColors.amethystBright
                    : AjplColors.textSecondary,
                fontWeight: it == value ? FontWeight.w700 : FontWeight.w400,
              ),
            ),
          ),
      ],
      child: Container(
        height: 30,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: AjplColors.bgCard,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: AjplColors.border),
        ),
        child: Row(
          children: [
            Text(value,
                style: const TextStyle(
                    color: AjplColors.textPrimary,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600)),
            const Icon(Icons.expand_more_rounded,
                size: 15, color: AjplColors.lavender),
          ],
        ),
      ),
    );
  }
}

class _InstallDialog extends StatelessWidget {
  const _InstallDialog({
    required this.title,
    required this.progress,
    required this.stage,
    required this.onCancel,
  });

  final String title;
  final ValueNotifier<double> progress;
  final ValueNotifier<String> stage;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: AjplColors.bgSurface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: SizedBox(
        width: 400,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title,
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
                    value: value <= 0 ? null : value,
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
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: onCancel,
                  child: const Text('取消',
                      style: TextStyle(color: AjplColors.textSecondary, fontSize: 12)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
/// 简单提示弹窗：标题 + 正文 + 知道了
class _NoticeDialog extends StatelessWidget {
  const _NoticeDialog({required this.title, required this.message});

  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AjplColors.bgSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(6),
        side: const BorderSide(color: AjplColors.borderStrong),
      ),
      title: Text(
        title,
        style: const TextStyle(
          color: AjplColors.textPrimary,
          fontSize: 14,
          fontWeight: FontWeight.w700,
        ),
      ),
      content: Text(
        message,
        style: const TextStyle(
          color: AjplColors.textSecondary,
          fontSize: 12,
          height: 1.7,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text(
            '知道了',
            style: TextStyle(color: AjplColors.amethystBright, fontSize: 12),
          ),
        ),
      ],
    );
  }
}