import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/mc_instance.dart';
class InstanceStore extends ChangeNotifier {
 static const String _kInstances = 'ajpl.instances';
 static const String _kSelected = 'ajpl.selected_instance';
 static const String _kPinned = 'ajpl.pinned_instance';

 final List<McInstance> _instances = <McInstance>[];
 String? _selectedId;
 String? _pinnedId;
 bool _pinnedLoaded = false;
 bool _loaded = false;
 String _mcDir = '';

 List<McInstance> get instances => List.unmodifiable(_instances);
 McInstance? get selected =>
 _instances.where((i) => i.id == _selectedId).cast<McInstance?>().firstOrNull ??
 (_instances.isNotEmpty ? _instances.first : null);
 bool get isLoaded => _loaded;
 String get mcDir => _mcDir;

 /// 固定到主页的版本 id
 String? get pinnedId => _pinnedId;

 McInstance? get pinned {
 final id = _pinnedId;
 if (id == null) return null;
 for (final i in _instances) {
 if (i.id == id) return i;
 }
 return null;
 }

 Future<void> loadPinned() async {
 if (_pinnedLoaded) return;
 _pinnedLoaded = true;
 try {
 final sp = await SharedPreferences.getInstance();
 _pinnedId = sp.getString(_kPinned);
 notifyListeners();
 } catch (_) {}
 }

 /// 切换「固定到主页」
 Future<void> togglePin(McInstance instance) async {
 _pinnedId = (_pinnedId == instance.id) ? null : instance.id;
 try {
 final sp = await SharedPreferences.getInstance();
 final id = _pinnedId;
 if (id == null) {
 await sp.remove(_kPinned);
 } else {
 await sp.setString(_kPinned, id);
 }
 } catch (_) {}
 notifyListeners();
 }

 Future<void> setMcDirAndRefresh(String mcDir) async {
 await loadPinned();
 _mcDir = mcDir;
 await refreshVersions();
 }
 Future<void> refreshVersions() async {
 final List<McInstance> scanned = <McInstance>[];

 if (_mcDir.isNotEmpty) {
 final versionsDir = Directory('$_mcDir\\versions');
 if (versionsDir.existsSync()) {
 for (final entry in versionsDir.listSync()) {
 if (entry is! Directory) continue;
 final name = entry.path.split(Platform.pathSeparator).last;
 final jar = File('${entry.path}\\$name.jar');
 final json = File('${entry.path}\\$name.json');

 if (!json.existsSync() && !jar.existsSync()) continue;
 final hasJar = jar.existsSync();
 final status = hasJar ? InstanceStatus.installed : InstanceStatus.needsDownload;
 int modCount = 0;
 final modsDir = Directory('$_mcDir\\mods');
 if (modsDir.existsSync()) {
 modCount = modsDir.listSync().where((f) => f.path.endsWith('.jar')).length;
 }
 int rpCount = 0;
 final rpDir = Directory('$_mcDir\\resourcepacks');
 if (rpDir.existsSync()) {
 rpCount = rpDir.listSync().where((f) => f.path.endsWith('.zip')).length;
 }

 scanned.add(McInstance(
 id: name,
 name: name,
 version: name,
 modCount: modCount,
 resourcePackCount: rpCount,
 status: status,
 ));
 }
 }
 }
 _instances
 ..clear()
 ..addAll(scanned);
 if (_selectedId != null && !_instances.any((i) => i.id == _selectedId)) {
 _selectedId = _instances.isNotEmpty ? _instances.first.id : null;
 } else if (_selectedId == null && _instances.isNotEmpty) {
 _selectedId = _instances.first.id;
 }
 if (_pinnedId != null && !_instances.any((i) => i.id == _pinnedId)) {
 _pinnedId = null;
 }
 _loaded = true;
 notifyListeners();
 }

 Future<void> select(McInstance instance) async {
 if (!_instances.contains(instance)) return;
 _selectedId = instance.id;
 final sp = await SharedPreferences.getInstance();
 await sp.setString(_kSelected, instance.id);
 notifyListeners();
 }

 Future<void> add(McInstance instance) async {
 _instances.add(instance);
 if (_selectedId == null) _selectedId = instance.id;
 await _persist();
 notifyListeners();
 }

 Future<void> remove(McInstance instance) async {
 _instances.remove(instance);
 if (_selectedId == instance.id) {
 _selectedId = _instances.isNotEmpty ? _instances.first.id : null;
 }
 await _persist();
 notifyListeners();
 }

 Future<void> _persist() async {
 final sp = await SharedPreferences.getInstance();
 if (_selectedId != null) {
 await sp.setString(_kSelected, _selectedId!);
 }
 }
}

extension _FirstOrNullX<T> on Iterable<T> {
 T? get firstOrNull => isEmpty ? null : first;
}
