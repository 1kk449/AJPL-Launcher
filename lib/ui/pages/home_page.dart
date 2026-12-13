import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/ajpl_colors.dart';
import '../../core/ajpl_theme.dart';
import '../../core/app_changelog.dart';
import '../../data/models/account.dart';
import '../../data/models/mc_instance.dart';
import '../../data/services/account_store.dart';
import '../../data/services/instance_store.dart';
import '../../data/services/launcher_service.dart';
import '../../data/services/log_store.dart';
import '../../data/services/settings_store.dart';
import '../../data/services/shell_tabs.dart';
import '../../data/services/skin_store.dart';
import '../../data/services/window_service.dart';
import '../dialogs/ms_account_dialog.dart';
import '../dialogs/version_settings_dialog.dart';
import '../dialogs/offline_account_dialog.dart';
import '../widgets/amethyst_logo.dart';
import '../widgets/repair_flow.dart';
import '../widgets/skin_avatar.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    final instanceStore = context.watch<InstanceStore>();
    final selected = instanceStore.selected;
    // 主页启动固定使用版本库里钉选的版本；没有固定再退回当前选中
    final pinned = instanceStore.pinned;
    final launchInstance = pinned ?? selected;
    final launcher = context.read<LauncherService>();
    final log = context.read<LogStore>();

    return Container(
      decoration: AjplTheme.backgroundDecoration(),
      child: SafeArea(
        child: Column(
          children: [
            const _AjplHeader(),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 2, 16, 16),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Expanded(
                      flex: 2,
                      child: _HomeChangelog(),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      flex: 1,
                      child: _LaunchPanel(
                        instance: launchInstance,
                        pinned: pinned != null,
                        onLaunch: launchInstance == null
                            ? null
                            : (account) => _launch(
                                  context,
                                  launcher,
                                  log,
                                  launchInstance,
                                  account,
                                ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _launch(
    BuildContext context,
    LauncherService launcher,
    LogStore log,
    McInstance instance,
    Account? account,
  ) async {
    if (account == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('请先在右侧登录 / 创建账号'),
          backgroundColor: AjplColors.amethystDeep,
        ),
      );
      return;
    }
    log.info('--- 准备启动实例 ${instance.name} (${instance.version}) ---');
    if (!await ensureVersionFiles(context, instance)) return;
    if (!context.mounted) return;
    final result = await launcher.launch(instance, account);
    if (Platform.isWindows &&
        result.success &&
        context.read<LauncherSettings>().autoMinimizeOnLaunch) {
      WindowService.minimize();
    }
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(result.message),
        backgroundColor: result.success
            ? AjplColors.statusOk.withOpacity(0.85)
            : AjplColors.statusError.withOpacity(0.85),
      ),
    );
  }

}

// ------------------------------------------------------------------ 顶栏

class _AjplHeader extends StatelessWidget {
  const _AjplHeader();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 16, 14, 8),
      child: Row(
        children: [
          const AmethystLogo(size: 32, glow: true),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'AJPL',
                  style: TextStyle(
                    color: AjplColors.textPrimary,
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    fontFamily: AjplTheme.brandFamily,
                    letterSpacing: 1.6,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Amethyst Java Portable Launcher',
                  style: TextStyle(
                    color: AjplColors.lavender.withOpacity(0.78),
                    fontSize: 10,
                    letterSpacing: 0.4,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: () => Scaffold.of(context).openEndDrawer(),
            icon: const Icon(Icons.menu_rounded, color: AjplColors.lavender),
          ),
          IconButton(
            tooltip: '下载中心',
            onPressed: () => context.read<ShellTabs>().go(ShellTabs.download),
            icon: const Icon(Icons.download_rounded, color: AjplColors.lavender),
          ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------ 左侧：版本列表

// ------------------------------------------------------------ 左侧：更新日志

/// 首页左侧大块：展示各版本更新内容，并给出官网入口。
class _HomeChangelog extends StatelessWidget {
  const _HomeChangelog();

  @override
  Widget build(BuildContext context) {
    final latest = appChangelog.first;
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
      decoration: BoxDecoration(
        color: AjplColors.bgCard.withOpacity(0.35),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AjplColors.borderStrong),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              const Icon(
                Icons.auto_awesome_rounded,
                size: 15,
                color: AjplColors.amethystBright,
              ),
              const SizedBox(width: 7),
              const Text(
                '更新日志',
                style: TextStyle(
                  color: AjplColors.textSecondary,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.0,
                  fontFamily: AjplTheme.brandFamily,
                ),
              ),
              const SizedBox(width: 8),
              _VersionBadge(version: latest.version),
              const Spacer(),
              Text(
                latest.date,
                style: const TextStyle(
                  color: AjplColors.textMuted,
                  fontSize: 10.5,
                  letterSpacing: 0.4,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // 条目多时可以滚动，不会把官网按钮挤出卡片
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.only(right: 2),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var i = 0; i < appChangelog.length; i++) ...[
                    if (i > 0) const _ChangelogDivider(),
                    _ChangelogSection(entry: appChangelog[i]),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          const _OfficialSiteButton(),
        ],
      ),
    );
  }
}

/// 版本号徽标，例如 v1.0.3-beta
class _VersionBadge extends StatelessWidget {
  const _VersionBadge({required this.version});

  final String version;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
      decoration: BoxDecoration(
        color: AjplColors.amethyst.withOpacity(0.14),
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: AjplColors.amethyst.withOpacity(0.4)),
      ),
      child: Text(
        'v$version',
        style: const TextStyle(
          color: AjplColors.amethystBright,
          fontSize: 10,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.3,
        ),
      ),
    );
  }
}

/// 单个版本的条目块
class _ChangelogSection extends StatelessWidget {
  const _ChangelogSection({required this.entry});

  final ChangelogEntry entry;

  @override
  Widget build(BuildContext context) {
    final isLatest = identical(entry, appChangelog.first);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 非最新版本用一行灰字标出，避免视觉上抢戏
        if (!isLatest)
          Padding(
            padding: const EdgeInsets.only(bottom: 7),
            child: Row(
              children: [
                Text(
                  'v${entry.version}',
                  style: const TextStyle(
                    color: AjplColors.textMuted,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.3,
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  entry.date,
                  style: TextStyle(
                    color: AjplColors.textMuted.withOpacity(0.7),
                    fontSize: 9.5,
                  ),
                ),
              ],
            ),
          ),
        for (final item in entry.items) _ChangelogLine(text: item),
      ],
    );
  }
}

class _ChangelogLine extends StatelessWidget {
  const _ChangelogLine({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 硬边小方块，和整体几何风格一致
          Container(
            width: 4,
            height: 4,
            margin: const EdgeInsets.only(top: 6.5, right: 9),
            decoration: BoxDecoration(
              color: AjplColors.amethyst.withOpacity(0.85),
              borderRadius: BorderRadius.circular(1),
            ),
          ),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                color: AjplColors.textSecondary,
                fontSize: 11.5,
                height: 1.55,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ChangelogDivider extends StatelessWidget {
  const _ChangelogDivider();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 3, bottom: 11),
      child: Row(
        children: [
          Expanded(child: Container(height: 1, color: AjplColors.divider)),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 8),
            child: Text(
              '更早',
              style: TextStyle(color: AjplColors.textMuted, fontSize: 9),
            ),
          ),
          Expanded(child: Container(height: 1, color: AjplColors.divider)),
        ],
      ),
    );
  }
}

/// 「前往官网」按钮，外部浏览器打开 ajpl.ccwu.cc
class _OfficialSiteButton extends StatelessWidget {
  const _OfficialSiteButton();

  Future<void> _open(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final ok = await launchUrl(
        Uri.parse(officialSite),
        mode: LaunchMode.externalApplication,
      );
      if (!ok) {
        messenger.showSnackBar(
          const SnackBar(
            content: Text('无法打开浏览器，请手动访问 $officialSite'),
            backgroundColor: AjplColors.amethystDeep,
          ),
        );
      }
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('无法打开浏览器，请手动访问 $officialSite'),
          backgroundColor: AjplColors.statusError,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 40,
      width: double.infinity,
      child: Material(
        color: AjplColors.amethyst.withOpacity(0.14),
        borderRadius: BorderRadius.circular(10),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _open(context),
          hoverColor: AjplColors.amethyst.withOpacity(0.10),
          splashColor: AjplColors.amethyst.withOpacity(0.20),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              children: [
                const Icon(
                  Icons.public_rounded,
                  size: 15,
                  color: AjplColors.amethystBright,
                ),
                const SizedBox(width: 7),
                const Text(
                  '前往官网',
                  style: TextStyle(
                    color: AjplColors.amethystBright,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    officialSite.replaceFirst('https://', ''),
                    style: TextStyle(
                      color: AjplColors.textMuted.withOpacity(0.9),
                      fontSize: 10.5,
                    ),
                  ),
                ),
                const Icon(
                  Icons.arrow_forward_rounded,
                  size: 14,
                  color: AjplColors.amethystBright,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ------------------------------------------------------ 右侧：PCL 风格启动面板

class _LaunchPanel extends StatefulWidget {
  const _LaunchPanel({
    required this.instance,
    required this.pinned,
    required this.onLaunch,
  });

  final McInstance? instance;

  /// 当前启动的版本来自版本库钉选
  final bool pinned;

  /// 为 null 表示没有可启动的版本
  final Future<void> Function(Account account)? onLaunch;

  @override
  State<_LaunchPanel> createState() => _LaunchPanelState();
}

class _LaunchPanelState extends State<_LaunchPanel> {
  AccountType _tab = AccountType.offline;
  bool _tabInited = false;

  List<Account> _accountsOf(AccountStore store, AccountType type) =>
      store.accounts.where((a) => a.type == type).toList();

  Account? _currentOf(AccountStore store) {
    final list = _accountsOf(store, _tab);
    if (list.isEmpty) return null;
    final selected = store.selected;
    if (selected != null && selected.type == _tab) return selected;
    return list.first;
  }

  void _switchTab(AccountStore store, AccountType type) {
    if (_tab == type) return;
    setState(() => _tab = type);
    final list = _accountsOf(store, type);
    if (list.isNotEmpty) {
      final selected = store.selected;
      if (selected == null || selected.type != type) {
        store.select(list.first);
      }
    }
  }

  Future<void> _addAccount() async {
    if (_tab == AccountType.offline) {
      await showDialog<void>(
        context: context,
        builder: (_) => const OfflineAccountDialog(),
      );
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (_) => const MicrosoftAccountDialog(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AccountStore>();
    if (!_tabInited && store.isLoaded) {
      _tabInited = true;
      final selected = store.selected;
      _tab = (selected != null && selected.type == AccountType.microsoft)
          ? AccountType.microsoft
          : AccountType.offline;
    }
    final current = _currentOf(store);

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [AjplColors.bgCard, AjplColors.bgSurface],
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AjplColors.borderStrong),
        boxShadow: [
          BoxShadow(
            color: AjplColors.amethyst.withOpacity(0.14),
            blurRadius: 22,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              _TypeTab(
                label: '正版',
                icon: Icons.verified_user_rounded,
                active: _tab == AccountType.microsoft,
                onTap: () => _switchTab(store, AccountType.microsoft),
              ),
              const SizedBox(width: 8),
              _TypeTab(
                label: '离线',
                icon: Icons.link_rounded,
                active: _tab == AccountType.offline,
                onTap: () => _switchTab(store, AccountType.offline),
              ),
            ],
          ),
          const Spacer(),
          _AccountHead(account: current),
          const SizedBox(height: 18),
          _AccountSelector(
            accounts: _accountsOf(store, _tab),
            current: current,
            onSelect: (a) => store.select(a),
            onAdd: _addAccount,
            emptyHint: _tab == AccountType.offline ? '未创建离线账号' : '未登录正版账号',
          ),
          const Spacer(),
          // 启动版本来自版本库钉选时给个明示，避免用户疑惑选的不是当前实例
          if (widget.pinned && widget.instance != null) ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(
                  Icons.push_pin_rounded,
                  size: 11,
                  color: AjplColors.amethystBright,
                ),
                const SizedBox(width: 4),
                Text(
                  '版本库已固定 · ${widget.instance!.name}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AjplColors.amethystBright.withOpacity(0.85),
                    fontSize: 10,
                    letterSpacing: 0.3,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
          ],
          _LaunchButton(
            instance: widget.instance,
            enabled: widget.onLaunch != null && current != null,
            onTap: () {
              final handler = widget.onLaunch;
              if (handler == null || current == null) return;
              handler(current);
            },
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _WideButton(
                  label: '版本选择',
                  onTap: () =>
                      context.read<ShellTabs>().go(ShellTabs.library),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _WideButton(
                  label: '版本设置',
                  onTap: () => _openVersionSettings(context),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _openVersionSettings(BuildContext context) async {
    final instance = widget.instance;
    final mcDir = context.read<InstanceStore>().mcDir;
    if (instance == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('还没有选择版本'),
          backgroundColor: AjplColors.amethystDeep,
        ),
      );
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (_) =>
          VersionSettingsDialog(instance: instance, mcDir: mcDir),
    );
  }
}

class _TypeTab extends StatelessWidget {
  const _TypeTab({
    required this.label,
    required this.icon,
    required this.active,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            gradient: active
                ? const LinearGradient(
                    colors: [AjplColors.amethyst, AjplColors.amethystDeep],
                  )
                : null,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: active
                  ? AjplColors.amethystBright.withOpacity(0.6)
                  : AjplColors.borderStrong,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 14,
                color: active ? Colors.white : AjplColors.textMuted,
              ),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  color: active ? Colors.white : AjplColors.textMuted,
                  fontSize: 11.5,
                  fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AccountHead extends StatelessWidget {
  const _AccountHead({required this.account});

  final Account? account;

  @override
  Widget build(BuildContext context) {
    final skins = context.watch<SkinStore>();
    Widget head;
    if (account != null && skins.hasSkin(account!.uuid)) {
      head = SkinHead(file: skins.fileFor(account!.uuid), size: 100);
    } else {
      head = const _PixelSteveHead(size: 100);
    }
    return Container(
      width: 100,
      height: 100,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AjplColors.borderStrong),
        boxShadow: [
          BoxShadow(
            color: AjplColors.amethyst.withOpacity(0.18),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: head,
    );
  }
}

/// 离线默认头像（经典 Steve 像素头，8×8 手绘，不依赖外部资源）
class _PixelSteveHead extends StatelessWidget {
  const _PixelSteveHead({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _StevePainter()),
    );
  }
}

class _StevePainter extends CustomPainter {
  static const List<String> _map = [
    'HHHHHHHH',
    'HHHHHHHH',
    'HSSSSSSH',
    'SSSSSSSS',
    'SWBSSBWS',
    'SSSNNSSS',
    'SSNDDNSS',
    'SSDDDDSS',
  ];

  static const Map<String, Color> _palette = {
    'H': Color(0xFF3A2718),
    'S': Color(0xFFC68E67),
    'W': Color(0xFFF2F2F2),
    'B': Color(0xFF4A5FA5),
    'N': Color(0xFF8A5A3C),
    'D': Color(0xFF4A3121),
  };

  @override
  void paint(Canvas canvas, Size size) {
    final cell = size.width / 8;
    final paint = Paint()..isAntiAlias = false;
    for (var y = 0; y < 8; y++) {
      final row = _map[y];
      for (var x = 0; x < 8; x++) {
        paint.color = _palette[row[x]] ?? const Color(0xFFC68E67);
        canvas.drawRect(
          Rect.fromLTWH(x * cell, y * cell, cell + 0.5, cell + 0.5),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _AccountSelector extends StatelessWidget {
  const _AccountSelector({
    required this.accounts,
    required this.current,
    required this.onSelect,
    required this.onAdd,
    required this.emptyHint,
  });

  final List<Account> accounts;
  final Account? current;
  final ValueChanged<Account> onSelect;
  final VoidCallback onAdd;
  final String emptyHint;

  @override
  Widget build(BuildContext context) {
    final bar = Container(
      height: 38,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: AjplColors.bgDeep.withOpacity(0.55),
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: AjplColors.borderStrong),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              current?.username ?? emptyHint,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: current == null
                    ? AjplColors.textMuted
                    : AjplColors.textPrimary,
                fontSize: 12.5,
              ),
            ),
          ),
          const Icon(Icons.expand_more_rounded,
              size: 16, color: AjplColors.textMuted),
        ],
      ),
    );

    final hasAccounts = accounts.isNotEmpty;

    return Row(
      children: [
        Expanded(
          child: hasAccounts
              ? PopupMenuButton<Account>(
                  tooltip: '',
                  color: AjplColors.bgSurface,
                  offset: const Offset(0, 40),
                  onSelected: onSelect,
                  itemBuilder: (_) => [
                    for (final a in accounts)
                      PopupMenuItem<Account>(
                        value: a,
                        height: 36,
                        child: Row(
                          children: [
                            Icon(
                              a.type == AccountType.microsoft
                                  ? Icons.verified_user_rounded
                                  : Icons.link_rounded,
                              size: 13,
                              color: AjplColors.lavender,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                a.username,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: AjplColors.textPrimary,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                  child: bar,
                )
              : GestureDetector(onTap: onAdd, child: bar),
        ),
        const SizedBox(width: 8),
        Tooltip(
          message: '添加账号',
          child: Material(
            color: AjplColors.bgDeep.withOpacity(0.55),
            borderRadius: BorderRadius.circular(9),
            child: InkWell(
              onTap: onAdd,
              borderRadius: BorderRadius.circular(9),
              child: Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(color: AjplColors.borderStrong),
                ),
                child: const Icon(Icons.add_rounded,
                    size: 18, color: AjplColors.lavender),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _LaunchButton extends StatelessWidget {
  const _LaunchButton({
    required this.instance,
    required this.enabled,
    required this.onTap,
  });

  final McInstance? instance;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final titleColor = enabled ? Colors.white : AjplColors.textMuted;
    final subColor = enabled
        ? Colors.white.withOpacity(0.78)
        : AjplColors.textMuted.withOpacity(0.8);
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          height: 76,
          width: double.infinity,
          decoration: BoxDecoration(
            gradient: enabled
                ? const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [AjplColors.amethyst, AjplColors.amethystDeep],
                  )
                : null,
            color: enabled ? null : AjplColors.bgDeep.withOpacity(0.4),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: enabled
                  ? AjplColors.amethystBright.withOpacity(0.55)
                  : AjplColors.borderStrong,
            ),
            boxShadow: enabled
                ? [
                    BoxShadow(
                      color: AjplColors.amethyst.withOpacity(0.35),
                      blurRadius: 20,
                      offset: const Offset(0, 8),
                    ),
                  ]
                : null,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                '启动游戏',
                style: TextStyle(
                  color: titleColor,
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 2,
                ),
              ),
              const SizedBox(height: 5),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Text(
                  instance?.name ?? '未选择版本',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: subColor, fontSize: 12),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WideButton extends StatelessWidget {
  const _WideButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AjplColors.bgDeep.withOpacity(0.45),
      borderRadius: BorderRadius.circular(9),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(9),
        child: Container(
          height: 38,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(9),
            border: Border.all(color: AjplColors.borderStrong),
          ),
          child: Text(
            label,
            style: const TextStyle(color: AjplColors.lavender, fontSize: 12),
          ),
        ),
      ),
    );
  }
}
