import 'dart:io';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'core/ajpl_paths.dart';
import 'core/ajpl_theme.dart';
import 'data/services/account_store.dart';
import 'data/services/crash_guard.dart';
import 'data/services/download_tabs.dart';
import 'data/services/settings_tabs.dart';
import 'data/services/instance_store.dart';
import 'data/services/shell_tabs.dart';
import 'data/services/launcher_service.dart';
import 'data/services/log_store.dart';
import 'data/services/mcmod_service.dart';
import 'data/services/modrinth_service.dart';
import 'data/services/skin_store.dart';
import 'data/services/settings_store.dart';
import 'data/services/vanilla_service.dart';
import 'data/services/version_repair.dart';
import 'data/services/window_service.dart';
import 'ui/ajpl_app_shell.dart';

void main() async {
 WidgetsFlutterBinding.ensureInitialized();

 // FIX: 全局异常兜底。以前任何未捕获异常（例如日志 sink 抛出的
 // StateError）都会直接终止进程，表现为启动器无缘无故自动关闭。
 // 现在只记录到 app_errors.log，不再让进程退出。
 FlutterError.onError = (FlutterErrorDetails details) {
 FlutterError.presentError(details);
 _writeFatal('FlutterError', details.exceptionAsString(), details.stack?.toString() ?? '');
 };
 PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
 _writeFatal('UncaughtAsyncError', error.toString(), stack.toString());
 return true;
 };

 CrashGuard.instance.installWindowsCtrlHandler();
 final crashReport = CrashGuard.instance.checkLastCrash();
 CrashGuard.instance.markRunning();

 runApp(_AjplBootstrap(lastCrashReport: crashReport));
}

void _writeFatal(String kind, String error, String stack) {
 try {
 AjplPaths.ensureLogDir();
 final file = File('${AjplPaths.logDir.path}\\app_errors.log');
 file.writeAsStringSync(
 '${DateTime.now().toIso8601String()} [$kind] $error\n$stack\n',
 mode: FileMode.append,
 flush: false,
 );
 } catch (_) {}
}

class _AjplBootstrap extends StatefulWidget {
 const _AjplBootstrap({this.lastCrashReport});
 final CrashReport? lastCrashReport;

 @override
 State<_AjplBootstrap> createState() => _AjplBootstrapState();
}

class _AjplBootstrapState extends State<_AjplBootstrap> with WidgetsBindingObserver {
 @override
 void initState() {
 super.initState();
 WidgetsBinding.instance.addObserver(this);
 }

 @override
 void dispose() {
 WidgetsBinding.instance.removeObserver(this);
 CrashGuard.instance.markExited();
 super.dispose();
 }
 @override
 void didChangeAppLifecycleState(AppLifecycleState state) {
 switch (state) {
 case AppLifecycleState.paused:
 case AppLifecycleState.inactive:
 CrashGuard.instance.markExited();
 case AppLifecycleState.resumed:
 case AppLifecycleState.detached:
 case AppLifecycleState.hidden:
 break;
 }
 }

 @override
 Widget build(BuildContext context) {
 return MultiProvider(
 providers: [
 ChangeNotifierProvider<AccountStore>(create: (_) => AccountStore()..load()),
 ChangeNotifierProvider<LauncherSettings>(create: (_) {
 final s = LauncherSettings();
 s.load().then((_) {
 if (!Platform.isWindows) return;
 if (s.windowTopmost) WindowService.setTopmost(true);
 });
 return s;
 }),
 ChangeNotifierProvider<InstanceStore>(create: (ctx) => InstanceStore()),
 ChangeNotifierProvider<ShellTabs>(create: (_) => ShellTabs()),
 ChangeNotifierProvider<DownloadTabs>(create: (_) => DownloadTabs()),
ChangeNotifierProvider<SettingsTabs>(create: (_) => SettingsTabs()),
 ChangeNotifierProvider<LogStore>(create: (_) => LogStore()..initSession()),
 ChangeNotifierProvider<SkinStore>(
 create: (ctx) => SkinStore(ctx.read<LogStore>()),
 ),
 Provider<ModrinthService>(
 create: (ctx) => ModrinthService(ctx.read<LogStore>()),
 ),
 Provider<McmodService>(
 create: (ctx) => McmodService(ctx.read<LogStore>()),
 ),
 Provider<VanillaService>(
   create: (ctx) => VanillaService(ctx.read<LogStore>()),
 ),
 Provider<VersionRepair>(
   create: (ctx) => VersionRepair(
     ctx.read<LogStore>(),
     ctx.read<VanillaService>(),
   ),
 ),
 Provider<LauncherService>(
 create: (ctx) => LauncherService(
 ctx.read<LogStore>(),
 ctx.read<LauncherSettings>(),
 ),
 ),
 ],
 child: MaterialApp(
 title: 'AJPL · Amethyst Java Portable Launcher',
 debugShowCheckedModeBanner: false,
 theme: AjplTheme.dark(),
 home: AjplAppShell(lastCrashReport: widget.lastCrashReport),
 ),
 );
 }
}
