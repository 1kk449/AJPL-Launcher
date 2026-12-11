import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/ajpl_colors.dart';
import '../../core/ajpl_paths.dart';
import '../../core/ajpl_theme.dart';
import '../../data/models/log_entry.dart';
import '../../data/services/log_store.dart';
import '../widgets/amethyst_logo.dart';
import '../widgets/primary_button.dart';
class LogPage extends StatefulWidget {
 const LogPage({super.key});

 @override
 State<LogPage> createState() => _LogPageState();
}

class _LogPageState extends State<LogPage> {
 final _scrollCtl = ScrollController();
 bool _autoScroll = true;

 @override
 void dispose() {
 _scrollCtl.dispose();
 super.dispose();
 }

 void _jumpToBottom() {
 WidgetsBinding.instance.addPostFrameCallback((_) {
 if (!_scrollCtl.hasClients) return;
 _scrollCtl.jumpTo(_scrollCtl.position.maxScrollExtent);
 });
 }

 Future<void> _exportLog() async {
 final log = context.read<LogStore>();
 final entries = log.entries;
 if (entries.isEmpty) {
 _showSnack('暂无日志可导出');
 return;
 }

 final buffer = StringBuffer();
 buffer.writeln('===== AJPL 游戏日志导出 =====');
 buffer.writeln('导出时间: ${DateTime.now().toString()}');
 buffer.writeln('日志条数: ${entries.length}');
 buffer.writeln('============================');
 for (final entry in entries) {
 final ts = entry.timestamp;
 final h = ts.hour.toString().padLeft(2, '0');
 final m = ts.minute.toString().padLeft(2, '0');
 final s = ts.second.toString().padLeft(2, '0');
 buffer.writeln('$h:$m:$s [${entry.level.tag}] ${entry.message}');
 }

 try {
 AjplPaths.ensureLogDir();
 final dir = AjplPaths.logDir;

 final now = DateTime.now();
 final stamp =
 '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}_'
 '${now.hour.toString().padLeft(2, '0')}${now.minute.toString().padLeft(2, '0')}${now.second.toString().padLeft(2, '0')}';
 final file = File('${dir.path}\\ajpl_log_$stamp.log');
 file.writeAsStringSync(buffer.toString());
 await Clipboard.setData(ClipboardData(text: file.path));

 _showSnack('日志已导出, 路径已复制到剪贴板\n${file.path}', isError: false);
 } catch (e) {
 _showSnack('导出失败: $e');
 }
 }

 void _showSnack(String message, {bool isError = true}) {
 ScaffoldMessenger.of(context).showSnackBar(
 SnackBar(
 content: Text(message),
 backgroundColor: isError ? AjplColors.amethystDeep : AjplColors.amethyst,
 duration: const Duration(seconds: 4),
 ),
 );
 }

 @override
 Widget build(BuildContext context) {
 final log = context.watch<LogStore>();
 if (_autoScroll) _jumpToBottom();
 final entries = log.entries;

 return Container(
 decoration: AjplTheme.backgroundDecoration(),
 child: SafeArea(
 child: Column(
 crossAxisAlignment: CrossAxisAlignment.start,
 children: [
 Padding(
 padding: const EdgeInsets.fromLTRB(18, 16, 18, 4),
 child: Row(
 children: [
 const AmethystLogo(size: 22),
 const SizedBox(width: 10),
 const Text(
 '游戏日志',
 style: TextStyle(
 color: AjplColors.textPrimary,
 fontSize: 22,
 fontWeight: FontWeight.w800,
 fontFamily: AjplTheme.brandFamily,
 letterSpacing: 1.4,
 ),
 ),
 const Spacer(),
 IconButton(
 tooltip: '自动滚动',
 onPressed: () => setState(() => _autoScroll = !_autoScroll),
 icon: Icon(
 _autoScroll ? Icons.vertical_align_bottom_rounded : Icons.vertical_align_top_rounded,
 color: _autoScroll ? AjplColors.amethystBright : AjplColors.textMuted,
 size: 20,
 ),
 ),
 IconButton(
 tooltip: '清空',
 onPressed: log.clear,
 icon: const Icon(Icons.delete_sweep_rounded, color: AjplColors.lavender, size: 20),
 ),
 ],
 ),
 ),
 const Divider(color: AjplColors.divider, height: 1, indent: 14, endIndent: 14),
 Expanded(
 child: Container(
 margin: const EdgeInsets.fromLTRB(14, 12, 14, 12),
 padding: const EdgeInsets.all(12),
 decoration: BoxDecoration(
 color: AjplColors.bgVoid,
 borderRadius: BorderRadius.circular(14),
 border: Border.all(color: AjplColors.border),
 ),
 child: entries.isEmpty
 ? const Center(
 child: Text(
 '暂无日志, 启动游戏后将在此显示',
 style: TextStyle(color: AjplColors.textMuted, fontSize: 12),
 ),
 )
 : ListView.builder(
 controller: _scrollCtl,
 padding: const EdgeInsets.symmetric(vertical: 4),
 itemCount: entries.length,
 itemBuilder: (_, i) => _LogLine(entry: entries[i]),
 ),
 ),
 ),
 Padding(
 padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
 child: Row(
 children: [
 Expanded(
 child: AjplPrimaryButton(
 label: '导出日志',
 icon: Icons.ios_share_rounded,
 onPressed: _exportLog,
 height: 44,
 fontSize: 13,
 ),
 ),
 ],
 ),
 ),
 ],
 ),
 ),
 );
 }
}

class _LogLine extends StatelessWidget {
 const _LogLine({required this.entry});
 final LogEntry entry;

 @override
 Widget build(BuildContext context) {
 return Padding(
 padding: const EdgeInsets.symmetric(vertical: 2),
 child: RichText(
 text: TextSpan(
 style: const TextStyle(
 fontFamily: 'monospace',
 fontSize: 11,
 height: 1.4,
 ),
 children: [
 TextSpan(
 text: _timeStr(),
 style: const TextStyle(color: AjplColors.textMuted),
 ),
 const TextSpan(text: ' '),
 TextSpan(
 text: '[${entry.level.tag}]',
 style: TextStyle(color: entry.level.color, fontWeight: FontWeight.w700),
 ),
 const TextSpan(text: ' '),
 TextSpan(
 text: entry.message,
 style: TextStyle(
 color: entry.level == LogLevel.error
 ? AjplColors.statusError
 : entry.level == LogLevel.warn
 ? AjplColors.statusWarn
 : AjplColors.textSecondary,
 ),
 ),
 ],
 ),
 ),
 );
 }

 String _timeStr() {
 final h = entry.timestamp.hour.toString().padLeft(2, '0');
 final m = entry.timestamp.minute.toString().padLeft(2, '0');
 final s = entry.timestamp.second.toString().padLeft(2, '0');
 return '$h:$m:$s';
 }
}
