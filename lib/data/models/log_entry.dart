import 'package:flutter/material.dart';
enum LogLevel { info, warn, error, debug, game }

extension LogLevelX on LogLevel {
 String get tag => switch (this) {
 LogLevel.info => 'INFO',
 LogLevel.warn => 'WARN',
 LogLevel.error => 'ERROR',
 LogLevel.debug => 'DEBUG',
 LogLevel.game => 'GAME',
 };

 Color get color => switch (this) {
 LogLevel.info => const Color(0xFF7FB3FF),
 LogLevel.warn => const Color(0xFFFFB668),
 LogLevel.error => const Color(0xFFFF6B8A),
 LogLevel.debug => const Color(0xFFA99FC0),
 LogLevel.game => const Color(0xFFB5E8C8),
 };
}
@immutable
class LogEntry {
 final DateTime timestamp;
 final LogLevel level;
 final String message;

 const LogEntry({
 required this.timestamp,
 required this.level,
 required this.message,
 });

 String toFormattedLine() {
 final h = timestamp.hour.toString().padLeft(2, '0');
 final m = timestamp.minute.toString().padLeft(2, '0');
 final s = timestamp.second.toString().padLeft(2, '0');
 return '[$h:$m:$s] [${level.tag}] $message';
 }

 @override
 String toString() => toFormattedLine();
}
