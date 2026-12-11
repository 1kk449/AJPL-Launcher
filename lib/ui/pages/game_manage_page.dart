import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/ajpl_colors.dart';
import '../../core/ajpl_theme.dart';
import '../../data/services/instance_store.dart';
import '../../data/services/log_store.dart';
import '../../data/services/settings_store.dart';
import '../widgets/amethyst_logo.dart';
import '../widgets/setting_group_card.dart';
class GameManagePage extends StatefulWidget {
 const GameManagePage({super.key});

 @override
 State<GameManagePage> createState() => _GameManagePageState();
}

class _GameManagePageState extends State<GameManagePage> {
 List<String> _versions = [];
 int _totalSizeMB = 0;
 bool _scanning = false;

 @override
 void initState() {
 super.initState();
 _scanDirectory();
 }

 String get _mcDir {
 final s = context.read<LauncherSettings>();
 final dir = s.gameDirectory.trim();
 if (dir.isEmpty || dir.contains('默认')) {
 return '${Platform.environment['APPDATA']}\\.minecraft';
 }
 return dir;
 }

 Future<void> _scanDirectory() async {
 setState(() => _scanning = true);
 try {
 final dir = Directory(_mcDir);
 if (!dir.existsSync()) {
 setState(() { _versions = []; _totalSizeMB = 0; });
 return;
 }
 final versionsDir = Directory('$_mcDir\\versions');
 final List<String> vers = [];
 if (versionsDir.existsSync()) {
 await for (final entry in versionsDir.list()) {
 if (entry is Directory) {
 final name = entry.path.split('\\').last;
 final jar = File('${entry.path}\\$name.jar');
 final json = File('${entry.path}\\$name.json');
 if (json.existsSync() || jar.existsSync()) {
 vers.add(name);
 }
 }
 }
 }
 int size = 0;
 try {
 await for (final entity in dir.list(recursive: true, followLinks: false)) {
 if (entity is File) {
 size += await entity.length();
 }
 }
 } catch (_) {}

 setState(() {
 _versions = vers..sort();
 _totalSizeMB = (size / 1024 / 1024).round();
 });
 } catch (_) {
 setState(() { _versions = []; _totalSizeMB = 0; });
 } finally {
 setState(() => _scanning = false);
 }
 }

 Future<void> _pickDirectory() async {
 final result = await FilePicker.platform.getDirectoryPath(
 dialogTitle: '选择 .minecraft 游戏目录',
 );
 if (result == null) return;
 final settings = context.read<LauncherSettings>();
 settings.setGameDirectory(result);
 final log = context.read<LogStore>();
 log.info('游戏目录已切换: $result');
 final instanceStore = context.read<InstanceStore>();
 await instanceStore.setMcDirAndRefresh(result);
 await _scanDirectory();
 }

 @override
 Widget build(BuildContext context) {
 final settings = context.watch<LauncherSettings>();
 return Container(
 decoration: AjplTheme.backgroundDecoration(),
 child: SafeArea(
 child: Column(
 children: [
 Padding(
 padding: const EdgeInsets.fromLTRB(6, 8, 14, 8),
 child: Row(
 children: [
 GestureDetector(
 onTap: () => Navigator.of(context).pop(),
 child: const Padding(
 padding: EdgeInsets.all(8),
 child: AmethystLogo(size: 24, glow: true),
 ),
 ),
 const SizedBox(width: 6),
 const Text(
 '游戏管理',
 style: TextStyle(
 color: AjplColors.textPrimary,
 fontSize: 20,
 fontWeight: FontWeight.w800,
 fontFamily: AjplTheme.brandFamily,
 letterSpacing: 1.2,
 ),
 ),
 const Spacer(),
 IconButton(
 onPressed: _scanning ? null : _scanDirectory,
 icon: Icon(
 Icons.refresh_rounded,
 color: _scanning ? AjplColors.textMuted : AjplColors.lavender,
 ),
 ),
 ],
 ),
 ),
 Expanded(
 child: ListView(
 padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
 children: [
 _CurrentDirCard(
 dir: _mcDir,
 versions: _versions,
 totalSizeMB: _totalSizeMB,
 onPick: _pickDirectory,
 onReset: () {
 settings.setGameDirectory('默认 (.minecraft)');
 final defaultDir = '${Platform.environment['APPDATA']}\\.minecraft';
 context.read<InstanceStore>().setMcDirAndRefresh(defaultDir);
 _scanDirectory();
 },
 ),
 const SizedBox(height: 14),
 SettingGroupCard(
 title: '已安装版本 (${_versions.length})',
 icon: Icons.layers_rounded,
 children: _scanning
 ? [
 const Padding(
 padding: EdgeInsets.all(20),
 child: Center(
 child: SizedBox(
 width: 20, height: 20,
 child: CircularProgressIndicator(strokeWidth: 2, color: AjplColors.amethyst),
 ),
 ),
 ),
 ]
 : _versions.isEmpty
 ? const [
 Padding(
 padding: EdgeInsets.all(20),
 child: Text(
 '未找到任何版本\n请确保目录下有 versions/ 子目录',
 textAlign: TextAlign.center,
 style: TextStyle(color: AjplColors.textMuted, fontSize: 12),
 ),
 ),
 ]
 : _versions.map((v) {
 final idx = _versions.indexOf(v);
 return Column(
 children: [
 if (idx > 0) const Divider(height: 1, color: AjplColors.divider, indent: 14, endIndent: 14),
 SettingRow(
 label: v,
 value: _versionStatus(v),
 valueColor: AjplColors.amethystBright,
 ),
 ],
 );
 }).toList(),
 ),
 const SizedBox(height: 14),
 SettingGroupCard(
 title: '目录结构',
 icon: Icons.folder_outlined,
 children: [
 _DirInfoRow(label: 'versions/', exists: Directory('$_mcDir\\versions').existsSync()),
 const Divider(height: 1, color: AjplColors.divider, indent: 14, endIndent: 14),
 _DirInfoRow(label: 'libraries/', exists: Directory('$_mcDir\\libraries').existsSync()),
 const Divider(height: 1, color: AjplColors.divider, indent: 14, endIndent: 14),
 _DirInfoRow(label: 'assets/', exists: Directory('$_mcDir\\assets').existsSync()),
 const Divider(height: 1, color: AjplColors.divider, indent: 14, endIndent: 14),
 _DirInfoRow(label: 'runtime/', exists: Directory('$_mcDir\\runtime').existsSync()),
 const Divider(height: 1, color: AjplColors.divider, indent: 14, endIndent: 14),
 _DirInfoRow(label: 'saves/', exists: Directory('$_mcDir\\saves').existsSync()),
 ],
 ),
 ],
 ),
 ),
 ],
 ),
 ),
 );
 }

 String _versionStatus(String v) {
 final jar = File('$_mcDir\\versions\\$v\\$v.jar');
 final json = File('$_mcDir\\versions\\$v\\$v.json');
 if (jar.existsSync() && json.existsSync()) return '可启动';
 if (json.existsSync()) return '仅 JSON';
 return '不完整';
 }
}

class _CurrentDirCard extends StatelessWidget {
 const _CurrentDirCard({
 required this.dir,
 required this.versions,
 required this.totalSizeMB,
 required this.onPick,
 required this.onReset,
 });

 final String dir;
 final List<String> versions;
 final int totalSizeMB;
 final VoidCallback onPick;
 final VoidCallback onReset;

 @override
 Widget build(BuildContext context) {
 return Container(
 decoration: BoxDecoration(
 gradient: const LinearGradient(
 begin: Alignment.topLeft,
 end: Alignment.bottomRight,
 colors: [Color(0xFF2A1B4A), Color(0xFF1A1228)],
 ),
 borderRadius: BorderRadius.circular(16),
 border: Border.all(color: AjplColors.amethyst.withOpacity(0.3)),
 ),
 child: Padding(
 padding: const EdgeInsets.all(18),
 child: Column(
 crossAxisAlignment: CrossAxisAlignment.start,
 children: [
 Row(
 children: [
 const Icon(Icons.folder_rounded, color: AjplColors.amethystBright, size: 20),
 const SizedBox(width: 8),
 const Text(
 '当前游戏目录',
 style: TextStyle(color: AjplColors.textMuted, fontSize: 11, fontWeight: FontWeight.w600),
 ),
 ],
 ),
 const SizedBox(height: 8),
 Text(
 dir,
 style: const TextStyle(color: AjplColors.textPrimary, fontSize: 13, fontFamily: 'Consolas'),
 ),
 const SizedBox(height: 14),
 Row(
 children: [
 _StatChip(label: '版本数', value: '${versions.length}'),
 const SizedBox(width: 10),
 _StatChip(label: '总大小', value: totalSizeMB > 0 ? '$totalSizeMB MB' : '-'),
 const SizedBox(width: 10),
 _StatChip(label: '状态', value: Directory(dir).existsSync() ? '正常' : '不存在'),
 ],
 ),
 const SizedBox(height: 16),
 Row(
 children: [
 Expanded(
 child: ElevatedButton.icon(
 onPressed: onPick,
 icon: const Icon(Icons.drive_file_move_outline, size: 18),
 label: const Text('选择目录'),
 style: ElevatedButton.styleFrom(
 backgroundColor: AjplColors.amethyst,
 foregroundColor: Colors.white,
 shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
 ),
 ),
 ),
 const SizedBox(width: 10),
 OutlinedButton(
 onPressed: onReset,
 style: OutlinedButton.styleFrom(
 foregroundColor: AjplColors.lavender,
 side: BorderSide(color: AjplColors.border),
 shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
 ),
 child: const Text('默认'),
 ),
 ],
 ),
 ],
 ),
 ),
 );
 }
}

class _StatChip extends StatelessWidget {
 const _StatChip({required this.label, required this.value});
 final String label;
 final String value;

 @override
 Widget build(BuildContext context) {
 return Container(
 padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
 decoration: BoxDecoration(
 color: AjplColors.bgVoid,
 borderRadius: BorderRadius.circular(8),
 ),
 child: Column(
 children: [
 Text(value, style: const TextStyle(color: AjplColors.amethystBright, fontSize: 14, fontWeight: FontWeight.w700)),
 Text(label, style: const TextStyle(color: AjplColors.textMuted, fontSize: 9)),
 ],
 ),
 );
 }
}

class _DirInfoRow extends StatelessWidget {
 const _DirInfoRow({required this.label, required this.exists});
 final String label;
 final bool exists;

 @override
 Widget build(BuildContext context) {
 return SettingRow(
 label: label,
 value: exists ? '存在' : '缺失',
 valueColor: exists ? const Color(0xFF66D9A6) : const Color(0xFFFF6B8A),
 icon: exists ? Icons.check_circle_rounded : Icons.error_outline_rounded,
 onTap: exists ? null : () {
 ScaffoldMessenger.of(context).showSnackBar(
 SnackBar(content: Text('$label 不存在'), backgroundColor: AjplColors.amethystDeep),
 );
 },
 );
 }
}
