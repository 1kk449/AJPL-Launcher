import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/ajpl_colors.dart';
import '../../core/ajpl_theme.dart';
import '../../data/services/log_store.dart';
import '../../data/services/settings_store.dart';
import '../dialogs/first_run_dialog.dart';
import '../widgets/amethyst_logo.dart';
class JavaManagePage extends StatefulWidget {
 const JavaManagePage({super.key});

 @override
 State<JavaManagePage> createState() => _JavaManagePageState();
}

class _JavaManagePageState extends State<JavaManagePage> {
 List<JavaEntry> _javaList = [];
 bool _scanning = false;
 String? _scanError;
 static const List<String> _kBlacklist = <String>[
 'finalshell',
 'pdf-bookmark',
 'wechat',
 'tencent',
 'bytedance',
 ];

 @override
 void initState() {
 super.initState();
 _scanJava();
 }

 String get _mcDir {
 final s = context.read<LauncherSettings>();
 final dir = s.gameDirectory.trim();
 if (dir.isEmpty || dir.contains('默认')) {
 return '${Platform.environment['APPDATA']}\\.minecraft';
 }
 return dir;
 }

 bool _isBlacklisted(String path) {
 final lower = path.toLowerCase();
 for (final k in _kBlacklist) {
 if (lower.contains(k)) return true;
 }
 return false;
 }
 int? _parseMajor(String versionStr) {
 final m = RegExp(r'(\d+)(?:\.(\d+))?').firstMatch(versionStr);
 if (m == null) return null;
 final first = int.tryParse(m.group(1)!);
 if (first == null) return null;
 if (first == 1) {
 return int.tryParse(m.group(2) ?? '') ?? 8;
 }
 return first;
 }
 Future<String?> _probeVersion(String javaPath) async {
 try {
 if (!File(javaPath).existsSync()) return null;
 final result = await Process.run(javaPath, ['-version']);
 final output = (result.stderr as String?) ?? (result.stdout as String?) ?? '';
 final m = RegExp(r'version "([^"]+)"').firstMatch(output);
 return m?.group(1);
 } catch (_) {
 return null;
 }
 }
 Future<void> _scanJava() async {
 setState(() {
 _scanning = true;
 _scanError = null;
 _javaList = [];
 });

 final seenPath = <String>{};
 final List<JavaEntry> entries = [];

 void add(JavaEntry e) {
 final key = e.path.toLowerCase().replaceAll('/', '\\');
 if (seenPath.contains(key)) return;
 seenPath.add(key);
 entries.add(e);
 }

 try {
 final runtimeDir = Directory('$_mcDir\\runtime');
 if (runtimeDir.existsSync()) {
 await for (final entry in runtimeDir.list(recursive: true, followLinks: false)) {
 if (entry is File && entry.path.toLowerCase().endsWith('\\bin\\java.exe')) {
 if (_isBlacklisted(entry.path)) continue;
 final ver = await _probeVersion(entry.path);
 if (ver == null) continue;
 add(JavaEntry(
 path: entry.path,
 versionStr: ver,
 source: 'MC Runtime',
 ));
 }
 }
 }
 await _scanRegistry(add);
 await _scanPath(add);
 final commonRoots = [
 r'C:\Program Files\Java',
 r'C:\Program Files (x86)\Java',
 r'C:\Program Files\Eclipse Adoptium',
 r'C:\Program Files\Microsoft\jdk',
 r'C:\Program Files\Microsoft',
 r'C:\Program Files (x86)\Eclipse Adoptium',
 ];
 for (final root in commonRoots) {
 final dir = Directory(root);
 if (!dir.existsSync()) continue;
 await for (final entry in dir.list(recursive: true, followLinks: false)) {
 if (entry is File && entry.path.toLowerCase().endsWith('\\bin\\java.exe')) {
 if (_isBlacklisted(entry.path)) continue;
 final ver = await _probeVersion(entry.path);
 if (ver == null) continue;
 add(JavaEntry(
 path: entry.path,
 versionStr: ver,
 source: '系统安装',
 ));
 }
 }
 }
 } catch (e) {
 setState(() {
 _scanError = '扫描失败: $e';
 _scanning = false;
 _javaList = entries;
 });
 _persistCandidates(entries);
 return;
 }

 setState(() {
 _javaList = entries;
 _scanning = false;
 });
 _persistCandidates(entries);
 }
 void _persistCandidates(List<JavaEntry> entries) {
 try {
 final s = context.read<LauncherSettings>();
 final candidates = entries
 .map((e) => JavaCandidate(path: e.path, majorVersion: e.majorVersion, source: e.source))
 .toList();
 s.setJavaCandidates(candidates); // 这是 async, 不阻塞扫描收尾
 } catch (_) {}
 }
 Future<void> _scanRegistry(void Function(JavaEntry) add) async {
 try {
 final roots = [
 r'HKEY_LOCAL_MACHINE\SOFTWARE\JavaSoft\Java Runtime Environment',
 r'HKEY_LOCAL_MACHINE\SOFTWARE\JavaSoft\JDK',
 r'HKEY_LOCAL_MACHINE\SOFTWARE\Eclipse Adoptium\JDK',
 r'HKEY_LOCAL_MACHINE\SOFTWARE\Eclipse Adoptium\JRE',
 r'HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\JDK',
 r'HKEY_LOCAL_MACHINE\SOFTWARE\WOW6432Node\JavaSoft\Java Runtime Environment',
 r'HKEY_LOCAL_MACHINE\SOFTWARE\WOW6432Node\JavaSoft\JDK',
 ];
 for (final root in roots) {
 await _walkRegistryPs(root, add);
 }
 } catch (_) {}
 }

 Future<void> _walkRegistryPs(String keyPath, void Function(JavaEntry) add) async {
 try {
 final result = await Process.run('reg', ['query', keyPath, '/s', '/f', 'JavaHome']);
 final output = (result.stdout as String?) ?? '';
 final lines = output.split(RegExp(r'[\r\n]+'));
 String? currentKey;
 for (final raw in lines) {
 final line = raw.trim();
 if (line.isEmpty) continue;
 if (line.startsWith('HKEY_')) {
 currentKey = line;
 continue;
 }
 final m = RegExp(r'JavaHome\s+REG_SZ\s+(.+)').firstMatch(line);
 if (m != null) {
 final javaHome = m.group(1)!.trim();
 if (javaHome.isEmpty) continue;
 final javaExe = File('$javaHome\\bin\\java.exe');
 if (!javaExe.existsSync()) continue;
 if (_isBlacklisted(javaExe.path)) continue;
 final ver = await _probeVersion(javaExe.path);
 if (ver == null) continue;
 add(JavaEntry(path: javaExe.path, versionStr: ver, source: '注册表'));
 }
 }
 } catch (_) {}
 }
 Future<void> _scanPath(void Function(JavaEntry) add) async {
 try {
 final result = await Process.run('where', ['java']);
 final raw = (result.stdout as String?) ?? '';
 final lines = raw.split(RegExp(r'[\r\n]+')).where((l) => l.trim().isNotEmpty).toList();
 for (final p in lines) {
 final path = p.trim();
 if (_isBlacklisted(path)) continue;
 final ver = await _probeVersion(path);
 if (ver == null) continue;
 add(JavaEntry(
 path: path,
 versionStr: ver,
 source: 'PATH',
 ));
 }
 } catch (_) {}
 }

 Future<void> _addJavaManually() async {
 final result = await FilePicker.platform.pickFiles(
 dialogTitle: '选择 java.exe',
 type: FileType.custom,
 allowedExtensions: ['exe'],
 );
 if (result == null || result.files.isEmpty) return;
 final path = result.files.single.path;
 if (path == null) return;

 final ver = await _probeVersion(path);
 if (ver == null) {
 if (mounted) {
 ScaffoldMessenger.of(context).showSnackBar(
 const SnackBar(
 content: Text('无法获取 Java 版本, 请确认选择的是 java.exe'),
 backgroundColor: AjplColors.statusError,
 ),
 );
 }
 return;
 }

 setState(() {
 _javaList.add(JavaEntry(path: path, versionStr: ver, source: '手动添加'));
 });
 final log = context.read<LogStore>();
 log.info('已添加 Java: $ver ($path)');
 }

 @override
 Widget build(BuildContext context) {
 final settings = context.watch<LauncherSettings>();
 final selectedPath = settings.javaPath;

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
 'Java 管理',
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
 onPressed: _scanning ? null : _scanJava,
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
 Container(
 padding: const EdgeInsets.all(14),
 decoration: BoxDecoration(
 color: AjplColors.amethyst.withOpacity(0.08),
 borderRadius: BorderRadius.circular(12),
 border: Border.all(color: AjplColors.amethyst.withOpacity(0.2)),
 ),
 child: Row(
 children: [
 Icon(Icons.auto_awesome_rounded, color: AjplColors.amethystBright, size: 18),
 const SizedBox(width: 8),
 Expanded(
 child: Text(
 selectedPath.isEmpty
 ? '当前: 自动模式 (优先 .minecraft/runtime, 不自动回退系统Java, 找不到匹配版本直接提示)'
 : '当前: ${selectedPath.split('\\').last}',
 style: const TextStyle(color: AjplColors.textSecondary, fontSize: 11),
 ),
 ),
 ],
 ),
 ),
 const SizedBox(height: 14),
 _JavaListSection(
 entries: _javaList,
 scanning: _scanning,
 scanError: _scanError,
 selectedPath: selectedPath,
 onSelect: (entry) {
 settings.setJavaPath(entry.path);
 final log = context.read<LogStore>();
 log.info('已切换 Java: ${entry.versionStr} (${entry.path})');
 },
 onUseAuto: () {
 settings.setJavaPath('');
 final log = context.read<LogStore>();
 log.info('已切换到自动 Java 模式');
 },
 onDelete: (entry) {
 setState(() {
 _javaList.removeWhere((e) => e.path == entry.path);
 });
 if (settings.javaPath == entry.path) {
 settings.setJavaPath('');
 }
 },
 ),
 const SizedBox(height: 14),
 // Java 下载区：复用首次引导里的运行时列表弹窗
 Container(
 padding: const EdgeInsets.all(14),
 decoration: BoxDecoration(
 color: AjplColors.amethyst.withOpacity(0.07),
 borderRadius: BorderRadius.circular(12),
 border: Border.all(color: AjplColors.amethyst.withOpacity(0.25)),
 ),
 child: Column(
 crossAxisAlignment: CrossAxisAlignment.start,
 children: [
 Row(
 children: const [
 Icon(Icons.download_rounded,
 color: AjplColors.amethystBright, size: 16),
 SizedBox(width: 6),
 Text(
 'Java 下载',
 style: TextStyle(
 color: AjplColors.textSecondary,
 fontSize: 12,
 fontWeight: FontWeight.w600,
 ),
 ),
 ],
 ),
 const SizedBox(height: 8),
 const Text(
 '缺哪个版本就下哪个：点开列表会显示 JDK 8 / 17 / 21 / 25 / 26 的安装状态，未安装的可直接下载。',
 style: TextStyle(color: AjplColors.textMuted, fontSize: 11, height: 1.6),
 ),
 const SizedBox(height: 12),
 SizedBox(
 width: double.infinity,
 child: ElevatedButton.icon(
 onPressed: () => showDialog<void>(
 context: context,
 builder: (_) => const FirstRunGuideDialog(startAtJava: true),
 ),
 icon: const Icon(Icons.cloud_download_rounded, size: 18),
 label: const Text('打开 Java 下载'),
 style: ElevatedButton.styleFrom(
 foregroundColor: Colors.white,
 backgroundColor: AjplColors.amethyst,
 shape: RoundedRectangleBorder(
 borderRadius: BorderRadius.circular(12),
 ),
 padding: const EdgeInsets.symmetric(vertical: 13),
 ),
 ),
 ),
 ],
 ),
 ),
 const SizedBox(height: 14),
 SizedBox(
 width: double.infinity,
 child: OutlinedButton.icon(
 onPressed: _scanning ? null : _addJavaManually,
 icon: const Icon(Icons.add_rounded, size: 18),
 label: const Text('手动添加 Java (选择 java.exe)'),
 style: OutlinedButton.styleFrom(
 foregroundColor: AjplColors.lavender,
 side: BorderSide(color: AjplColors.amethyst.withOpacity(0.4)),
 shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
 padding: const EdgeInsets.symmetric(vertical: 14),
 ),
 ),
 ),
 const SizedBox(height: 14),
 Container(
 padding: const EdgeInsets.all(14),
 decoration: BoxDecoration(
 color: AjplColors.bgVoid,
 borderRadius: BorderRadius.circular(12),
 border: Border.all(color: AjplColors.border),
 ),
 child: const Column(
 crossAxisAlignment: CrossAxisAlignment.start,
 children: [
 Row(
 children: [
 Icon(Icons.info_outline_rounded, color: AjplColors.textMuted, size: 16),
 SizedBox(width: 6),
 Text('版本要求参考', style: TextStyle(color: AjplColors.textSecondary, fontSize: 12, fontWeight: FontWeight.w600)),
 ],
 ),
 SizedBox(height: 8),
 Text(
 'MC 1.17 以下 → Java 8\nMC 1.17 → Java 16+\nMC 1.18-1.20.4 → Java 17+\nMC 1.20.5+ → Java 21+\nMC 1.21.3+ → Java 21+',
 style: TextStyle(color: AjplColors.textMuted, fontSize: 11, height: 1.6, fontFamily: 'Consolas'),
 ),
 ],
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
class JavaEntry {
 final String path;
 final String versionStr;
 final String source;
 final int majorVersion;

 JavaEntry({
 required this.path,
 required this.versionStr,
 required this.source,
 }) : majorVersion = _parseMajorInline(versionStr);

 static int _parseMajorInline(String versionStr) {
 final m = RegExp(r'(\d+)(?:\.(\d+))?').firstMatch(versionStr);
 if (m == null) return 0;
 final first = int.tryParse(m.group(1)!);
 if (first == null) return 0;
 if (first == 1) return int.tryParse(m.group(2) ?? '') ?? 8;
 return first;
 }
}

class _JavaListSection extends StatelessWidget {
 const _JavaListSection({
 required this.entries,
 required this.scanning,
 required this.scanError,
 required this.selectedPath,
 required this.onSelect,
 required this.onUseAuto,
 required this.onDelete,
 });

 final List<JavaEntry> entries;
 final bool scanning;
 final String? scanError;
 final String selectedPath;
 final ValueChanged<JavaEntry> onSelect;
 final VoidCallback onUseAuto;
 final ValueChanged<JavaEntry> onDelete;

 Color _sourceColor(String source) {
 switch (source) {
 case 'MC Runtime':
 return AjplColors.amethystBright;
 case '注册表':
 return const Color(0xFF6DD5FA);
 case 'PATH':
 return const Color(0xFFFFBE0B);
 case '手动添加':
 return const Color(0xFF06D6A0);
 default:
 return AjplColors.textMuted;
 }
 }

 Widget _buildHeader() {
 return Padding(
 padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
 child: Row(
 children: [
 Icon(Icons.coffee_rounded, color: AjplColors.amethystBright, size: 18),
 const SizedBox(width: 8),
 Text(
 '已检测的 Java (${entries.length})',
 style: const TextStyle(color: AjplColors.textPrimary, fontSize: 13, fontWeight: FontWeight.w700),
 ),
 ],
 ),
 );
 }

 Widget _buildAutoRow() {
 final selected = selectedPath.isEmpty;
 return GestureDetector(
 onTap: onUseAuto,
 behavior: HitTestBehavior.opaque,
 child: Container(
 padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
 child: Row(
 children: [
 Icon(
 selected ? Icons.radio_button_checked_rounded : Icons.radio_button_unchecked_rounded,
 color: selected ? AjplColors.amethyst : AjplColors.textMuted,
 size: 20,
 ),
 const SizedBox(width: 10),
 Expanded(
 child: Column(
 crossAxisAlignment: CrossAxisAlignment.start,
 children: [
 const Text('自动选择', style: TextStyle(color: AjplColors.textPrimary, fontSize: 13, fontWeight: FontWeight.w600)),
 const SizedBox(height: 2),
 const Text(
 '根据 MC 版本自动匹配',
 style: TextStyle(color: AjplColors.textMuted, fontSize: 10),
 ),
 ],
 ),
 ),
 Icon(
 Icons.auto_mode_rounded,
 color: selected ? AjplColors.amethystBright : AjplColors.textMuted,
 size: 20,
 ),
 ],
 ),
 ),
 );
 }

 Widget _buildItemRow(JavaEntry entry, bool selected) {
 return GestureDetector(
 onTap: () => onSelect(entry),
 behavior: HitTestBehavior.opaque,
 child: Container(
 padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
 child: Row(
 children: [
 Icon(
 selected ? Icons.radio_button_checked_rounded : Icons.radio_button_unchecked_rounded,
 color: selected ? AjplColors.amethyst : AjplColors.textMuted,
 size: 20,
 ),
 const SizedBox(width: 10),
 Expanded(
 child: Column(
 crossAxisAlignment: CrossAxisAlignment.start,
 children: [
 Row(
 children: [
 Icon(Icons.check_circle_rounded, size: 12, color: AjplColors.statusOk),
 const SizedBox(width: 4),
 Text(
 'Java ${entry.majorVersion} (${entry.versionStr})',
 style: TextStyle(
 color: selected ? AjplColors.amethystBright : AjplColors.textPrimary,
 fontSize: 12,
 fontWeight: FontWeight.w700,
 ),
 ),
 const SizedBox(width: 6),
 Container(
 padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
 decoration: BoxDecoration(
 color: _sourceColor(entry.source).withOpacity(0.15),
 borderRadius: BorderRadius.circular(4),
 ),
 child: Text(
 entry.source,
 style: TextStyle(color: _sourceColor(entry.source), fontSize: 9, fontWeight: FontWeight.w600),
 ),
 ),
 ],
 ),
 const SizedBox(height: 2),
 Text(
 entry.path,
 style: const TextStyle(color: AjplColors.textMuted, fontSize: 10),
 maxLines: 1,
 overflow: TextOverflow.ellipsis,
 ),
 ],
 ),
 ),
 GestureDetector(
 onTap: () => onDelete(entry),
 behavior: HitTestBehavior.opaque,
 child: const Padding(
 padding: EdgeInsets.all(6),
 child: Icon(Icons.close_rounded, size: 16, color: AjplColors.textMuted),
 ),
 ),
 ],
 ),
 ),
 );
 }

 Widget _buildBody() {
 if (scanning) {
 return const Padding(
 padding: EdgeInsets.symmetric(vertical: 24),
 child: Row(
 mainAxisAlignment: MainAxisAlignment.center,
 children: [
 SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: AjplColors.amethyst)),
 SizedBox(width: 12),
 Text('正在扫描Java, 请稍候…', style: TextStyle(color: AjplColors.textMuted, fontSize: 12)),
 ],
 ),
 );
 }
 if (scanError != null) {
 return Padding(
 padding: const EdgeInsets.all(20),
 child: Text(scanError!, textAlign: TextAlign.center, style: const TextStyle(color: AjplColors.statusError, fontSize: 12)),
 );
 }
 if (entries.isEmpty) {
 return const Padding(
 padding: EdgeInsets.all(20),
 child: Text(
 '未检测到任何可用Java\n请手动添加或安装 Java Runtime',
 textAlign: TextAlign.center,
 style: TextStyle(color: AjplColors.textMuted, fontSize: 12),
 ),
 );
 }
 return Column(
 children: [
 for (var i = 0; i < entries.length; i++) ...[
 if (i > 0) const Divider(color: AjplColors.divider, height: 1, indent: 14, endIndent: 14),
 _buildItemRow(entries[i], entries[i].path == selectedPath),
 ],
 ],
 );
 }

 @override
 Widget build(BuildContext context) {
 return Container(
 decoration: BoxDecoration(
 color: AjplColors.bgCard,
 borderRadius: BorderRadius.circular(16),
 border: Border.all(color: AjplColors.border),
 ),
 child: Column(
 mainAxisSize: MainAxisSize.min,
 crossAxisAlignment: CrossAxisAlignment.stretch,
 children: [
 _buildHeader(),
 const Divider(color: AjplColors.divider, height: 1),
 _buildAutoRow(),
 if (entries.isNotEmpty) const Divider(color: AjplColors.divider, height: 1),
 _buildBody(),
 ],
 ),
 );
 }
}
