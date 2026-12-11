import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/account.dart';

class AccountStore extends ChangeNotifier {
  static const String _kAccounts = 'ajpl.accounts';
  static const String _kSelected = 'ajpl.selected_account';

  final List<Account> _accounts = <Account>[];
  Account? _selected;
  bool _loaded = false;

  List<Account> get accounts => List.unmodifiable(_accounts);
  Account? get selected => _selected;
  bool get isLoaded => _loaded;

  Future<void> load() async {
    if (_loaded) return;
    final sp = await SharedPreferences.getInstance();
    final raw = sp.getString(_kAccounts);
    if (raw != null && raw.isNotEmpty) {
      try {
        final list = jsonDecode(raw) as List<dynamic>;
        for (final item in list) {
          final storage = Map<String, dynamic>.from(item as Map);
          final account = _fromStorage(storage);
          if (account != null) _accounts.add(account);
        }
      } catch (_) {}
    }

    final selectedIdentifier = sp.getString(_kSelected);
    if (selectedIdentifier != null && _accounts.isNotEmpty) {
      final matches =
          _accounts.where((a) => a.identifier == selectedIdentifier).toList();
      _selected = matches.isNotEmpty ? matches.first : _accounts.first;
    }
    _selected ??= _accounts.isNotEmpty ? _accounts.first : null;
    _loaded = true;
    notifyListeners();
  }

  Future<Account> addOfflineAccount(String username, {String? uuidOverride}) async {
    final uuid = uuidOverride?.isNotEmpty == true
        ? uuidOverride!
        : UuidUtil.offlineUuid(username);
    final account = OfflineAccount(
      username: username,
      uuid: uuid,
      isPortable: true,
    );
    final idx = _accounts.indexOf(account);
    if (idx >= 0) {
      _accounts[idx] = account;
    } else {
      _accounts.add(account);
    }
    // 新添加的账号直接设为当前账号，否则界面会一直显示旧账号
    _selected = account;
    await _persist();
    notifyListeners();
    return account;
  }

  /// 保存一个已完成正版登录的微软账号（含 refresh_token）。
  Future<Account> addMicrosoftAccount({
    required String username,
    required String uuid,
    required String? refreshToken,
  }) async {
    final account = MicrosoftAccount(
      username: username,
      uuid: uuid,
      refreshToken: refreshToken,
      isPortable: false,
    );
    final idx = _accounts.indexOf(account);
    if (idx >= 0) {
      _accounts[idx] = account;
    } else {
      _accounts.add(account);
    }
    _selected = account; // 刚登录的账号直接设为当前账号
    await _persist();
    notifyListeners();
    return account;
  }

  /// 令牌刷新后把最新的玩家名 / UUID / refresh_token 写回存储。
  Future<void> updateMicrosoftAccount(
    MicrosoftAccount account, {
    required String username,
    required String uuid,
    required String? refreshToken,
  }) async {
    final idx = _accounts.indexOf(account);
    if (idx < 0) return;
    final updated = MicrosoftAccount(
      username: username,
      uuid: uuid,
      refreshToken: refreshToken,
      isPortable: account.isPortable,
    );
    _accounts[idx] = updated;
    if (_selected == account) _selected = updated;
    await _persist();
    notifyListeners();
  }

  Future<void> select(Account account) async {
    if (!_accounts.contains(account)) return;
    _selected = account;
    await _persistSelected();
    notifyListeners();
  }

  Future<void> remove(Account account) async {
    _accounts.remove(account);
    if (_selected == account) {
      _selected = _accounts.isNotEmpty ? _accounts.first : null;
    }
    await _persist();
    notifyListeners();
  }

  Future<void> clearAll() async {
    _accounts.clear();
    _selected = null;
    final sp = await SharedPreferences.getInstance();
    await sp.remove(_kAccounts);
    await sp.remove(_kSelected);
    notifyListeners();
  }

  Account? _fromStorage(Map<String, dynamic> storage) {
    final type = storage['type'] as String?;
    switch (type) {
      case 'offline':
        return OfflineAccount.fromStorage(storage);
      case 'microsoft':
        return MicrosoftAccount.fromStorage(storage);
      default:
        return null;
    }
  }

  Future<void> _persist() async {
    final sp = await SharedPreferences.getInstance();
    final list = _accounts.map((a) => a.toStorage()).toList();
    await sp.setString(_kAccounts, jsonEncode(list));
    await _persistSelected();
  }

  Future<void> _persistSelected() async {
    final sp = await SharedPreferences.getInstance();
    if (_selected != null) {
      await sp.setString(_kSelected, _selected!.identifier);
    } else {
      await sp.remove(_kSelected);
    }
  }
}
