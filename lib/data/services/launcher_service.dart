import 'package:flutter/foundation.dart';

import '../models/account.dart';
import '../models/mc_instance.dart';
import 'settings_store.dart';
import 'log_store.dart';
import 'mc_launcher.dart';
class LauncherService {
 LauncherService(this._log, this._settings);

 final LogStore _log;
 final LauncherSettings _settings;
 McLauncher? _launcher;

 McLauncher get _mc => _launcher ??= McLauncher(_log, _settings);

 Future<LaunchResult> launch(McInstance instance, Account account) async {
 try {
 final proc = await _mc.launch(instance, account);
 final exitCode = await proc.process.exitCode;
 if (exitCode == 0) {
 _log.info('游戏进程已正常退出 (退出码 0)');
 return const LaunchResult(success: true, message: '游戏已退出');
 } else {
 _log.error('游戏进程异常退出 (退出码 $exitCode)');
 return LaunchResult(success: false, message: '游戏崩溃 (退出码 $exitCode)');
 }
 } catch (e) {
 _log.error('启动失败: $e');
 return LaunchResult(success: false, message: '启动失败: $e');
 }
 }
}

@immutable
class LaunchResult {
 final bool success;
 final String message;

 const LaunchResult({required this.success, required this.message});
}
