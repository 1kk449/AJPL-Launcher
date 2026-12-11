import 'dart:ffi';
import 'dart:io';

import '../../core/ajpl_paths.dart';

typedef _CtrlHandler = Int32 Function(Int32 ctrlType);
typedef _CtrlHandlerDart = int Function(int ctrlType);
class CrashGuard {
 CrashGuard._();
 static final CrashGuard instance = CrashGuard._();

 late final File _flagFile = File('${AjplPaths.logDir.path}/.crash_flag');

 void markRunning() {
 try {
 AjplPaths.ensureLogDir();
 _flagFile.writeAsStringSync(DateTime.now().toIso8601String());
 } catch (_) {}
 }

 void markExited() {
 try {
 if (_flagFile.existsSync()) _flagFile.deleteSync();
 } catch (_) {}
 }
 void installWindowsCtrlHandler() {
 if (!Platform.isWindows) return;
 try {
 final kernel32 = DynamicLibrary.open('kernel32.dll');
 final setHandler = kernel32.lookupFunction<
 Bool Function(Pointer<NativeFunction<_CtrlHandler>>, Bool),
 bool Function(Pointer<NativeFunction<_CtrlHandler>>, bool)>('SetConsoleCtrlHandler');
 final handlerPtr = Pointer.fromFunction<_CtrlHandler>(_consoleCtrlHandler, 0);
 setHandler(handlerPtr, true);
 } catch (_) {
 }
 }

 static int _consoleCtrlHandler(int ctrlType) {
 if (ctrlType == 2 || ctrlType == 5 || ctrlType == 6) {
 try {
 final flag = File('${AjplPaths.logDir.path}/.crash_flag');
 if (flag.existsSync()) flag.deleteSync();
 } catch (_) {}
 }
 return 1; // TRUE: 告诉 Windows 我们处理了
 }
 CrashReport? checkLastCrash() {
 if (!_flagFile.existsSync()) return null;

 DateTime? crashTime;
 try {
 final content = _flagFile.readAsStringSync().trim();
 crashTime = DateTime.tryParse(content);
 } catch (_) {}

 try { _flagFile.deleteSync(); } catch (_) {}

 final sessionLog = _findLatestSessionLog();
 final analysis = sessionLog != null ? _analyzeLog(sessionLog) : null;

 return CrashReport(
 crashTime: crashTime,
 logFile: sessionLog,
 analysis: analysis,
 );
 }
 File? _findLatestSessionLog() {
 try {
 if (!AjplPaths.logDir.existsSync()) return null;
 final files = AjplPaths.logDir
 .listSync()
 .whereType<File>()
 .where((f) {
 final n = f.path.split('\\').last;
 return n.startsWith('ajpl_session_') && n.endsWith('.log');
 }).toList();
 if (files.isEmpty) return null;
 files.sort((a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()));
 return files.first;
 } catch (_) {
 return null;
 }
 }

 LogAnalysis _analyzeLog(File logFile) {
 const tailLines = 80;
 List<String> lines;
 try {
 lines = logFile.readAsLinesSync();
 } catch (_) {
 return LogAnalysis(tail: const [], errors: const [], exceptionSummary: '无法读取会话日志');
 }
 if (lines.isEmpty) {
 return LogAnalysis(tail: const [], errors: const [], exceptionSummary: '会话日志为空 (进程刚启动就崩了)');
 }

 final tail = lines.length > tailLines ? lines.sublist(lines.length - tailLines) : lines;

 final errorPatterns = [
 RegExp(r'\b(exception|error|fatal|crash|panic|uncaught|typeerror|stackoverflow)\b', caseSensitive: false),
 RegExp(r'LWJGL.*Failed', caseSensitive: false),
 RegExp(r"Can't load.*dll", caseSensitive: false),
 RegExp(r'java\.lang\.', caseSensitive: false),
 RegExp(r'Exit code', caseSensitive: false),
 RegExp(r'\[error\]', caseSensitive: false),
 ];

 final errors = <String>[];
 for (final line in tail) {
 final trimmed = line.trim();
 if (trimmed.isEmpty) continue;
 for (final p in errorPatterns) {
 if (p.hasMatch(trimmed)) {
 errors.add(trimmed);
 break;
 }
 }
 }

 String summary;
 if (errors.isEmpty) {
 summary = '会话末尾未发现异常关键字 — 可能被强杀 / 断电 (无堆栈信息)';
 } else if (errors.length == 1) {
 summary = errors.first;
 } else {
 summary = errors.last;
 }

 return LogAnalysis(tail: tail, errors: errors, exceptionSummary: summary);
 }
}

class CrashReport {
 final DateTime? crashTime;
 final File? logFile;
 final LogAnalysis? analysis;
 const CrashReport({required this.crashTime, required this.logFile, required this.analysis});
}

class LogAnalysis {
 final List<String> tail;
 final List<String> errors;
 final String exceptionSummary;
 const LogAnalysis({
 required this.tail,
 required this.errors,
 required this.exceptionSummary,
 });
}
