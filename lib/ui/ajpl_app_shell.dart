import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/ajpl_colors.dart';
import '../data/services/crash_guard.dart';
import '../data/services/download_tabs.dart';
import '../data/services/instance_store.dart';
import '../data/services/settings_store.dart';
import '../data/services/settings_tabs.dart';
import '../data/services/shell_tabs.dart';
import '../data/services/update_service.dart';
import 'dialogs/crash_report_dialog.dart';
import 'dialogs/first_run_dialog.dart';
import 'dialogs/update_dialog.dart';
import 'pages/download_page.dart';
import 'pages/home_page.dart';
import 'pages/library_page.dart';
import 'pages/log_page.dart';
import 'pages/settings_page.dart';
import 'widgets/ajpl_drawer.dart';
import 'widgets/ajpl_side_nav.dart';
class AjplAppShell extends StatefulWidget {
 const AjplAppShell({super.key, this.lastCrashReport});
 final CrashReport? lastCrashReport;

 @override
 State<AjplAppShell> createState() => _AjplAppShellState();
}

class _AjplAppShellState extends State<AjplAppShell> with SingleTickerProviderStateMixin {
 String? _scannedDir;
 bool _crashDialogShown = false;

 /// 用来从右侧导航栏「账户」按钮打开 endDrawer
 final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();

 /// 页面切换过渡：新页淡入 + 轻微上移，IndexedStack 仍然保留各页状态。
 late final AnimationController _pageAnim = AnimationController(
 vsync: this,
 duration: const Duration(milliseconds: 220),
 value: 1,
 );
 late final Animation<double> _pageFade = Tween<double>(begin: 0.15, end: 1).animate(
 CurvedAnimation(parent: _pageAnim, curve: Curves.easeOut),
 );
 late final Animation<Offset> _pageSlide = Tween<Offset>(
 begin: const Offset(0, 0.012),
 end: Offset.zero,
 ).animate(CurvedAnimation(parent: _pageAnim, curve: Curves.easeOutCubic));

 /// 监听 ShellTabs，切换下标时播一次过渡
 ShellTabs? _tabs;

 @override
 void initState() {
 super.initState();
 WidgetsBinding.instance.addPostFrameCallback((_) {
 if (!_crashDialogShown && widget.lastCrashReport != null && mounted) {
 _crashDialogShown = true;
 showDialog<void>(
 context: context,
 barrierDismissible: false,
 builder: (_) => CrashReportDialog(report: widget.lastCrashReport!),
 );
 }
 });
 // 首次使用引导：没有账号且从没弹过 → 欢迎弹窗 → Java 运行时列表。
 // 崩溃提示优先，有崩溃报告时这轮先不弹，等下次启动再说。
 _runStartupTasks();
 }
 
 /// 启动后的串行动作。
 ///
 /// 引导弹窗和「发现新版本」弹窗都要抢焦点，Windows 下两个弹窗同时
 /// 出现会让 flutter_windows 在无障碍树重建时 0xc0000409 崩溃，
 /// 所以这里排队执行：引导收掉之后才检查更新。
 Future<void> _runStartupTasks() async {
 if (widget.lastCrashReport == null) {
 await showFirstRunGuideIfNeeded(context);
 }
 if (!mounted) return;
 _checkUpdateSilently();
 }

 @override
 void didChangeDependencies() {
 super.didChangeDependencies();
 final tabs = context.read<ShellTabs>();
 if (!identical(tabs, _tabs)) {
 _tabs?.removeListener(_onTabChanged);
 _tabs = tabs;
 _tabs!.addListener(_onTabChanged);
 }
 }

 void _onTabChanged() {
 if (!mounted) return;
 _pageAnim.forward(from: 0);
 }

 @override
 void dispose() {
 _tabs?.removeListener(_onTabChanged);
 _pageAnim.dispose();
 super.dispose();
 }

 /// 启动时后台静默检查更新：有新版才弹窗，失败不打扰用户。
 Future<void> _checkUpdateSilently() async {
 // 延后几秒，避免和首屏渲染、崩溃提示抢焦点
 await Future<void>.delayed(const Duration(seconds: 3));
 if (!mounted) return;

 final service = UpdateService();
 try {
 final release = await service.checkForUpdate();
 if (release == null || !mounted) return;
 await showUpdateDialog(context, release);
 } on UpdateCheckException {
 // 静默检查不提示失败
 } catch (_) {
 // 同上
 } finally {
 service.dispose();
 }
 }

 static const _pages = <Widget>[
 HomePage(),
 LibraryPage(),
 DownloadPage(),
 SettingsPage(),
 LogPage(),
 ];

 @override
 Widget build(BuildContext context) {
 final settings = context.watch<LauncherSettings>();
 final tabs = context.watch<ShellTabs>();
 final downloadTabs = context.watch<DownloadTabs>();
 final settingsTabs = context.watch<SettingsTabs>();
 final instanceStore = context.read<InstanceStore>();

 // 目录一改就重扫：不再依赖各个页面自己记得刷新
 final dir = _resolveDir(settings);
 if (settings.isLoaded && dir != _scannedDir) {
 _scannedDir = dir;
 WidgetsBinding.instance.addPostFrameCallback((_) {
 if (mounted) instanceStore.setMcDirAndRefresh(dir);
 });
 }

 return Scaffold(
 key: _scaffoldKey,
 backgroundColor: AjplColors.bgDeep,
 // 导航栏挪到了右边，账号面板也跟着从右侧滑出
 endDrawer: const AjplDrawer(),
 endDrawerEnableOpenDragGesture: true,
 body: Row(
 crossAxisAlignment: CrossAxisAlignment.stretch,
 children: [
 Expanded(
 child: FadeTransition(
 opacity: _pageFade,
 child: SlideTransition(
 position: _pageSlide,
 child: IndexedStack(
 index: tabs.index,
 children: _pages,
 ),
 ),
 ),
 ),
 AjplSideNav(
 currentIndex: tabs.index,
 onTap: tabs.go,
 downloadType: downloadTabs.type,
 onSelectDownloadType: (type) {
 downloadTabs.go(type);
 tabs.go(ShellTabs.download);
 },
 settingsSection: settingsTabs.section,
 onSelectSettingsSection: (section) {
 settingsTabs.go(section);
 tabs.go(ShellTabs.settings);
 },
 onOpenAccount: _openAccountDrawer,
 ),
 ],
 ),
 );
 }

 /// 打开右侧账号面板
 void _openAccountDrawer() {
 _scaffoldKey.currentState?.openEndDrawer();
 }

 String _resolveDir(LauncherSettings settings) {
 final dir = settings.gameDirectory.trim();
 if (dir.isEmpty || dir.contains('默认')) {
 return '${Platform.environment['APPDATA']}\\.minecraft';
 }
 return dir;
 }
}
