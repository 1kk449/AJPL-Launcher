import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/ajpl_colors.dart';
import '../../core/ajpl_theme.dart';
import '../../core/java_packages.dart';
import '../../data/services/account_store.dart';
import '../../data/services/java_probe.dart';
import '../../data/services/settings_store.dart';
import '../widgets/amethyst_logo.dart';

/// 首次启动引导是否已经展示过
const String _kGuideShown = 'ajpl.welcomeGuideShown';

/// 启动器启动时调用：没有账号、且从没弹过引导，就走一遍
/// 「欢迎 → 好的 → Java 运行时列表」。
///
/// 只弹一次：即使用户最后没建账号，也不会每次开启动器都糊一脸。
Future<void> showFirstRunGuideIfNeeded(BuildContext context) async {
  SharedPreferences sp;
  try {
    sp = await SharedPreferences.getInstance();
  } catch (_) {
    return;
  }
  if (sp.getBool(_kGuideShown) == true) return;
  if (!context.mounted) return;

  // 等 AccountStore 把自己从磁盘读出来，否则会把老用户误判成首次
  final store = context.read<AccountStore>();
  if (!store.isLoaded) {
    await Future<void>.delayed(const Duration(milliseconds: 700));
    if (!context.mounted) return;
  }
  if (store.accounts.isNotEmpty) {
    await sp.setBool(_kGuideShown, true);
    return;
  }

  try {
    await sp.setBool(_kGuideShown, true);
  } catch (_) {}
  if (!context.mounted) return;

  // 注意：欢迎和 Java 列表放在同一个 Dialog 里切步骤。
  // 之前拆成两个 dialog 先 pop 再 push，Windows release 下会触发
  // flutter_windows.dll 的 0xc0000409 崩溃，合并后规避了这个问题。
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const FirstRunGuideDialog(),
  );
}

// ---------------------------------------------------------------- 引导弹窗

class FirstRunGuideDialog extends StatefulWidget {
  const FirstRunGuideDialog({super.key, this.startAtJava = false});

  /// 直接从 Java 运行时列表开始（设置页的「Java 下载」入口用）
  final bool startAtJava;

  @override
  State<FirstRunGuideDialog> createState() => _FirstRunGuideDialogState();
}

class _FirstRunGuideDialogState extends State<FirstRunGuideDialog> {
  /// 0 = 欢迎，1 = Java 运行时
  int _step = 0;

  bool _scanning = false;
  List<DetectedJava> _detected = const <DetectedJava>[];

  @override
  void initState() {
    super.initState();
    if (widget.startAtJava) {
      _step = 1;
      _scanning = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _scan();
      });
    }
  }

  String get _mcDir {
    final s = context.read<LauncherSettings>();
    final dir = s.gameDirectory.trim();
    if (dir.isEmpty || dir.contains('默认')) {
      return '${Platform.environment['APPDATA']}\\.minecraft';
    }
    return dir;
  }

  void _goJava() {
    setState(() {
      _step = 1;
      _scanning = true;
    });
    _scan();
  }

  Future<void> _scan() async {
    List<DetectedJava> list = const <DetectedJava>[];
    try {
      list = await JavaProbe.scan(mcDir: _mcDir);
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _detected = list;
      _scanning = false;
    });
  }

  DetectedJava? _hitFor(int major) {
    for (final d in _detected) {
      if (d.major == major) return d;
    }
    return null;
  }

  Future<void> _download(JavaPackage pkg) async {
    var ok = false;
    try {
      ok = await launchUrl(Uri.parse(pkg.url), mode: LaunchMode.externalApplication);
    } catch (_) {}
    if (!mounted) return;
    if (!ok) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(
          content: Text('无法打开浏览器，请手动下载：${pkg.url}'),
          backgroundColor: AjplColors.statusError,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: AjplColors.bgSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(6),
        side: const BorderSide(color: AjplColors.borderStrong),
      ),
      child: SizedBox(
        width: 528,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 22, 24, 18),
          // 不用 AnimatedSize / AnimatedSwitcher：在 Windows release 下
          // 弹窗内做尺寸动画会触发无障碍树重建，进而 0xc0000409 崩溃。
          child: _step == 0 ? _welcome() : _javaList(),
        ),
      ),
    );
  }

  // ------------------------------------------------------------- 第一步

  Widget _welcome() {
    return Column(
      key: const ValueKey('welcome'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const AmethystLogo(size: 30, glow: true),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: const [
                Text(
                  '欢迎使用 AJPL',
                  style: TextStyle(
                    color: AjplColors.textPrimary,
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    fontFamily: AjplTheme.brandFamily,
                    letterSpacing: 1.2,
                  ),
                ),
                SizedBox(height: 3),
                Text(
                  'Amethyst Java Portable Launcher',
                  style: TextStyle(
                    color: AjplColors.textMuted,
                    fontSize: 10.5,
                    letterSpacing: 0.6,
                  ),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 18),
        Container(height: 1, color: AjplColors.divider),
        const SizedBox(height: 16),
        const Text(
          '看起来这是你第一次打开 AJPL。',
          style: TextStyle(
            color: AjplColors.textPrimary,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 10),
        const Text(
          '启动游戏前需要准备好两样东西：\n'
          '· 一个账号（离线账号就够用）\n'
          '· 对应版本的 Java 运行时',
          style: TextStyle(
            color: AjplColors.textSecondary,
            fontSize: 12,
            height: 1.7,
          ),
        ),
        const SizedBox(height: 10),
        const Text(
          '点「好的」先看一下本机都装了哪些 Java，缺的可以直接下载。'
          '账号可以在右侧导航的「账户」里创建。',
          style: TextStyle(
            color: AjplColors.textMuted,
            fontSize: 11.5,
            height: 1.7,
          ),
        ),
        const SizedBox(height: 22),
        Align(
          alignment: Alignment.centerRight,
          child: _FlatButton(
            label: '好的',
            filled: true,
            onTap: _goJava,
          ),
        ),
      ],
    );
  }

  // ------------------------------------------------------------- 第二步

  Widget _javaList() {
    final installedCount =
        javaPackages.where((p) => _hitFor(p.major) != null).length;

    return Column(
      key: const ValueKey('java'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(Icons.coffee_rounded,
                size: 20, color: AjplColors.amethystBright),
            const SizedBox(width: 10),
            const Text(
              'Java 运行时',
              style: TextStyle(
                color: AjplColors.textPrimary,
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
            const Spacer(),
            if (_scanning)
              const SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AjplColors.amethystBright,
                ),
              )
            else
              Text(
                '已安装 $installedCount / ${javaPackages.length}',
                style:
                    const TextStyle(color: AjplColors.textMuted, fontSize: 11),
              ),
          ],
        ),
        const SizedBox(height: 6),
        const Text(
          '不同 Minecraft 版本需要不同的 Java。已安装的直接可用，没装的点下载。',
          style: TextStyle(
              color: AjplColors.textMuted, fontSize: 11.5, height: 1.6),
        ),
        const SizedBox(height: 14),
        Container(
          decoration: BoxDecoration(
            color: AjplColors.bgCard,
            borderRadius: BorderRadius.circular(4),
            border: Border.all(color: AjplColors.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (var i = 0; i < javaPackages.length; i++) ...[
                if (i > 0)
                  const Divider(height: 1, color: AjplColors.divider),
                _javaRow(javaPackages[i]),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: Text(
                _scanning
                    ? '正在检测本机 Java…'
                    : '提示：下载会打开浏览器，安装完成后回来点一下刷新即可。',
                style: const TextStyle(
                    color: AjplColors.textMuted, fontSize: 10.5, height: 1.5),
              ),
            ),
            const SizedBox(width: 10),
            _FlatButton(
              label: '刷新',
              onTap: _scanning
                  ? null
                  : () {
                      setState(() => _scanning = true);
                      _scan();
                    },
            ),
            const SizedBox(width: 8),
            _FlatButton(
              label: '完成',
              filled: true,
              onTap: () => Navigator.of(context).pop(),
            ),
          ],
        ),
      ],
    );
  }

  Widget _javaRow(JavaPackage pkg) {
    final hit = _hitFor(pkg.major);
    final installed = hit != null;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 11, 12, 11),
      child: Row(
        children: [
          SizedBox(
            width: 74,
            child: Text(
              pkg.label,
              style: TextStyle(
                color:
                    installed ? AjplColors.textPrimary : AjplColors.textSecondary,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Expanded(
            child: Text(
              installed ? '${hit.versionString}  ·  ${hit.path}' : pkg.fileName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style:
                  const TextStyle(color: AjplColors.textMuted, fontSize: 10.5),
            ),
          ),
          const SizedBox(width: 10),
          if (installed)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: const [
                Icon(Icons.check_circle_rounded,
                    size: 13, color: AjplColors.statusOk),
                SizedBox(width: 5),
                Text(
                  '已下载',
                  style: TextStyle(
                      color: AjplColors.statusOk,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600),
                ),
              ],
            )
          else
            _FlatButton(
              label: '下载',
              filled: true,
              compact: true,
              onTap: () => _download(pkg),
            ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- 小按钮

class _FlatButton extends StatelessWidget {
  const _FlatButton({
    required this.label,
    this.onTap,
    this.filled = false,
    this.compact = false,
  });

  final String label;
  final VoidCallback? onTap;
  final bool filled;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(4),
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 14 : 18,
            vertical: compact ? 5 : 8,
          ),
          decoration: BoxDecoration(
            gradient: filled ? AjplColors.amethystButtonGradient : null,
            borderRadius: BorderRadius.circular(4),
            border: filled ? null : Border.all(color: AjplColors.border),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: filled ? Colors.white : AjplColors.textSecondary,
              fontSize: 12,
              fontWeight: filled ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }
}