import 'dart:io';

import 'package:flutter/material.dart';

import '../../core/ajpl_colors.dart';
import '../../core/ajpl_theme.dart';
import '../../data/services/crash_guard.dart';

class CrashReportDialog extends StatelessWidget {
 const CrashReportDialog({super.key, required this.report});
 final CrashReport report;

 @override
 Widget build(BuildContext context) {
 final a = report.analysis;

 return Dialog(
 backgroundColor: AjplColors.bgSurface,
 shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
 child: Padding(
 padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
 child: Column(
 mainAxisSize: MainAxisSize.min,
 crossAxisAlignment: CrossAxisAlignment.start,
 children: [
 Row(
 children: [
 Container(
 width: 40, height: 40,
 decoration: BoxDecoration(
 color: AjplColors.statusError.withOpacity(0.15),
 shape: BoxShape.circle,
 ),
 child: const Icon(Icons.bug_report_rounded, color: AjplColors.statusError, size: 24),
 ),
 const SizedBox(width: 12),
 Expanded(
 child: Column(
 crossAxisAlignment: CrossAxisAlignment.start,
 children: [
 const Text('启动器未正常退出',
 style: TextStyle(color: AjplColors.textPrimary, fontSize: 16, fontWeight: FontWeight.w800)),
 Text(_formatTime(report.crashTime),
 style: const TextStyle(color: AjplColors.textMuted, fontSize: 11)),
 ],
 ),
 ),
 ],
 ),
 const SizedBox(height: 14),
 if (a != null) ...[
 _buildSummary(a),
 const SizedBox(height: 10),
 _buildLogPreview(a),
 ] else ...[
 const Text('未找到上次日志',
 style: TextStyle(color: AjplColors.textMuted, fontSize: 12)),
 ],
 const SizedBox(height: 14),
 Row(
 mainAxisAlignment: MainAxisAlignment.end,
 children: [
 if (report.logFile != null)
 TextButton.icon(
 onPressed: _openLogFile,
 icon: const Icon(Icons.folder_open_rounded, size: 16),
 label: const Text('打开日志文件'),
 style: TextButton.styleFrom(foregroundColor: AjplColors.textSecondary),
 ),
 const SizedBox(width: 8),
 ElevatedButton(
 style: ElevatedButton.styleFrom(
 backgroundColor: AjplColors.amethyst,
 foregroundColor: Colors.white,
 padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
 ),
 onPressed: () => Navigator.of(context).pop(),
 child: const Text('知道了', style: TextStyle(fontWeight: FontWeight.w700)),
 ),
 ],
 ),
 ],
 ),
 ),
 );
 }

 Widget _buildSummary(LogAnalysis a) {
 return Container(
 padding: const EdgeInsets.all(10),
 decoration: BoxDecoration(
 color: AjplColors.amethyst.withOpacity(0.08),
 borderRadius: BorderRadius.circular(10),
 border: Border.all(color: AjplColors.amethyst.withOpacity(0.25)),
 ),
 child: Column(
 crossAxisAlignment: CrossAxisAlignment.start,
 children: [
 Row(
 children: [
 const Icon(Icons.auto_awesome_rounded, size: 14, color: AjplColors.amethystBright),
 const SizedBox(width: 6),
 const Text('自动分析摘要',
 style: TextStyle(color: AjplColors.amethystBright, fontSize: 11, fontWeight: FontWeight.w700)),
 const Spacer(),
 Text('${a.errors.length} 条异常行',
 style: const TextStyle(color: AjplColors.textMuted, fontSize: 10)),
 ],
 ),
 const SizedBox(height: 6),
 Text(a.exceptionSummary,
 style: const TextStyle(color: AjplColors.textPrimary, fontSize: 12, height: 1.4)),
 ],
 ),
 );
 }

 Widget _buildLogPreview(LogAnalysis a) {
 return Container(
 constraints: const BoxConstraints(maxHeight: 220),
 decoration: BoxDecoration(
 color: AjplColors.bgVoid,
 borderRadius: BorderRadius.circular(10),
 border: Border.all(color: AjplColors.border),
 ),
 child: ListView.separated(
 padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
 itemCount: a.tail.length,
 separatorBuilder: (_, __) => const SizedBox(height: 1),
 itemBuilder: (_, i) {
 final line = a.tail[i];
 final isError = _isErrorLine(line);
 return Text(
 line,
 style: TextStyle(
 color: isError ? AjplColors.statusError : AjplColors.textSecondary,
 fontSize: 10,
 fontFamily: 'Consolas, monospace',
 height: 1.35,
 ),
 maxLines: 1,
 overflow: TextOverflow.ellipsis,
 );
 },
 ),
 );
 }

 bool _isErrorLine(String line) {
 const patterns = ['exception', 'error', 'fatal', 'crash', 'panic', 'LWJGL.*Failed', "Can't load", 'Exit code', 'java.lang.'];
 final lower = line.toLowerCase();
 for (final p in patterns) {
 if (lower.contains(p.toLowerCase().replaceAll('.*', ''))) return true;
 }
 return false;
 }

 String _formatTime(DateTime? t) {
 if (t == null) return '未知时间';
 final y = t.year;
 final m = t.month.toString().padLeft(2, '0');
 final d = t.day.toString().padLeft(2, '0');
 final h = t.hour.toString().padLeft(2, '0');
 final mi = t.minute.toString().padLeft(2, '0');
 final diff = DateTime.now().difference(t);
 String rel;
 if (diff.inMinutes < 1) rel = '刚刚';
 else if (diff.inMinutes < 60) rel = '${diff.inMinutes} 分钟前';
 else if (diff.inHours < 24) rel = '${diff.inHours} 小时前';
 else rel = '${diff.inDays} 天前';
 return '$y-$m-$d $h:$mi · $rel';
 }

 Future<void> _openLogFile() async {
 final f = report.logFile;
 if (f == null) return;
 try {
 await Process.run('explorer.exe', ['/select,', f.path.replaceAll('/', '\\')], runInShell: true);
 } catch (_) {}
 }
}
