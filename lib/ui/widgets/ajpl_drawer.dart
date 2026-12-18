import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'dart:io';

import '../../core/ajpl_colors.dart';
import '../../core/ajpl_theme.dart';
import '../../data/models/account.dart';
import '../../data/services/account_store.dart';
import '../../data/services/log_store.dart';
import '../../data/services/ms_auth_service.dart';
import '../../data/services/skin_store.dart';
import '../dialogs/ms_account_dialog.dart';
import '../dialogs/offline_account_dialog.dart';
import '../dialogs/skin_dialog.dart';
import '../pages/about_page.dart';
import 'amethyst_logo.dart';
import 'skin_avatar.dart';
class AjplDrawer extends StatelessWidget {
 const AjplDrawer({super.key});

 @override
 Widget build(BuildContext context) {
 final store = context.watch<AccountStore>();
 final skins = context.watch<SkinStore>();
 final account = store.selected;

 return Drawer(
 backgroundColor: AjplColors.bgSurface,
 width: 280,
 child: SafeArea(
 child: Column(
 children: [
 _AccountHeader(account: account),
 const Divider(height: 1, color: AjplColors.divider),

 Expanded(
 child: ListView(
 padding: const EdgeInsets.symmetric(vertical: 8),
 children: [
 _DrawerTile(
 icon: Icons.person_outline_rounded,
 title: '离线账号',
 subtitle: '使用用户名直接进入游戏',
 onTap: () => _showOfflineDialog(context, store),
 ),
 _DrawerTile(
 icon: Icons.account_circle_outlined,
 title: '微软登录',
 subtitle: '使用微软账号验证正版',
 trailing: const _Badge(text: '已接入'),
 onTap: () => _showMicrosoftDialog(context),
 ),
 _DrawerTile(
 icon: Icons.refresh_rounded,
 title: '刷新令牌',
 subtitle: account is MicrosoftAccount ? '刷新当前正版账号令牌' : '仅对正版账号生效',
 enabled: account is MicrosoftAccount,
 onTap: () => _refreshToken(context, store, account),
 ),
 _DrawerTile(
 icon: Icons.face_retouching_natural_rounded,
 title: '离线皮肤',
 subtitle: account is OfflineAccount ? '自定义角色皮肤 (本地注入)' : '需先选择离线账号',
 trailing: account is OfflineAccount && skins.hasSkin(account.uuid)
 ? const _Badge(text: '已设置')
 : null,
 enabled: account is OfflineAccount,
 onTap: () => _showSkinDialog(context, account),
 ),
 const _SectionDivider(),
 _DrawerTile(
 icon: Icons.folder_outlined,
 title: '游戏目录',
 subtitle: '默认 (.minecraft)',
 onTap: () => _showNotImplemented(context),
 ),
 _DrawerTile(
 icon: Icons.cleaning_services_outlined,
 title: '存储清理',
 subtitle: '扫描缓存与冗余文件',
 onTap: () => _showNotImplemented(context),
 ),
 const _SectionDivider(),
 _DrawerTile(
 icon: Icons.info_outline_rounded,
 title: '关于',
 subtitle: 'AJPL v1.0.5-beta',
 onTap: () => _showAbout(context),
 ),
 ],
 ),
 ),
 ],
 ),
 ),
 );
 }

 Future<void> _showOfflineDialog(BuildContext context, AccountStore store) async {
 await showDialog<void>(
 context: context,
 builder: (_) => const OfflineAccountDialog(),
 );
 if (context.mounted) Navigator.of(context).maybePop();
 }

 Future<void> _showMicrosoftDialog(BuildContext context) async {
 await showDialog<void>(
 context: context,
 builder: (_) => const MicrosoftAccountDialog(),
 );
 }

 Future<void> _showSkinDialog(BuildContext context, Account? account) async {
 if (account is! OfflineAccount) return;
 await showDialog<bool>(
 context: context,
 builder: (_) => SkinDialog(account: account),
 );
 }

 /// 手动刷新当前正版账号令牌（refresh_token → 新的 Minecraft 令牌）
 Future<void> _refreshToken(BuildContext context, AccountStore store, Account? account) async {
 if (account is! MicrosoftAccount) return;
 final messenger = ScaffoldMessenger.of(context);
 final rt = account.refreshToken;
 if (rt == null || rt.trim().isEmpty) {
 messenger.showSnackBar(
 const SnackBar(
 content: Text('该账号没有 refresh_token, 请重新登录微软账号'),
 backgroundColor: AjplColors.statusError,
 ),
 );
 return;
 }
 final auth = MsAuthService(context.read<LogStore>());
 messenger.showSnackBar(
 const SnackBar(content: Text('正在刷新正版令牌...'), duration: Duration(seconds: 1)),
 );
 try {
 final session = await auth.refresh(rt);
 await store.updateMicrosoftAccount(
 account,
 username: session.username,
 uuid: session.uuid,
 refreshToken: session.refreshToken,
 );
 messenger.showSnackBar(
 SnackBar(
 content: Text('令牌刷新成功: ${session.username}'),
 backgroundColor: AjplColors.statusOk,
 ),
 );
 } catch (e) {
 messenger.showSnackBar(
 SnackBar(
 content: Text('刷新失败: $e'),
 backgroundColor: AjplColors.statusError,
 ),
 );
 } finally {
 auth.dispose();
 }
 }

 void _showNotImplemented(BuildContext context) {
 ScaffoldMessenger.of(context).showSnackBar(
 const SnackBar(
 content: Text('该功能在当前版本尚未接入'),
 backgroundColor: AjplColors.amethystDeep,
 ),
 );
 }

 void _showAbout(BuildContext context) {
 Navigator.of(context).pop(); // 关闭 Drawer
 Navigator.of(context).push(
 MaterialPageRoute<void>(
 builder: (_) => const AboutPage(),
 fullscreenDialog: true,
 ),
 );
 }
}

class _AccountHeader extends StatelessWidget {
 const _AccountHeader({required this.account});
 final Account? account;

 @override
 Widget build(BuildContext context) {
 final hasAccount = account != null;
 final skins = context.watch<SkinStore>();
 final current = account;
 File? skinFile;
 if (current is OfflineAccount && skins.hasSkin(current.uuid)) {
 skinFile = skins.fileFor(current.uuid);
 }
 return Container(
 width: double.infinity,
 padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
 decoration: const BoxDecoration(
 gradient: LinearGradient(
 begin: Alignment.topLeft,
 end: Alignment.bottomRight,
 colors: [AjplColors.amethystDeep, AjplColors.bgSurface],
 ),
 ),
 child: Column(
 crossAxisAlignment: CrossAxisAlignment.start,
 children: [
 Row(
 children: [
 const AmethystLogo(size: 36, glow: true),
 const SizedBox(width: 12),
 Column(
 crossAxisAlignment: CrossAxisAlignment.start,
 children: [
 const Text(
 'AJPL',
 style: TextStyle(
 color: Colors.white,
 fontWeight: FontWeight.w800,
 fontFamily: AjplTheme.brandFamily,
 fontSize: 18,
 letterSpacing: 1.4,
 ),
 ),
 Text(
 'Amethyst Java Portable Launcher',
 style: TextStyle(
 color: AjplColors.lavender.withOpacity(0.85),
 fontSize: 10,
 ),
 ),
 ],
 ),
 ],
 ),
 const SizedBox(height: 18),
 if (hasAccount) ...[
 Container(
 width: 56,
 height: 56,
 decoration: BoxDecoration(
 shape: BoxShape.circle,
 color: AjplColors.amethyst.withOpacity(0.18),
 border: Border.all(color: AjplColors.lavender, width: 1.4),
 ),
 child: skinFile != null
 ? ClipOval(child: SkinHead(file: skinFile, size: 54))
 : Icon(
 account is MicrosoftAccount
 ? Icons.laptop_chromebook_rounded
 : Icons.person_rounded,
 color: AjplColors.amethystBright,
 size: 28,
 ),
 ),
 const SizedBox(height: 10),
 Text(
 account!.username,
 style: const TextStyle(
 color: AjplColors.textPrimary,
 fontSize: 16,
 fontWeight: FontWeight.w700,
 ),
 ),
 const SizedBox(height: 2),
 Text(
 'UUID: ${account!.uuid}',
 style: const TextStyle(
 color: AjplColors.textMuted,
 fontSize: 10,
 ),
 ),
 const SizedBox(height: 4),
 Container(
 padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
 decoration: BoxDecoration(
 color: AjplColors.amethyst.withOpacity(0.2),
 borderRadius: BorderRadius.circular(6),
 border: Border.all(color: AjplColors.amethyst.withOpacity(0.4)),
 ),
 child: Text(
 account!.type.label,
 style: const TextStyle(
 color: AjplColors.lavender,
 fontSize: 10,
 fontWeight: FontWeight.w600,
 ),
 ),
 ),
 ] else
 const Column(
 crossAxisAlignment: CrossAxisAlignment.start,
 children: [
 Text(
 '未登录',
 style: TextStyle(color: AjplColors.textPrimary, fontSize: 14),
 ),
 SizedBox(height: 4),
 Text(
 '点击「离线账号」即可快速开始游戏',
 style: TextStyle(color: AjplColors.textMuted, fontSize: 11),
 ),
 ],
 ),
 ],
 ),
 );
 }
}

class _DrawerTile extends StatelessWidget {
 const _DrawerTile({
 required this.icon,
 required this.title,
 required this.subtitle,
 this.onTap,
 this.enabled = true,
 this.trailing,
 });

 final IconData icon;
 final String title;
 final String subtitle;
 final VoidCallback? onTap;
 final bool enabled;
 final Widget? trailing;

 @override
 Widget build(BuildContext context) {
 final color = enabled ? AjplColors.textPrimary : AjplColors.textMuted;
 return ListTile(
 onTap: enabled ? onTap : null,
 contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
 leading: Icon(icon, color: enabled ? AjplColors.lavender : AjplColors.textMuted, size: 22),
 title: Text(title, style: TextStyle(color: color, fontSize: 14, fontWeight: FontWeight.w600)),
 subtitle: Text(subtitle, style: const TextStyle(color: AjplColors.textMuted, fontSize: 11)),
 trailing: trailing,
 );
 }
}

class _SectionDivider extends StatelessWidget {
 const _SectionDivider();

 @override
 Widget build(BuildContext context) => const Padding(
 padding: EdgeInsets.symmetric(vertical: 8),
 child: Divider(height: 1, color: AjplColors.divider, indent: 18, endIndent: 18),
 );
}

class _Badge extends StatelessWidget {
 const _Badge({required this.text});
 final String text;

 @override
 Widget build(BuildContext context) {
 return Container(
 padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
 decoration: BoxDecoration(
 color: AjplColors.statusWarn.withOpacity(0.12),
 borderRadius: BorderRadius.circular(4),
 border: Border.all(color: AjplColors.statusWarn.withOpacity(0.4)),
 ),
 child: Text(
 text,
 style: const TextStyle(
 color: AjplColors.statusWarn,
 fontSize: 9,
 fontWeight: FontWeight.w700,
 ),
 ),
 );
 }
}
