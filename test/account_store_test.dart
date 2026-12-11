import 'package:ajpl_launcher/data/models/account.dart';
import 'package:ajpl_launcher/data/services/account_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('新添加的离线账号会成为当前账号', () async {
    final store = AccountStore();
    await store.load();

    await store.addOfflineAccount('411');
    expect(store.selected?.username, '411');

    await store.addOfflineAccount('Steve');
    expect(store.selected?.username, 'Steve');
    expect(store.accounts.length, 2);

    // 重新加载后选中的仍应是最后添加的账号
    final reloaded = AccountStore();
    await reloaded.load();
    expect(reloaded.selected?.username, 'Steve');
  });

  test('同名账号覆盖后仍为当前账号', () async {
    final store = AccountStore();
    await store.load();

    await store.addOfflineAccount('411');
    final first = store.selected!;
    await store.addOfflineAccount('411', uuidOverride: '11111111-2222-3333-4444-555555555555');

    expect(store.accounts.length, 1);
    expect(store.selected?.uuid, '11111111-2222-3333-4444-555555555555');
    expect(store.selected, isNot(same(first)));
  });

  test('切换账号会持久化选中项', () async {
    final store = AccountStore();
    await store.load();
    await store.addOfflineAccount('411');
    final a = store.selected!;
    await store.addOfflineAccount('Steve');
    expect(store.selected?.username, 'Steve');

    await store.select(a);
    expect(store.selected?.username, '411');

    final reloaded = AccountStore();
    await reloaded.load();
    expect(reloaded.selected?.username, '411');
  });

  test('删除当前账号会回落到剩余账号', () async {
    final store = AccountStore();
    await store.load();
    await store.addOfflineAccount('411');
    await store.addOfflineAccount('Steve');
    expect(store.selected?.username, 'Steve');

    await store.remove(store.selected!);
    expect(store.selected?.username, '411');
    expect(store.accounts.length, 1);

    final skins = OfflineAccount.fromStorage({
      'type': 'offline',
      'username': '411',
      'uuid': '11111111-2222-3333-4444-555555555555',
      'portable': true,
    });
    expect(skins.uuid, '11111111-2222-3333-4444-555555555555');
  });
}
