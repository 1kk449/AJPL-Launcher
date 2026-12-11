import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/ajpl_colors.dart';
import '../../data/models/account.dart';
import '../../data/services/account_store.dart';
import '../../data/services/log_store.dart';
import '../widgets/amethyst_logo.dart';
import '../widgets/primary_button.dart';

class OfflineAccountDialog extends StatefulWidget {
  const OfflineAccountDialog({super.key});

  @override
  State<OfflineAccountDialog> createState() => _OfflineAccountDialogState();
}

class _OfflineAccountDialogState extends State<OfflineAccountDialog> {
  final _nameCtl = TextEditingController();
  final _uuidCtl = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _nameCtl.dispose();
    _uuidCtl.dispose();
    super.dispose();
  }

  void _refreshUuid(String name) {
    final trimmed = name.trim();
    setState(() {
      if (trimmed.isEmpty) {
        _uuidCtl.clear();
      } else {
        _uuidCtl.text = UuidUtil.offlineUuid(trimmed);
      }
    });
  }

  Future<void> _confirm() async {
    final name = _nameCtl.text.trim();
    if (name.isEmpty) {
      setState(() => _error = '用户名不能为空');
      return;
    }
    setState(() {
      _error = null;
      _busy = true;
    });

    final store = context.read<AccountStore>();
    final log = context.read<LogStore>();
    final account = await store.addOfflineAccount(
      name,
      uuidOverride: _uuidCtl.text.trim().isEmpty ? null : _uuidCtl.text.trim(),
    );
    log.info('已添加离线账号: ${account.username} (UUID=${account.uuid})');

    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _switchTo(Account account) async {
    final store = context.read<AccountStore>();
    final log = context.read<LogStore>();
    await store.select(account);
    log.info('已切换当前账号: ${account.username}');
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _delete(Account account) async {
    final store = context.read<AccountStore>();
    final log = context.read<LogStore>();
    await store.remove(account);
    log.info('已删除离线账号: ${account.username}');
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AccountStore>();
    final offlineAccounts =
        store.accounts.whereType<OfflineAccount>().toList(growable: false);

    return Dialog(
      backgroundColor: AjplColors.bgSurface,
      insetPadding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: SingleChildScrollView(
        child: Container(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 18),
          constraints: const BoxConstraints(maxWidth: 460),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const AmethystLogo(size: 28, glow: true),
                  const SizedBox(width: 10),
                  const Text(
                    '离线账号',
                    style: TextStyle(
                      color: AjplColors.textPrimary,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '共 ${offlineAccounts.length} 个',
                    style: const TextStyle(
                        color: AjplColors.textMuted, fontSize: 11),
                  ),
                  const Spacer(),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded,
                        color: AjplColors.textMuted),
                  ),
                ],
              ),
              if (offlineAccounts.isNotEmpty) ...[
                const SizedBox(height: 12),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 208),
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: offlineAccounts.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 6),
                    itemBuilder: (context, i) {
                      final account = offlineAccounts[i];
                      final isSelected = store.selected == account;
                      return _AccountRow(
                        account: account,
                        selected: isSelected,
                        onTap: isSelected ? null : () => _switchTo(account),
                        onDelete: () => _delete(account),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 14),
                const Divider(height: 1, color: AjplColors.divider),
                const SizedBox(height: 14),
                const Text(
                  '新建离线账号',
                  style: TextStyle(
                    color: AjplColors.textSecondary,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 10),
              ] else
                const SizedBox(height: 16),
              _Field(
                label: '用户名',
                controller: _nameCtl,
                onChanged: _refreshUuid,
                hintText: '例如: Steve',
              ),
              const SizedBox(height: 12),
              _Field(
                label: 'UUID (可留空, 默认由用户名生成)',
                controller: _uuidCtl,
                hintText: 'xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx',
                enabled: false,
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(_error!,
                      style: const TextStyle(
                          color: AjplColors.statusError, fontSize: 11)),
                ),
              const SizedBox(height: 20),
              AjplPrimaryButton(
                label: _busy ? '创建中...' : '确认创建',
                icon: Icons.check_rounded,
                onPressed: _busy ? null : _confirm,
                height: 48,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AccountRow extends StatelessWidget {
  const _AccountRow({
    required this.account,
    required this.selected,
    required this.onTap,
    required this.onDelete,
  });

  final OfflineAccount account;
  final bool selected;
  final VoidCallback? onTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final borderColor =
        selected ? AjplColors.amethyst : AjplColors.border;
    return Material(
      color: selected
          ? AjplColors.amethyst.withOpacity(0.12)
          : AjplColors.bgCard,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: borderColor),
          ),
          child: Row(
            children: [
              Container(
                width: 30,
                height: 30,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AjplColors.amethyst.withOpacity(0.18),
                  border: Border.all(
                      color: selected
                          ? AjplColors.amethystBright
                          : AjplColors.borderStrong),
                ),
                child: Text(
                  account.username.isEmpty
                      ? '?'
                      : account.username.substring(0, 1).toUpperCase(),
                  style: const TextStyle(
                    color: AjplColors.lavender,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            account.username,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: selected
                                  ? AjplColors.textPrimary
                                  : AjplColors.textSecondary,
                              fontSize: 13,
                              fontWeight:
                                  selected ? FontWeight.w700 : FontWeight.w600,
                            ),
                          ),
                        ),
                        if (selected) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 5, vertical: 1),
                            decoration: BoxDecoration(
                              color: AjplColors.amethyst.withOpacity(0.25),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: const Text(
                              '当前',
                              style: TextStyle(
                                color: AjplColors.amethystBright,
                                fontSize: 9,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      account.uuid,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          color: AjplColors.textMuted, fontSize: 9),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: '删除账号',
                onPressed: onDelete,
                iconSize: 16,
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.delete_outline_rounded,
                    color: AjplColors.textMuted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({
    required this.label,
    required this.controller,
    this.onChanged,
    this.hintText,
    this.enabled = true,
  });

  final String label;
  final TextEditingController controller;
  final ValueChanged<String>? onChanged;
  final String? hintText;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label,
            style: const TextStyle(color: AjplColors.textMuted, fontSize: 11)),
        const SizedBox(height: 6),
        TextField(
          controller: controller,
          onChanged: onChanged,
          enabled: enabled,
          style: TextStyle(
            color: enabled ? AjplColors.textPrimary : AjplColors.textMuted,
            fontSize: 13,
          ),
          decoration: InputDecoration(
            hintText: hintText,
            hintStyle:
                const TextStyle(color: AjplColors.textMuted, fontSize: 12),
            filled: true,
            fillColor: AjplColors.bgVoid,
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: AjplColors.border),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: AjplColors.amethyst),
            ),
            disabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: AjplColors.border),
            ),
          ),
        ),
      ],
    );
  }
}
