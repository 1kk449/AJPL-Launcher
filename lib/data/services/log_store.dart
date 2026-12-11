import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../core/ajpl_paths.dart';
import '../models/log_entry.dart';

/// FIX: 彻底移除 IOSink / flush() 用法。
/// 旧实现每写一行就 sink.flush()，而 Dart 的 IOSink.flush() 会把内部 _isBound
/// 置为 true，只有 Future 完成后才复位；下一次 writeln() 若落在这个窗口内，
/// dart:io 的 _controller getter 会直接抛
/// StateError("StreamSink is bound to a stream")，
/// 且抛点不在 try/catch 内，会把日志调用方（启动流程）整段打断，
/// 表现为「启动失败: Bad state: StreamSink is bound to a stream」并可能闪退。
/// 现在改为内存缓冲 + 定时批量追加写文件，全程不使用任何 StreamSink。
class LogStore extends ChangeNotifier {
  static const int _maxLines = 800;
  static const int _maxPendingLines = 120;
  static const Duration _flushInterval = Duration(milliseconds: 400);

  final List<LogEntry> _entries = <LogEntry>[];
  final List<String> _pending = <String>[];

  File? _sessionFile;
  Timer? _flushTimer;
  bool _disposed = false;

  List<LogEntry> get entries => List.unmodifiable(_entries);
  String? get sessionLogPath => _sessionFile?.path;

  void initSession() {
    try {
      _sessionFile = AjplPaths.makeSessionLogFile();
      _appendLinesSync(<String>[
        '===== AJPL Session Start ${DateTime.now().toIso8601String()} =====',
      ]);
      _flushTimer?.cancel();
      _flushTimer = Timer.periodic(_flushInterval, (_) => _flushPending());
    } catch (_) {
      _sessionFile = null;
    }
  }

  void _appendLinesSync(List<String> lines) {
    final file = _sessionFile;
    if (file == null || lines.isEmpty) return;
    try {
      file.writeAsStringSync(
        '${lines.join('\n')}\n',
        mode: FileMode.append,
        flush: false,
      );
    } catch (_) {
      // 磁盘写入失败绝不能影响业务逻辑
    }
  }

  void _flushPending() {
    if (_pending.isEmpty) return;
    final lines = List<String>.from(_pending);
    _pending.clear();
    _appendLinesSync(lines);
  }

  @override
  void dispose() {
    if (_disposed) {
      super.dispose();
      return;
    }
    _disposed = true;
    try {
      _flushPending();
      _appendLinesSync(<String>[
        '===== AJPL Session End ${DateTime.now().toIso8601String()} =====',
      ]);
    } catch (_) {}
    _flushTimer?.cancel();
    _flushTimer = null;
    _sessionFile = null;
    super.dispose();
  }

  void emit(String message, {LogLevel level = LogLevel.info}) {
    if (_disposed) return;

    final entry = LogEntry(
      timestamp: DateTime.now(),
      level: level,
      message: message,
    );
    _entries.add(entry);
    if (_entries.length > _maxLines) {
      _entries.removeRange(0, _entries.length - _maxLines);
    }

    // FIX: 通知 UI 出错也不能反过来打断调用方
    try {
      notifyListeners();
    } catch (_) {}

    final ts = entry.timestamp;
    final h = ts.hour.toString().padLeft(2, '0');
    final m = ts.minute.toString().padLeft(2, '0');
    final s = ts.second.toString().padLeft(2, '0');
    _pending.add('$h:$m:$s [${entry.level.tag}] ${entry.message}');

    if (_pending.length >= _maxPendingLines) {
      try {
        _flushPending();
      } catch (_) {}
    }
  }

  void info(String msg) => emit(msg, level: LogLevel.info);
  void warn(String msg) => emit(msg, level: LogLevel.warn);
  void error(String msg) => emit(msg, level: LogLevel.error);
  void debug(String msg) => emit(msg, level: LogLevel.debug);
  void game(String msg) => emit(msg, level: LogLevel.game);

  void clear() {
    _entries.clear();
    try {
      notifyListeners();
    } catch (_) {}
  }
}
