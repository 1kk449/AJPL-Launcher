import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
class JavaCandidate {
 final String path;
 final int majorVersion;
 final String source;

 const JavaCandidate({required this.path, required this.majorVersion, required this.source});

 Map<String, dynamic> toJson() => {'p': path, 'm': majorVersion, 's': source};
 factory JavaCandidate.fromJson(Map<String, dynamic> j) => JavaCandidate(
 path: j['p'] as String,
 majorVersion: (j['m'] as num).toInt(),
 source: j['s'] as String,
 );
}
class LauncherSettings extends ChangeNotifier {
 static const String _kPrefix = 'ajpl.settings.';
 int maxMemoryMb = 4096;
 int initialMemoryMb = 1024;
 String extraJvmArgs = '-XX:+UseG1GC';
 String renderer = 'GL4ES';
 String resolution = '720P';
 String touchSensitivity = '中等';
 bool enableVirtualKeys = true;
 String virtualKeyLayout = '默认';
 String downloadSource = '官方源';
 int parallelDownloads = 8;
 bool verifyMd5 = true;
 String gameDirectory = '默认 (.minecraft)';
 String javaPath = ''; // 空=自动检测
 List<JavaCandidate> javaCandidates = [];

 // 资源设置（对齐 PCL）
 String resourceSource = '尽量使用官方源';
 String fileNameFormat = '原文件名';
 String modManageStyle = '标题显示项目名，详情显示文件名';

 // 个性化
 bool windowTopmost = false;
 bool autoMinimizeOnLaunch = false;

 bool _loaded = false;
 bool get isLoaded => _loaded;

 Future<void> load() async {
 if (_loaded) return;
 final sp = await SharedPreferences.getInstance();
 maxMemoryMb = sp.getInt('${_kPrefix}maxMem') ?? maxMemoryMb;
 initialMemoryMb = sp.getInt('${_kPrefix}initMem') ?? initialMemoryMb;
 extraJvmArgs = sp.getString('${_kPrefix}extraJvm') ?? extraJvmArgs;
 renderer = sp.getString('${_kPrefix}renderer') ?? renderer;
 resolution = sp.getString('${_kPrefix}resolution') ?? resolution;
 touchSensitivity = sp.getString('${_kPrefix}touchSens') ?? touchSensitivity;
 enableVirtualKeys = sp.getBool('${_kPrefix}vkeys') ?? enableVirtualKeys;
 virtualKeyLayout = sp.getString('${_kPrefix}vkeyLayout') ?? virtualKeyLayout;
 downloadSource = sp.getString('${_kPrefix}dlSource') ?? downloadSource;
 parallelDownloads = sp.getInt('${_kPrefix}parallel') ?? parallelDownloads;
 verifyMd5 = sp.getBool('${_kPrefix}md5') ?? verifyMd5;
 gameDirectory = sp.getString('${_kPrefix}gameDir') ?? gameDirectory;
 javaPath = sp.getString('${_kPrefix}javaPath') ?? javaPath;
 resourceSource = sp.getString('${_kPrefix}resSource') ?? resourceSource;
 fileNameFormat = sp.getString('${_kPrefix}fileNameFmt') ?? fileNameFormat;
 modManageStyle = sp.getString('${_kPrefix}modStyle') ?? modManageStyle;
   windowTopmost = sp.getBool('${_kPrefix}topmost') ?? windowTopmost;
   autoMinimizeOnLaunch =
       sp.getBool('${_kPrefix}autoMinOnLaunch') ?? autoMinimizeOnLaunch;
 final rawCandidates = sp.getString('${_kPrefix}javaCandidates');
 if (rawCandidates != null) {
 try {
 final list = (jsonDecode(rawCandidates) as List<dynamic>)
 .map((e) => JavaCandidate.fromJson(e as Map<String, dynamic>))
 .toList();
 javaCandidates = list;
 } catch (_) {
 javaCandidates = [];
 }
 }
 _loaded = true;
 notifyListeners();
 }

 Future<void> _save(String key, Object? value) async {
 final sp = await SharedPreferences.getInstance();
 if (value is int) {
 await sp.setInt('${_kPrefix}$key', value);
 } else if (value is bool) {
 await sp.setBool('${_kPrefix}$key', value);
 } else if (value is String) {
 await sp.setString('${_kPrefix}$key', value);
 }
 }

 void setMaxMemory(int v) { maxMemoryMb = v; _save('maxMem', v); notifyListeners(); }
 void setInitialMemory(int v) { initialMemoryMb = v; _save('initMem', v); notifyListeners(); }
 void setExtraJvmArgs(String v) { extraJvmArgs = v; _save('extraJvm', v); notifyListeners(); }
 void setRenderer(String v) { renderer = v; _save('renderer', v); notifyListeners(); }
 void setResolution(String v) { resolution = v; _save('resolution', v); notifyListeners(); }
 void setTouchSensitivity(String v) { touchSensitivity = v; _save('touchSens', v); notifyListeners(); }
 void setEnableVirtualKeys(bool v) { enableVirtualKeys = v; _save('vkeys', v); notifyListeners(); }
 void setVirtualKeyLayout(String v) { virtualKeyLayout = v; _save('vkeyLayout', v); notifyListeners(); }
 void setDownloadSource(String v) { downloadSource = v; _save('dlSource', v); notifyListeners(); }
 void setParallelDownloads(int v) { parallelDownloads = v; _save('parallel', v); notifyListeners(); }
 void setVerifyMd5(bool v) { verifyMd5 = v; _save('md5', v); notifyListeners(); }
 void setGameDirectory(String v) { gameDirectory = v; _save('gameDir', v); notifyListeners(); }
 void setJavaPath(String v) { javaPath = v; _save('javaPath', v); notifyListeners(); }
 void setResourceSource(String v) { resourceSource = v; _save('resSource', v); notifyListeners(); }
 void setFileNameFormat(String v) { fileNameFormat = v; _save('fileNameFmt', v); notifyListeners(); }
 void setModManageStyle(String v) { modManageStyle = v; _save('modStyle', v); notifyListeners(); }
  void setWindowTopmost(bool v) {
    windowTopmost = v;
    _save('topmost', v);
    notifyListeners();
  }
  void setAutoMinimizeOnLaunch(bool v) {
    autoMinimizeOnLaunch = v;
    _save('autoMinOnLaunch', v);
    notifyListeners();
  }
 Future<void> setJavaCandidates(List<JavaCandidate> candidates) async {
 javaCandidates = candidates;
 final sp = await SharedPreferences.getInstance();
 await sp.setString(
 '${_kPrefix}javaCandidates',
 jsonEncode(candidates.map((c) => c.toJson()).toList()),
 );
 notifyListeners();
 }
}
