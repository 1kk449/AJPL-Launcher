import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/ajpl_colors.dart';
import '../data/services/account_store.dart';
import '../data/services/crash_guard.dart';
import '../data/services/instance_store.dart';
import '../data/services/settings_store.dart';
import '../data/services/shell_tabs.dart';
import '../data/services/update_service.dart';
import 'dialogs/crash_report_dialog.dart';
import 'dialogs/update_dialog.dart';
import 'pages/download_page.dart';
import 'pages/home_page.dart';
import 'pages/library_page.dart';
import 'pages/log_page.dart';
import 'pages/settings_page.dart';
import 'widgets/ajpl_bottom_nav.dart';
import 'widgets/ajpl_drawer.dart';
class AjplAppShell extends StatefulWidget {
 const AjplAppShell({super.key, this.lastCrashReport});
 final CrashReport? lastCrashReport;

 @override
 State<AjplAppShell> createState() => _AjplAppShellState();
}

class _AjplAppShellState extends State<AjplAppShell> {
 String? _scannedDir;
 bool _crashDialogShown = false;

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
 _checkUpdateSilently();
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
 backgroundColor: AjplColors.bgDeep,
 drawer: const AjplDrawer(),
 drawerEnableOpenDragGesture: true,
 body: IndexedStack(
 index: tabs.index,
 children: _pages,
 ),
 bottomNavigationBar: AjplBottomNav(
 currentIndex: tabs.index,
 onTap: tabs.go,
 ),
 );
 }

 String _resolveDir(LauncherSettings settings) {
 final dir = settings.gameDirectory.trim();
 if (dir.isEmpty || dir.contains('默认')) {
 return '${Platform.environment['APPDATA']}\\.minecraft';
 }
 return dir;
 }
}
