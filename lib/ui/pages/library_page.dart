import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/ajpl_colors.dart';
import '../../core/ajpl_theme.dart';
import '../../data/models/account.dart';
import '../../data/models/mc_instance.dart';
import '../../data/services/account_store.dart';
import '../../data/services/instance_store.dart';
import '../../data/services/launcher_service.dart';
import '../../data/services/log_store.dart';
import '../../data/services/settings_store.dart';
import '../../data/services/shell_tabs.dart';
import '../../data/services/window_service.dart';
import '../dialogs/version_settings_dialog.dart';
import '../widgets/repair_flow.dart';

/// 版本库：本地已安装版本列表（搜索 / 启动 / 版本设置 / 固定到主页）
class LibraryPage extends StatefulWidget {
  const LibraryPage({super.key});

  @override
  State<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends State<LibraryPage> {
  static const double _chipW = 92;
  static const double _gearW = 30;
  static const double _launchW = 84;
  static const double _pinW = 30;
  static const double _opsW = _gearW + 8 + _launchW + 6 + _pinW;

  final TextEditingController _searchCtrl = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<InstanceStore>();
    final all = store.instances;
    final q = _query.trim().toLowerCase();
    final list = q.isEmpty
        ? all
        : all
            .where((i) =>
                i.name.toLowerCase().contains(q) ||
                i.version.toLowerCase().contains(q))
            .toList();

    return Scaffold(
      backgroundColor: AjplColors.bgDeep,
      body: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildToolbar(all.length),
            const SizedBox(height: 12),
            _buildHeaderRow(),
            const SizedBox(height: 2),
            Expanded(
              child: list.isEmpty
                  ? _buildEmpty(all.isEmpty)
                  : ListView.separated(
                      padding: const EdgeInsets.only(bottom: 8),
                      itemCount: list.length,
                      separatorBuilder: (_, __) => Container(
                        height: 1,
                        color: AjplColors.divider.withOpacity(0.35),
                      ),
                      itemBuilder: (_, index) {
                        final instance = list[index];
                        return _VersionRow(
                          instance: instance,
                          selected: store.selected?.id == instance.id,
                          pinned: store.pinnedId == instance.id,
                          chipWidth: _chipW,
                          gearWidth: _gearW,
                          launchWidth: _launchW,
                          pinWidth: _pinW,
                          onTap: () => store.select(instance),
                          onLaunch: () => _launch(instance),
                          onSettings: () => _openSettings(instance),
                          onPin: () => store.togglePin(instance),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildToolbar(int total) {
    return Row(
      children: [
        Container(
          width: 260,
          height: 34,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: AjplColors.bgCard,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: AjplColors.borderStrong),
          ),
          child: Row(
            children: [
              const Icon(Icons.search_rounded,
                  size: 15, color: AjplColors.textMuted),
              const SizedBox(width: 6),
              Expanded(
                child: TextField(
                  controller: _searchCtrl,
                  onChanged: (v) => setState(() => _query = v),
                  style: const TextStyle(
                      color: AjplColors.textPrimary, fontSize: 12),
                  cursorColor: AjplColors.amethystBright,
                  decoration: InputDecoration(
                    isDense: true,
                    border: InputBorder.none,
                    hintText: '在 $total 个游戏中搜索',
                    hintStyle: const TextStyle(
                        color: AjplColors.textMuted, fontSize: 12),
                  ),
                ),
              ),
              if (_query.isNotEmpty)
                GestureDetector(
                  onTap: () {
                    _searchCtrl.clear();
                    setState(() => _query = '');
                  },
                  child: const Icon(Icons.close_rounded,
                      size: 14, color: AjplColors.textMuted),
                ),
            ],
          ),
        ),
        const Spacer(),
        Tooltip(
          message: '刷新列表',
          child: InkWell(
            onTap: () => context.read<InstanceStore>().refreshVersions(),
            borderRadius: BorderRadius.circular(8),
            child: Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: AjplColors.bgCard,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AjplColors.borderStrong),
              ),
              child: const Icon(Icons.refresh_rounded,
                  size: 16, color: AjplColors.lavender),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildHeaderRow() {
    const style = TextStyle(
      color: AjplColors.textMuted,
      fontSize: 11,
      letterSpacing: 0.6,
    );
    return Container(
      height: 28,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        children: [
          Expanded(
            child: Text('版本', style: style),
          ),
          const SizedBox(width: _chipW, child: Text('版本号', style: style)),
          const SizedBox(width: 14),
          SizedBox(
            width: _opsW,
            child: const Text('操作',
                textAlign: TextAlign.center, style: style),
          ),
        ],
      ),
    );
  }

  Widget _buildEmpty(bool noInstances) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            noInstances ? Icons.inbox_rounded : Icons.search_off_rounded,
            size: 40,
            color: AjplColors.textMuted.withOpacity(0.7),
          ),
          const SizedBox(height: 12),
          Text(
            noInstances ? '还没有安装任何版本' : '没有匹配的版本',
            style: const TextStyle(
              color: AjplColors.textSecondary,
              fontSize: 13,
              fontFamily: AjplTheme.brandFamily,
            ),
          ),
          if (noInstances) ...[
            const SizedBox(height: 14),
            TextButton(
              onPressed: () =>
                  context.read<ShellTabs>().go(ShellTabs.download),
              child: const Text('去下载中心安装',
                  style: TextStyle(color: AjplColors.lavender, fontSize: 12)),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _openSettings(McInstance instance) async {
    final mcDir = context.read<InstanceStore>().mcDir;
    await showDialog<void>(
      context: context,
      builder: (_) =>
          VersionSettingsDialog(instance: instance, mcDir: mcDir),
    );
  }

  Future<void> _launch(McInstance instance) async {
    final account = context.read<AccountStore>().selected;
    if (account == null) {
      _toast('请先在首页登录 / 创建账号', AjplColors.amethystDeep);
      return;
    }
    context.read<InstanceStore>().select(instance);
    context.read<LogStore>().info(
        '--- [版本库] 准备启动 ${instance.name} (${instance.version}) ---');
    if (!await ensureVersionFiles(context, instance)) return;
    if (!mounted) return;

    final launcher = context.read<LauncherService>();
    final result = await launcher.launch(instance, account);
    if (!mounted) return;
    if (Platform.isWindows &&
        result.success &&
        context.read<LauncherSettings>().autoMinimizeOnLaunch) {
      WindowService.minimize();
    }
    _toast(
      result.message,
      result.success
          ? AjplColors.statusOk.withOpacity(0.85)
          : AjplColors.statusError.withOpacity(0.85),
    );
  }

  void _toast(String message, Color color) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: color),
    );
  }
}

class _VersionRow extends StatelessWidget {
  const _VersionRow({
    required this.instance,
    required this.selected,
    required this.pinned,
    required this.chipWidth,
    required this.gearWidth,
    required this.launchWidth,
    required this.pinWidth,
    required this.onTap,
    required this.onLaunch,
    required this.onSettings,
    required this.onPin,
  });

  final McInstance instance;
  final bool selected;
  final bool pinned;
  final double chipWidth;
  final double gearWidth;
  final double launchWidth;
  final double pinWidth;
  final VoidCallback onTap;
  final VoidCallback onLaunch;
  final VoidCallback onSettings;
  final VoidCallback onPin;

  String get _badge {
    final m = RegExp(r'\d+\.\d+(\.\d+)?').firstMatch(instance.name);
    return m?.group(0) ?? '—';
  }

  IconData get _icon {
    final n = instance.name.toLowerCase();
    if (n.contains('fabric') ||
        n.contains('forge') ||
        n.contains('quilt') ||
        n.contains('neoforge')) {
      return Icons.eco_rounded;
    }
    if (n.contains('modpack') || n.contains('整合')) {
      return Icons.inventory_2_rounded;
    }
    return Icons.view_in_ar_rounded;
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected
          ? AjplColors.amethyst.withOpacity(0.12)
          : Colors.transparent,
      child: InkWell(
        onTap: onTap,
        hoverColor: AjplColors.lavender.withOpacity(0.05),
        child: Container(
          height: 46,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            border: Border(
              left: BorderSide(
                width: 2,
                color:
                    selected ? AjplColors.amethystBright : Colors.transparent,
              ),
            ),
          ),
          child: Row(
            children: [
              Icon(_icon, size: 18, color: AjplColors.lavender.withOpacity(0.85)),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  instance.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: selected
                        ? AjplColors.textPrimary
                        : AjplColors.textSecondary,
                    fontSize: 13,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
              ),
              SizedBox(
                width: chipWidth,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: AjplColors.amethyst.withOpacity(0.85),
                      borderRadius: BorderRadius.circular(3),
                    ),
                    child: Text(
                      _badge,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.3,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 14),
              SizedBox(
                width: gearWidth,
                child: Tooltip(
                  message: '版本设置',
                  child: InkWell(
                    onTap: onSettings,
                    borderRadius: BorderRadius.circular(6),
                    child: const Padding(
                      padding: EdgeInsets.all(4),
                      child: Icon(Icons.settings_rounded,
                          size: 16, color: AjplColors.textMuted),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: launchWidth,
                child: _RowButton(
                  label: '启动游戏',
                  onTap: onLaunch,
                ),
              ),
              const SizedBox(width: 6),
              SizedBox(
                width: pinWidth,
                child: Tooltip(
                  message: pinned ? '取消固定' : '固定到主页',
                  child: InkWell(
                    onTap: onPin,
                    borderRadius: BorderRadius.circular(6),
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: Icon(
                        pinned
                            ? Icons.push_pin_rounded
                            : Icons.push_pin_outlined,
                        size: 16,
                        color: pinned
                            ? AjplColors.amethystBright
                            : AjplColors.textMuted,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RowButton extends StatelessWidget {
  const _RowButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AjplColors.amethyst.withOpacity(0.16),
      borderRadius: BorderRadius.circular(5),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(5),
        child: Container(
          height: 26,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(5),
            border:
                Border.all(color: AjplColors.amethyst.withOpacity(0.45)),
          ),
          child: Text(
            label,
            style: const TextStyle(
              color: AjplColors.lavender,
              fontSize: 11,
              height: 1.1,
            ),
          ),
        ),
      ),
    );
  }
}