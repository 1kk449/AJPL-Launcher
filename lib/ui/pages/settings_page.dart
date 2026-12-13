import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/ajpl_colors.dart';
import '../../core/ajpl_theme.dart';
import '../../core/settings_sections.dart';
import '../../data/services/log_store.dart';
import '../../data/services/settings_store.dart';
import '../../data/services/settings_tabs.dart';
import '../../data/services/update_service.dart';
import '../../data/services/window_service.dart';
import '../dialogs/update_dialog.dart';
import '../widgets/setting_group_card.dart';
import 'game_manage_page.dart';
import 'java_manage_page.dart';

class SettingsPage extends StatefulWidget {
 const SettingsPage({super.key});

 @override
 State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> with SingleTickerProviderStateMixin {
 /// 分区切换后用于回到顶部。
 ///
 /// 这里刻意不给 ListView 加 key：换 key 会让整棵列表连同滚动视口一起重建，
 /// Windows 上无障碍树跟着重建，偶发触发引擎崩溃。用 controller 复位更稳。
 final ScrollController _scroll = ScrollController();

 /// 分区切换过渡：新分区淡入 + 轻微上移
 late final AnimationController _anim = AnimationController(
 vsync: this,
 duration: const Duration(milliseconds: 210),
 value: 1,
 );
 late final Animation<double> _fade = Tween<double>(begin: 0.15, end: 1).animate(
 CurvedAnimation(parent: _anim, curve: Curves.easeOut),
 );
 late final Animation<Offset> _slide = Tween<Offset>(
 begin: const Offset(0, 0.012),
 end: Offset.zero,
 ).animate(CurvedAnimation(parent: _anim, curve: Curves.easeOutCubic));

 SettingsTabs? _tabs;

 @override
 void didChangeDependencies() {
 super.didChangeDependencies();
 final tabs = context.read<SettingsTabs>();
 if (!identical(tabs, _tabs)) {
 _tabs?.removeListener(_onSectionChanged);
 _tabs = tabs;
 _tabs!.addListener(_onSectionChanged);
 }
 }

 void _onSectionChanged() {
 if (!mounted) return;
 _anim.forward(from: 0);
 WidgetsBinding.instance.addPostFrameCallback((_) {
 if (_scroll.hasClients) _scroll.jumpTo(0);
 });
 }

 @override
 void dispose() {
 _tabs?.removeListener(_onSectionChanged);
 _anim.dispose();
 _scroll.dispose();
 super.dispose();
 }

 @override
 Widget build(BuildContext context) {
 final s = context.watch<LauncherSettings>();
 final section = settingsSectionOf(context.watch<SettingsTabs>().section);
 return Container(
 decoration: AjplTheme.backgroundDecoration(),
 child: SafeArea(
 child: FadeTransition(
 opacity: _fade,
 child: SlideTransition(
 position: _slide,
 child: ListView(
 controller: _scroll,
 padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
 children: [
 Row(
 crossAxisAlignment: CrossAxisAlignment.center,
 children: [
 const Text(
 '设置',
 style: TextStyle(
 color: AjplColors.textPrimary,
 fontSize: 22,
 fontWeight: FontWeight.w800,
 fontFamily: AjplTheme.brandFamily,
 letterSpacing: 1.4,
 ),
 ),
 const SizedBox(width: 10),
 // 当前分区胶囊，让用户明确自己在哪一页
 Container(
 padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
 decoration: BoxDecoration(
 color: AjplColors.amethyst.withOpacity(0.14),
 borderRadius: BorderRadius.circular(4),
 border: Border.all(color: AjplColors.amethyst.withOpacity(0.45)),
 ),
 child: Row(
 mainAxisSize: MainAxisSize.min,
 children: [
 Icon(section.icon, size: 11, color: AjplColors.amethystBright),
 const SizedBox(width: 4),
 Text(
 section.label,
 style: const TextStyle(
 color: AjplColors.amethystBright,
 fontSize: 10.5,
 fontWeight: FontWeight.w700,
 letterSpacing: 0.6,
 ),
 ),
 ],
 ),
 ),
 ],
 ),
 const SizedBox(height: 5),
 Text(
 section.hint,
 style: const TextStyle(color: AjplColors.textMuted, fontSize: 11),
 ),
 const SizedBox(height: 16),
 ..._groupsFor(section.type, s),
 ],
 ),
 ),
 ),
 ),
 );
 }

 /// 各分区包含的设置组。通用偏 Minecraft，个性化偏启动器外观/行为，
 /// 其他放 JVM 与本地数据这类偏底层的项。
 List<Widget> _groupsFor(String type, LauncherSettings s) {
 switch (type) {
 case 'general':
 return <Widget>[
 _ManageGroup(settings: s),
 _DownloadGroup(settings: s),
 _ResourceGroup(settings: s),
 ];
 case 'personalize':
 return <Widget>[
 _PersonalizeGroup(settings: s),
 const _UpdateGroup(),
 ];
 default:
 return <Widget>[
 _JvmGroup(settings: s),
 const _MemoryMonitor(),
 const SizedBox(height: 8),
 const _DangerZoneTile(),
 ];
 }
 }
}

class _ManageGroup extends StatelessWidget {
 const _ManageGroup({required this.settings});
 final LauncherSettings settings;

 @override
 Widget build(BuildContext context) {
 final gameDir = settings.gameDirectory.trim();
 final javaDisplay = settings.javaPath.isEmpty
 ? '自动'
 : settings.javaPath.split('\\').last;
 return SettingGroupCard(
 title: '运行环境',
 icon: Icons.computer_rounded,
 children: [
 SettingRow(
 label: '游戏管理',
 value: gameDir.isEmpty || gameDir.contains('默认') ? '默认 (.minecraft)' : gameDir.split('\\').last,
 onTap: () {
 Navigator.of(context).push(
 MaterialPageRoute<void>(builder: (_) => const GameManagePage()),
 );
 },
 ),
 const Divider(height: 1, color: AjplColors.divider, indent: 14, endIndent: 14),
 SettingRow(
 label: 'Java 管理',
 value: javaDisplay,
 onTap: () {
 Navigator.of(context).push(
 MaterialPageRoute<void>(builder: (_) => const JavaManagePage()),
 );
 },
 ),
 ],
 );
 }
}

class _PersonalizeGroup extends StatelessWidget {
 const _PersonalizeGroup({required this.settings});
 final LauncherSettings settings;

 @override
 Widget build(BuildContext context) {
 return SettingGroupCard(
 title: '个性化',
 icon: Icons.tune_rounded,
 children: [
 SettingToggleRow(
 label: '窗口置顶',
 icon: Icons.push_pin_rounded,
 value: settings.windowTopmost,
 onChanged: (v) {
 settings.setWindowTopmost(v);
 if (!Platform.isWindows) return;
 final ok = WindowService.setTopmost(v);
 if (!ok && context.mounted) {
 ScaffoldMessenger.of(context).showSnackBar(
 const SnackBar(
 content: Text('置顶失败：没有找到启动器窗口'),
 backgroundColor: AjplColors.statusError,
 ),
 );
 }
 },
 ),
 const Divider(height: 1, color: AjplColors.divider, indent: 14, endIndent: 14),
 SettingToggleRow(
 label: '启动时自动最小化启动器',
 icon: Icons.picture_in_picture_alt_rounded,
 subtitle: '启动游戏后自动最小化启动器窗口',
 value: settings.autoMinimizeOnLaunch,
 onChanged: settings.setAutoMinimizeOnLaunch,
 ),
 ],
 );
 }
}

class _JvmGroup extends StatelessWidget {
 const _JvmGroup({required this.settings});
 final LauncherSettings settings;

 @override
 Widget build(BuildContext context) {
 final maxMem = settings.maxMemoryMb;
 final initMem = settings.initialMemoryMb;

 return SettingGroupCard(
 title: 'JVM 内存配置',
 icon: Icons.memory_rounded,
 children: [
 Padding(
 padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
 child: Column(
 crossAxisAlignment: CrossAxisAlignment.start,
 children: [
 Row(
 mainAxisAlignment: MainAxisAlignment.spaceBetween,
 children: [
 const Text('最大内存',
 style: TextStyle(color: AjplColors.textSecondary, fontSize: 12, fontWeight: FontWeight.w600)),
 Text('${maxMem} MB',
 style: const TextStyle(color: AjplColors.amethystBright, fontSize: 14, fontWeight: FontWeight.w800)),
 ],
 ),
 SliderTheme(
 data: SliderThemeData(
 activeTrackColor: AjplColors.amethyst,
 inactiveTrackColor: AjplColors.border,
 thumbColor: AjplColors.amethystBright,
 overlayColor: AjplColors.amethyst.withOpacity(0.2),
 trackHeight: 4,
 thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
 ),
 child: Slider(
 value: maxMem.clamp(1024, 16384).toDouble(),
 min: 1024,
 max: 16384,
 divisions: 31,
 onChanged: (v) => settings.setMaxMemory(v.round()),
 ),
 ),
 const Row(
 mainAxisAlignment: MainAxisAlignment.spaceBetween,
 children: [
 Text('1 GB', style: TextStyle(color: AjplColors.textMuted, fontSize: 10)),
 Text('16 GB', style: TextStyle(color: AjplColors.textMuted, fontSize: 10)),
 ],
 ),
 ],
 ),
 ),
 const Divider(height: 1, color: AjplColors.divider, indent: 14, endIndent: 14),
 Padding(
 padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
 child: Column(
 crossAxisAlignment: CrossAxisAlignment.start,
 children: [
 Row(
 mainAxisAlignment: MainAxisAlignment.spaceBetween,
 children: [
 const Text('初始内存',
 style: TextStyle(color: AjplColors.textSecondary, fontSize: 12, fontWeight: FontWeight.w600)),
 Text('${initMem} MB',
 style: const TextStyle(color: AjplColors.lavender, fontSize: 14, fontWeight: FontWeight.w700)),
 ],
 ),
 SliderTheme(
 data: SliderThemeData(
 activeTrackColor: AjplColors.amethystDim,
 inactiveTrackColor: AjplColors.border,
 thumbColor: AjplColors.lavender,
 overlayColor: AjplColors.lavender.withOpacity(0.2),
 trackHeight: 4,
 thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
 ),
 child: Slider(
 value: initMem.clamp(256, 8192).toDouble(),
 min: 256,
 max: 8192,
 divisions: 31,
 onChanged: (v) => settings.setInitialMemory(v.round()),
 ),
 ),
 const Row(
 mainAxisAlignment: MainAxisAlignment.spaceBetween,
 children: [
 Text('256 MB', style: TextStyle(color: AjplColors.textMuted, fontSize: 10)),
 Text('8 GB', style: TextStyle(color: AjplColors.textMuted, fontSize: 10)),
 ],
 ),
 ],
 ),
 ),
 const Divider(height: 1, color: AjplColors.divider, indent: 14, endIndent: 14),
 SettingRow(
 label: '自动设置',
 value: '按物理内存推荐',
 valueColor: AjplColors.amethystBright,
 onTap: () => _autoTune(context),
 ),
 const Divider(height: 1, color: AjplColors.divider, indent: 14, endIndent: 14),
 SettingRow(
 label: '额外参数',
 value: settings.extraJvmArgs.isEmpty ? '默认' : settings.extraJvmArgs,
 onTap: () => _showTextInput(
 context,
 title: '额外 JVM 参数',
 initial: settings.extraJvmArgs,
 onConfirm: settings.setExtraJvmArgs,
 ),
 ),
 ],
 );
 }

 /// 按物理内存给出一套推荐值（对齐 PCL2 的「自动设置」）
 Future<void> _autoTune(BuildContext context) async {
 final totalMb = await _physicalMemoryMb();
 final raw = (totalMb * 0.5).round();
 final capped = raw > totalMb - 2048 ? totalMb - 2048 : raw;
 final maxMb = ((capped / 512).round() * 512).clamp(1024, 16384);
 final initMb = ((maxMb / 4) / 256).round() * 256;
 final initFinal = initMb.clamp(512, maxMb);
 settings.setMaxMemory(maxMb);
 settings.setInitialMemory(initFinal);
 if (!context.mounted) return;
 ScaffoldMessenger.of(context).showSnackBar(
 SnackBar(
 content: Text('已自动设置：最大 $maxMb MB / 初始 '
 '$initFinal MB（物理内存 $totalMb MB）'),
 backgroundColor: AjplColors.amethystDeep,
 ),
 );
 }

 Future<int> _physicalMemoryMb() async {
 if (!Platform.isWindows) {
 final total = _procMemMb('MemTotal');
 if (total != null) return total;
 }
 try {
 final r = await Process.run(
 'powershell',
 ['-NoProfile', '-Command', '(Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory'],
 runInShell: true,
 );
 final bytes = int.tryParse((r.stdout as String).trim());
 if (bytes != null && bytes > 0) return bytes ~/ (1024 * 1024);
 } catch (_) {}
 try {
 final r = await Process.run(
 'wmic',
 ['OS', 'get', 'TotalVisibleMemorySize', '/value'],
 runInShell: true,
 );
 final m = RegExp(r'TotalVisibleMemorySize=(\d+)')
 .firstMatch((r.stdout as String?) ?? '');
 if (m != null) return int.parse(m.group(1)!) ~/ 1024;
 } catch (_) {}
 return 8192;
 }
}

class _MemoryMonitor extends StatefulWidget {
 const _MemoryMonitor();

 @override
 State<_MemoryMonitor> createState() => _MemoryMonitorState();
}

class _MemoryMonitorState extends State<_MemoryMonitor> {
 int _totalPhysMb = 0;
 int _freePhysMb = 0;
 int _launcherMb = 0;
 bool _loading = true;
 String _error = '';
 Timer? _timer;

 @override
 void initState() {
 super.initState();
 _refresh();
 _timer = Timer.periodic(const Duration(seconds: 3), (_) => _refresh());
 }

 @override
 void dispose() {
 _timer?.cancel();
 super.dispose();
 }

 Future<void> _refresh() async {
 if (!Platform.isWindows) {
 final total = _procMemMb('MemTotal');
 final avail = _procMemMb('MemAvailable') ?? _procMemMb('MemFree');
 if (total != null) {
 setState(() {
 _totalPhysMb = total;
 _freePhysMb = avail ?? 0;
 _loading = false;
 _error = '';
 });
 }
 try {
 final info = ProcessInfo.currentRss;
 setState(() => _launcherMb = info ~/ (1024 * 1024));
 } catch (_) {}
 return;
 }
 try {
 final result = await Process.run(
 'wmic',
 ['OS', 'get', 'TotalVisibleMemorySize,FreePhysicalMemory', '/value'],
 runInShell: true,
 );
 final out = (result.stdout as String?) ?? '';
 final totalMatch = RegExp(r'TotalVisibleMemorySize=(\d+)').firstMatch(out);
 final freeMatch = RegExp(r'FreePhysicalMemory=(\d+)').firstMatch(out);
 if (totalMatch != null && freeMatch != null) {
 setState(() {
 _totalPhysMb = (int.tryParse(totalMatch.group(1)!) ?? 0) ~/ 1024;
 _freePhysMb = (int.tryParse(freeMatch.group(1)!) ?? 0) ~/ 1024;
 _loading = false;
 _error = '';
 });
 } else {
 setState(() {
 _error = '无法解析系统内存';
 _loading = false;
 });
 }
 } catch (e) {
 setState(() {
 _error = '内存检测失败: $e';
 _loading = false;
 });
 }
 try {
 final info = ProcessInfo.currentRss;
 setState(() => _launcherMb = info ~/ (1024 * 1024));
 } catch (_) {}
 }

 @override
 Widget build(BuildContext context) {
 final settings = context.watch<LauncherSettings>();
 final gameAllocMb = settings.maxMemoryMb;

 return SettingGroupCard(
 title: '内存查看',
 icon: Icons.bar_chart_rounded,
 children: [
 if (_loading)
 const Padding(
 padding: EdgeInsets.all(16),
 child: Center(child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))),
 )
 else if (_error.isNotEmpty)
 Padding(
 padding: const EdgeInsets.all(12),
 child: Text(_error, style: const TextStyle(color: AjplColors.statusError, fontSize: 12)),
 )
 else ...[
 _buildBar(gameAllocMb),
 const SizedBox(height: 10),
 _buildStats(gameAllocMb),
 const SizedBox(height: 8),
 _buildLegend(),
 ],
 ],
 );
 }

 Widget _buildBar(int gameAllocMb) {
 final total = _totalPhysMb;
 if (total <= 0) return const SizedBox.shrink();
 final used = total - _freePhysMb;
 final launcher = _launcherMb;
 final game = gameAllocMb.clamp(0, _freePhysMb);
 final free = (total - used).clamp(0, total);
 final sysUsed = (used - launcher).clamp(0, total);
 final trulyFree = (total - sysUsed - launcher - game).clamp(0, total);

 final w = sysUsed / total;
 final l = launcher / total;
 final g = game / total;
 final f = trulyFree / total;

 return Column(
 crossAxisAlignment: CrossAxisAlignment.start,
 children: [
 ClipRRect(
 borderRadius: BorderRadius.circular(8),
 child: SizedBox(
 height: 14,
 child: Row(
 children: [
 if (w > 0) Expanded(flex: (w * 1000).round(), child: Container(color: const Color(0xFF7B2CBF))),
 if (l > 0) Expanded(flex: (l * 1000).round(), child: Container(color: const Color(0xFF3A5BA0))),
 if (g > 0) Expanded(flex: (g * 1000).round(), child: Container(color: const Color(0xFF7FB3FF))),
 if (f > 0) Expanded(flex: (f * 1000).round(), child: Container(color: AjplColors.bgSurface)),
 ],
 ),
 ),
 ),
 const SizedBox(height: 6),
 Text('总计 ${_fmt(total)} GB',
 style: const TextStyle(color: AjplColors.textMuted, fontSize: 10, fontWeight: FontWeight.w600)),
 ],
 );
 }

 Widget _buildStats(int gameAllocMb) {
 return Wrap(
 spacing: 10,
 runSpacing: 4,
 children: [
 _chip('系统已用', const Color(0xFF7B2CBF), _fmt(_totalPhysMb - _freePhysMb)),
 _chip('启动器', const Color(0xFF3A5BA0), '${_launcherMb} MB'),
 _chip('游戏分配', const Color(0xFF7FB3FF), '${gameAllocMb} MB'),
 _chip('空余', AjplColors.textMuted, _fmt(_freePhysMb)),
 ],
 );
 }

 Widget _chip(String label, Color color, String value) {
 return Container(
 padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
 decoration: BoxDecoration(
 color: AjplColors.bgSurface,
 borderRadius: BorderRadius.circular(6),
 border: Border.all(color: AjplColors.border),
 ),
 child: Row(
 mainAxisSize: MainAxisSize.min,
 children: [
 Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
 const SizedBox(width: 6),
 Text(label, style: const TextStyle(color: AjplColors.textSecondary, fontSize: 10)),
 const SizedBox(width: 4),
 Text(value, style: const TextStyle(color: AjplColors.textPrimary, fontSize: 10, fontWeight: FontWeight.w700)),
 ],
 ),
 );
 }

 Widget _buildLegend() {
 return Column(
 crossAxisAlignment: CrossAxisAlignment.start,
 children: [
 _legendItem(const Color(0xFF7B2CBF), '紫色', '系统已用内存'),
 _legendItem(const Color(0xFF3A5BA0), '深蓝', '启动器占用'),
 _legendItem(const Color(0xFF7FB3FF), '淡蓝', '为游戏分配'),
 _legendItem(AjplColors.textMuted, '灰色', '空余内存'),
 ],
 );
 }

 Widget _legendItem(Color color, String name, String desc) {
 return Padding(
 padding: const EdgeInsets.symmetric(vertical: 1),
 child: Row(
 children: [
 Container(width: 14, height: 8, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2))),
 const SizedBox(width: 8),
 Text(name, style: const TextStyle(color: AjplColors.textSecondary, fontSize: 11, fontWeight: FontWeight.w600)),
 const SizedBox(width: 6),
 Text(desc, style: const TextStyle(color: AjplColors.textMuted, fontSize: 11)),
 ],
 ),
 );
 }

 String _fmt(int mb) {
 if (mb >= 1024) return '${(mb / 1024).toStringAsFixed(1)}';
 return '$mb';
 }
}

class _DownloadGroup extends StatelessWidget {
 const _DownloadGroup({required this.settings});
 final LauncherSettings settings;

 @override
 Widget build(BuildContext context) {
 return SettingGroupCard(
 title: '下载设置',
 icon: Icons.cloud_download_rounded,
 children: [
 SettingRow(
 label: '并行下载',
 value: '${settings.parallelDownloads}',
 onTap: () => _showSliderPicker(
 context, title: '并行下载', current: settings.parallelDownloads,
 min: 1, max: 32, step: 1, onConfirm: settings.setParallelDownloads,
 ),
 ),
 const Divider(height: 1, color: AjplColors.divider, indent: 14, endIndent: 14),
 SettingToggleRow(
 label: '校验 MD5',
 value: settings.verifyMd5,
 onChanged: settings.setVerifyMd5,
 icon: Icons.verified_rounded,
 ),
 ],
 );
 }
}

class _ResourceGroup extends StatelessWidget {
 const _ResourceGroup({required this.settings});
 final LauncherSettings settings;

 @override
 Widget build(BuildContext context) {
 return SettingGroupCard(
 title: '资源设置',
 icon: Icons.extension_rounded,
 children: [
 SettingRow(
 label: '来源',
 value: settings.resourceSource,
 valueColor: AjplColors.textMuted,
 onTap: () => _showChoicePicker(
 context,
 title: '资源来源',
 current: settings.resourceSource,
 options: const <String>['尽量使用官方源', '优先镜像源', '仅镜像源'],
 onConfirm: settings.setResourceSource,
 ),
 ),
 const Divider(height: 1, color: AjplColors.divider, indent: 14, endIndent: 14),
 SettingRow(
 label: '文件名格式',
 value: settings.fileNameFormat,
 valueColor: AjplColors.textMuted,
 onTap: () => _showChoicePicker(
 context,
 title: '文件名格式',
 current: settings.fileNameFormat,
 options: const <String>['原文件名', '[项目名] 原文件名', '[项目名-版本] 原文件名'],
 onConfirm: settings.setFileNameFormat,
 ),
 ),
 const Divider(height: 1, color: AjplColors.divider, indent: 14, endIndent: 14),
 SettingRow(
 label: 'Mod 管理样式',
 value: settings.modManageStyle,
 valueColor: AjplColors.textMuted,
 onTap: () => _showChoicePicker(
 context,
 title: 'Mod 管理样式',
 current: settings.modManageStyle,
 options: const <String>['标题显示项目名，详情显示文件名', '仅显示项目名', '仅显示文件名'],
 onConfirm: settings.setModManageStyle,
 ),
 ),
 ],
 );
 }
}

/// 更新检查设置：测试版开关 + 手动检查。
class _UpdateGroup extends StatefulWidget {
  const _UpdateGroup();

  @override
  State<_UpdateGroup> createState() => _UpdateGroupState();
}

class _UpdateGroupState extends State<_UpdateGroup> {
  final UpdateService _service = UpdateService();

  bool _betaEnabled = false;
  bool _checking = false;
  String _localVersion = '';

  @override
  void initState() {
    super.initState();
    _loadState();
  }

  @override
  void dispose() {
    _service.dispose();
    super.dispose();
  }

  Future<void> _loadState() async {
    final beta = await _service.isBetaEnabled();
    final version = await _service.localVersion();
    if (!mounted) return;
    setState(() {
      _betaEnabled = beta;
      _localVersion = version;
    });
  }

  Future<void> _toggleBeta(bool value) async {
    setState(() => _betaEnabled = value);
    await _service.setBetaEnabled(value);
  }

  Future<void> _checkManually() async {
    if (_checking) return;
    setState(() => _checking = true);

    try {
      final release = await _service.checkForUpdate();
      if (!mounted) return;

      if (release == null) {
        final version = _localVersion.isEmpty ? '未知' : 'v$_localVersion';
        await showUpdateMessageDialog(
          context,
          title: '已是最新版本',
          message: '当前版本 $version，没有发现可用的更新。',
          icon: Icons.verified_rounded,
          color: AjplColors.statusOk,
        );
      } else {
        await showUpdateDialog(context, release);
      }
    } on UpdateCheckException catch (e) {
      if (!mounted) return;
      await showUpdateMessageDialog(
        context,
        title: '检查更新失败',
        message: e.message,
        icon: Icons.wifi_off_rounded,
        color: AjplColors.statusError,
      );
    } catch (e) {
      if (!mounted) return;
      await showUpdateMessageDialog(
        context,
        title: '检查更新失败',
        message: '$e',
        icon: Icons.wifi_off_rounded,
        color: AjplColors.statusError,
      );
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SettingGroupCard(
      title: '更新',
      icon: Icons.system_update_rounded,
      children: [
        SettingToggleRow(
          label: '接收测试版更新',
          icon: Icons.science_rounded,
          subtitle: '开启后会检测 -beta 预发布版本',
          value: _betaEnabled,
          onChanged: _toggleBeta,
        ),
        const Divider(height: 1, color: AjplColors.divider, indent: 14, endIndent: 14),
        SettingRow(
          label: '手动检查更新',
          icon: Icons.refresh_rounded,
          value: _checking
              ? '检查中…'
              : (_localVersion.isEmpty ? '—' : 'v$_localVersion'),
          valueColor:
              _checking ? AjplColors.amethystBright : AjplColors.textMuted,
          onTap: _checking ? null : _checkManually,
        ),
      ],
    );
  }
}

class _DangerZoneTile extends StatelessWidget {
  const _DangerZoneTile();
 @override
 Widget build(BuildContext context) {
 return Container(
 decoration: BoxDecoration(
 color: AjplColors.statusError.withOpacity(0.06),
 borderRadius: BorderRadius.circular(14),
 border: Border.all(color: AjplColors.statusError.withOpacity(0.3)),
 ),
 child: ListTile(
 leading: const Icon(Icons.warning_amber_rounded, color: AjplColors.statusError),
 title: const Text('清除启动器数据', style: TextStyle(color: AjplColors.statusError, fontSize: 13, fontWeight: FontWeight.w600)),
 subtitle: const Text('清空实例 / 设置', style: TextStyle(color: AjplColors.textMuted, fontSize: 11)),
 onTap: () => _showClearConfirm(context),
 ),
 );
 }

 Future<void> _showClearConfirm(BuildContext context) async {
 final ok = await showDialog<bool>(
 context: context,
 builder: (_) => AlertDialog(
 backgroundColor: AjplColors.bgSurface,
 title: const Text('确认清除全部数据?', style: TextStyle(color: AjplColors.textPrimary, fontSize: 16)),
 content: const Text('该操作不可恢复, 将清除实例、日志、设置等本地数据',
 style: TextStyle(color: AjplColors.textSecondary, fontSize: 12)),
 actions: [
 TextButton(onPressed: () => Navigator.pop(_, false), child: const Text('取消')),
 TextButton(
 onPressed: () => Navigator.pop(_, true),
 child: const Text('清除', style: TextStyle(color: AjplColors.statusError)),
 ),
 ],
 ),
 );
 if (ok != true || !context.mounted) return;
 final log = context.read<LogStore>();
 log.clear();
 if (context.mounted) {
 ScaffoldMessenger.of(context).showSnackBar(
 const SnackBar(
 content: Text('已清除全部本地数据'),
 backgroundColor: AjplColors.amethystDeep,
 ),
 );
 }
 }
}

void _showSliderPicker(
 BuildContext context, {
 required String title,
 required int current,
 required int min,
 required int max,
 required int step,
 required ValueChanged<int> onConfirm,
}) {
 var value = current.toDouble();
 showModalBottomSheet<void>(
 context: context,
 backgroundColor: AjplColors.bgSurface,
 isScrollControlled: true,
 shape: const RoundedRectangleBorder(
 borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
 ),
 builder: (ctx) {
 return StatefulBuilder(
 builder: (ctx, setState) => SafeArea(
 child: Padding(
 padding: EdgeInsets.fromLTRB(20, 16, 20, MediaQuery.of(ctx).viewInsets.bottom),
 child: Column(
 mainAxisSize: MainAxisSize.min,
 children: [
 Text(title, style: const TextStyle(color: AjplColors.textPrimary, fontSize: 14, fontWeight: FontWeight.w700)),
 const SizedBox(height: 8),
 Text(
 '${value.round()}',
 style: const TextStyle(color: AjplColors.amethystBright, fontSize: 26, fontWeight: FontWeight.w800, fontFamily: AjplTheme.brandFamily),
 ),
 Slider(
 value: value,
 min: min.toDouble(),
 max: max.toDouble(),
 divisions: ((max - min) ~/ step).clamp(1, 1000),
 activeColor: AjplColors.amethyst,
 onChanged: (v) => setState(() => value = v),
 onChangeEnd: (_) {},
 ),
 Row(
 mainAxisAlignment: MainAxisAlignment.spaceBetween,
 children: [
 Text('$min', style: const TextStyle(color: AjplColors.textMuted, fontSize: 10)),
 Text('$max', style: const TextStyle(color: AjplColors.textMuted, fontSize: 10)),
 ],
 ),
 const SizedBox(height: 12),
 Row(
 children: [
 Expanded(
 child: TextButton(
 onPressed: () => Navigator.pop(ctx),
 child: const Text('取消', style: TextStyle(color: AjplColors.textSecondary)),
 ),
 ),
 const SizedBox(width: 12),
 Expanded(
 child: ElevatedButton(
 style: ElevatedButton.styleFrom(
 backgroundColor: AjplColors.amethyst,
 foregroundColor: Colors.white,
 ),
 onPressed: () { Navigator.pop(ctx); onConfirm(value.round()); },
 child: const Text('确认'),
 ),
 ),
 ],
 ),
 const SizedBox(height: 8),
 ],
 ),
 ),
 ),
 );
 },
 );
}

void _showTextInput(
 BuildContext context, {
 required String title,
 required String initial,
 required ValueChanged<String> onConfirm,
}) {
 final ctl = TextEditingController(text: initial);
 showDialog<void>(
 context: context,
 builder: (_) => AlertDialog(
 backgroundColor: AjplColors.bgSurface,
 title: Text(title, style: const TextStyle(color: AjplColors.textPrimary, fontSize: 14)),
 content: TextField(
 controller: ctl,
 style: const TextStyle(color: AjplColors.textPrimary, fontSize: 13),
 decoration: InputDecoration(
 filled: true,
 fillColor: AjplColors.bgVoid,
 enabledBorder: OutlineInputBorder(
 borderRadius: BorderRadius.circular(10),
 borderSide: const BorderSide(color: AjplColors.border),
 ),
 focusedBorder: OutlineInputBorder(
 borderRadius: BorderRadius.circular(10),
 borderSide: const BorderSide(color: AjplColors.amethyst),
 ),
 ),
 maxLines: 2,
 ),
 actions: [
 TextButton(onPressed: () => Navigator.pop(_), child: const Text('取消')),
 TextButton(
 onPressed: () { Navigator.pop(_); onConfirm(ctl.text.trim()); },
 child: const Text('保存', style: TextStyle(color: AjplColors.amethystBright)),
 ),
 ],
 ),
 );
}

void _showChoicePicker(
 BuildContext context, {
 required String title,
 required String current,
 required List<String> options,
 required ValueChanged<String> onConfirm,
}) {
 showModalBottomSheet<void>(
 context: context,
 backgroundColor: AjplColors.bgSurface,
 shape: const RoundedRectangleBorder(
 borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
 ),
 builder: (ctx) => SafeArea(
 child: Padding(
 padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
 child: Column(
 mainAxisSize: MainAxisSize.min,
 crossAxisAlignment: CrossAxisAlignment.stretch,
 children: [
 Text(title,
 style: const TextStyle(
 color: AjplColors.textPrimary, fontSize: 14, fontWeight: FontWeight.w700)),
 const SizedBox(height: 6),
 for (final opt in options)
 Material(
 color: opt == current
 ? AjplColors.amethyst.withOpacity(0.12)
 : Colors.transparent,
 borderRadius: BorderRadius.circular(10),
 child: InkWell(
 borderRadius: BorderRadius.circular(10),
 onTap: () {
 Navigator.pop(ctx);
 onConfirm(opt);
 },
 child: Padding(
 padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
 child: Row(
 children: [
 Expanded(
 child: Text(opt,
 style: TextStyle(
 color: opt == current
 ? AjplColors.amethystBright
 : AjplColors.textSecondary,
 fontSize: 12.5)),
 ),
 if (opt == current)
 const Icon(Icons.check_rounded,
 size: 16, color: AjplColors.amethystBright),
 ],
 ),
 ),
 ),
 ),
 const SizedBox(height: 6),
 TextButton(
 onPressed: () => Navigator.pop(ctx),
 child: const Text('取消', style: TextStyle(color: AjplColors.textMuted)),
 ),
 ],
 ),
 ),
 ),
 );
}

int? _procMemMb(String key) {
 try {
 final lines = File('/proc/meminfo').readAsLinesSync();
 for (final line in lines) {
 if (!line.startsWith(key)) continue;
 final m = RegExp(r'(\d+)').firstMatch(line);
 if (m != null) return int.parse(m.group(1)!) ~/ 1024;
 }
 } catch (_) {}
 return null;
}
