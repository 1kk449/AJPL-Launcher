import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/ajpl_colors.dart';
import '../../core/ajpl_theme.dart';
import '../../data/services/account_store.dart';
import '../../data/services/log_store.dart';
import '../../data/services/ms_auth_service.dart';
import '../widgets/amethyst_logo.dart';
import '../widgets/primary_button.dart';

/// 微软正版登录弹窗。
///
/// 走设备代码流（device code），不需要本地回调服务器：
/// 申请设备码 → 浏览器里输入代码并登录 → 轮询换取令牌 →
/// Xbox Live / XSTS / Minecraft 鉴权 → 拿到正版 UUID 与玩家名。
class MicrosoftAccountDialog extends StatefulWidget {
  const MicrosoftAccountDialog({super.key});

  @override
  State<MicrosoftAccountDialog> createState() => _MicrosoftAccountDialogState();
}

enum _Phase { idle, requesting, waiting, saving, done, failed }

/// 正版购买页（中文）
const String _storeUrl =
    'https://www.minecraft.net/zh-hans/store/minecraft-java-bedrock-edition-pc';

class _MicrosoftAccountDialogState extends State<MicrosoftAccountDialog> {
  MsAuthService? _auth;
  _Phase _phase = _Phase.idle;
  DeviceCodeInfo? _code;
  String _status = '';
  String? _error;
  String _playerName = '';
  String _playerUuid = '';
  bool _cancelRequested = false;

  /// 登录失败原因是否为「该账号没有 Java 版」
  bool _noGame = false;

  /// 已经拿到会话（手动登录成功时，后台轮询可能还在跑）
  bool _finished = false;

  @override
  void dispose() {
    _cancelRequested = true;
    _auth?.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    if (_phase == _Phase.requesting || _phase == _Phase.waiting || _phase == _Phase.saving) {
      return;
    }
    final log = context.read<LogStore>();
    _auth ??= MsAuthService(log);
    _cancelRequested = false;

    setState(() {
      _phase = _Phase.requesting;
      _error = null;
      _noGame = false;
      _status = '正在向微软申请设备代码...';
    });

    try {
      final info = await _auth!.requestDeviceCode();
      if (!mounted) return;
      setState(() {
        _code = info;
        _phase = _Phase.waiting;
        _status = '等待你在浏览器中完成登录...';
      });

      // 复制代码并打开验证页
      try {
        await Clipboard.setData(ClipboardData(text: info.userCode));
      } catch (_) {}
      await _openVerificationPage(info.verificationUri);

      final session = await _auth!.waitForDeviceLogin(
        info,
        isCancelled: () => _cancelRequested,
        onStatus: (s) {
          if (!mounted) return;
          if (s == _status) return;
          setState(() => _status = s);
        },
      );
      if (!mounted) return;

      setState(() {
        _phase = _Phase.saving;
        _status = '正在保存账号...';
        _playerName = session.username;
        _playerUuid = session.uuid;
      });

      final store = context.read<AccountStore>();
      await store.addMicrosoftAccount(
        username: session.username,
        uuid: session.uuid,
        refreshToken: session.refreshToken,
      );
      if (!mounted) return;

      _finished = true;
      setState(() {
        _phase = _Phase.done;
        _status = '登录成功';
      });
      await Future<void>.delayed(const Duration(milliseconds: 900));
      if (mounted) Navigator.of(context).pop();
    } on MsAuthException catch (e) {
      if (!mounted) return;
      if (e.code == 'cancelled') {
        if (_finished) return;
        Navigator.of(context).pop();
        return;
      }
      setState(() {
        _phase = _Phase.failed;
        _error = e.message;
        _noGame = e.code == 'noGame';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _phase = _Phase.failed;
        _error = '登录失败: $e';
        _noGame = false;
      });
    }
  }

  Future<void> _openVerificationPage(String url) async {
    try {
      final ok = await launchUrl(
        Uri.parse(url),
        mode: LaunchMode.externalApplication,
      );
      if (!ok && mounted) {
        setState(() => _status = '无法自动打开浏览器, 请手动访问 $url');
      }
    } catch (_) {
      if (mounted) setState(() => _status = '无法自动打开浏览器, 请手动访问 $url');
    }
  }

  void _cancel() {
    _cancelRequested = true;
    Navigator.of(context).pop();
  }

  bool get _busy =>
      _phase == _Phase.requesting ||
      _phase == _Phase.waiting ||
      _phase == _Phase.saving;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: AjplColors.bgSurface,
      insetPadding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Container(
        padding: const EdgeInsets.fromLTRB(22, 24, 22, 18),
        constraints: const BoxConstraints(maxWidth: 460),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: AjplColors.amethyst.withOpacity(0.16),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AjplColors.amethyst.withOpacity(0.4)),
                  ),
                  child: const Icon(Icons.laptop_chromebook_rounded,
                      color: AjplColors.amethystBright, size: 22),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text(
                    '微软正版登录',
                    style: TextStyle(
                      color: AjplColors.textPrimary,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (_busy)
                  TextButton(
                    onPressed: _cancel,
                    child: const Text('取消',
                        style: TextStyle(color: AjplColors.textMuted, fontSize: 12)),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            if (_phase == _Phase.idle) ..._buildIntro(),
            if (_phase == _Phase.requesting) ..._buildRequesting(),
            if (_phase == _Phase.waiting) ..._buildWaiting(),
            if (_phase == _Phase.saving) ..._buildSaving(),
            if (_phase == _Phase.done) ..._buildDone(),
            if (_phase == _Phase.failed) ..._buildFailed(),
            const SizedBox(height: 14),
            Center(
              child: Text(
                'AJPL · 微软账号仅用于正版验证, 令牌保存在本机',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: AjplColors.textMuted,
                  fontSize: 10,
                  fontFamily: AjplTheme.brandFamily,
                  letterSpacing: 0.5,
                ),
              ),
            ),
            const SizedBox(height: 6),
            const Align(
              alignment: Alignment.centerLeft,
              child: AmethystLogo(size: 16),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildIntro() {
    return [
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AjplColors.amethyst.withOpacity(0.08),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AjplColors.amethyst.withOpacity(0.35)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.verified_user_outlined, color: AjplColors.amethystBright, size: 18),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '将使用「设备代码」方式登录: 点开始后会打开浏览器, '
                '输入界面上的 8 位代码并用微软账号登录, 无需密码输入到本启动器。',
                style: TextStyle(
                  color: AjplColors.lavender,
                  fontSize: 12,
                  height: 1.55,
                ),
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      const _StepLine(index: '1', text: '浏览器登录微软账号并授权'),
      const _StepLine(index: '2', text: 'Xbox Live → XSTS → Minecraft 鉴权'),
      const _StepLine(index: '3', text: '保存 refresh_token, 启动时自动刷新'),
      const SizedBox(height: 16),
      AjplPrimaryButton(
        label: '开始登录',
        icon: Icons.login_rounded,
        onPressed: _start,
        height: 44,
      ),
    ];
  }

  List<Widget> _buildRequesting() {
    return [
      const SizedBox(height: 8),
      Center(
        child: Column(
          children: [
            const SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                valueColor: AlwaysStoppedAnimation<Color>(AjplColors.amethystBright),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              _status,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AjplColors.textSecondary, fontSize: 12),
            ),
          ],
        ),
      ),
      const SizedBox(height: 8),
    ];
  }

  List<Widget> _buildWaiting() {
    final info = _code!;
    return [
      Text.rich(
        TextSpan(
          children: [
            const TextSpan(text: '登录网页将自动开启，请在网页中输入 '),
            TextSpan(
              text: info.userCode,
              style: const TextStyle(
                color: AjplColors.amethystBright,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.2,
              ),
            ),
            const TextSpan(text: '（已自动复制）。'),
          ],
        ),
        style: const TextStyle(
            color: AjplColors.textSecondary, fontSize: 12.5, height: 1.6),
      ),
      const SizedBox(height: 12),
      Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
        decoration: BoxDecoration(
          color: AjplColors.bgCard,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AjplColors.amethyst.withOpacity(0.5)),
        ),
        child: SelectableText(
          info.userCode,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: AjplColors.amethystBright,
            fontSize: 26,
            fontWeight: FontWeight.w800,
            letterSpacing: 4,
          ),
        ),
      ),
      const SizedBox(height: 14),
      Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        decoration: BoxDecoration(
          color: AjplColors.statusWarn.withOpacity(0.07),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AjplColors.statusWarn.withOpacity(0.25)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '如果网页一直加载不出来或提示登录失败:',
              style: TextStyle(
                  color: AjplColors.textSecondary,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 6),
            _HintLine('先关闭所有 VPN、加速器与系统代理，再重新打开网页；'),
            _HintLine('点击下方「无痕打开」，用无痕窗口重新登录（旧 Cookie 或登录态损坏是最常见的原因）；'),
            _HintLine(
                '也可以用手机等其他设备打开 ${info.verificationUri} 并输入上述代码。'),
            _HintLine('以上都无效时，可点击「手动登录」，粘贴其他启动器里的 refresh_token 跳过网页登录。'),
          ],
        ),
      ),
      const SizedBox(height: 12),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        alignment: WrapAlignment.center,
        children: [
          _PclButton(
            label: '重新打开网页',
            onTap: () => _openVerificationPage(info.verificationUri),
          ),
          _PclButton(
            label: '无痕打开',
            onTap: () => _openPrivate(info.verificationUri),
          ),
          _PclButton(
            label: '手动登录',
            onTap: _manualLogin,
          ),
          _PclButton(
            label: '复制代码',
            onTap: () => _copyCode(info.userCode),
          ),
          _PclButton(
            label: '取消',
            onTap: _cancel,
            muted: true,
          ),
        ],
      ),
      const SizedBox(height: 12),
      Row(
        children: [
          const SizedBox(
            width: 14,
            height: 14,
            child: CircularProgressIndicator(
              strokeWidth: 1.6,
              valueColor: AlwaysStoppedAnimation<Color>(AjplColors.statusInfo),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _status,
              style: const TextStyle(
                  color: AjplColors.textSecondary, fontSize: 11.5),
            ),
          ),
        ],
      ),
    ];
  }

  /// 复制验证码
  Future<void> _copyCode(String code) async {
    try {
      await Clipboard.setData(ClipboardData(text: code));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('验证代码已复制'),
          duration: Duration(seconds: 2),
        ),
      );
    } catch (_) {}
  }

  /// 用无痕窗口打开（Edge --inprivate / Chrome --incognito）
  Future<void> _openPrivate(String url) async {
    if (!Platform.isWindows) {
      await _openVerificationPage(url);
      return;
    }
    final localAppData = Platform.environment['LOCALAPPDATA'] ?? '';
    final candidates = <String>[
      r'C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe',
      r'C:\Program Files\Microsoft\Edge\Application\msedge.exe',
      r'C:\Program Files\Google\Chrome\Application\chrome.exe',
      r'C:\Program Files (x86)\Google\Chrome\Application\chrome.exe',
      if (localAppData.isNotEmpty)
        '$localAppData\\Google\\Chrome\\Application\\chrome.exe',
    ];
    for (final path in candidates) {
      final exe = File(path);
      if (!exe.existsSync()) continue;
      final flag = path.toLowerCase().contains('msedge') ? '--inprivate' : '--incognito';
      try {
        await Process.start(path, <String>[flag, url],
            mode: ProcessStartMode.detached);
        _logHint('已用无痕窗口打开登录页');
        return;
      } catch (_) {}
    }
    // 找不到 Edge / Chrome 时退回普通打开
    _logHint('未找到 Edge / Chrome，已用默认浏览器打开');
    await _openVerificationPage(url);
  }

  void _logHint(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(text), duration: const Duration(seconds: 2)),
    );
  }

  /// 手动登录：粘贴 refresh_token 直接换取 Minecraft 凭据
  Future<void> _manualLogin() async {
    final token = await showDialog<String>(
      context: context,
      builder: (_) => const _ManualTokenDialog(),
    );
    if (token == null || token.isEmpty || !mounted) return;

    final log = context.read<LogStore>();
    final service = MsAuthService(log);
    setState(() {
      _phase = _Phase.saving;
      _status = '正在使用 refresh_token 登录...';
      _error = null;
    });

    try {
      final session = await service.refresh(token);
      if (!mounted) return;
      setState(() {
        _playerName = session.username;
        _playerUuid = session.uuid;
        _status = '正在保存账号...';
      });
      final store = context.read<AccountStore>();
      await store.addMicrosoftAccount(
        username: session.username,
        uuid: session.uuid,
        refreshToken: session.refreshToken ?? token,
      );
      if (!mounted) return;
      _finished = true;
      setState(() {
        _phase = _Phase.done;
        _status = '登录成功';
      });
      await Future<void>.delayed(const Duration(milliseconds: 900));
      if (mounted) Navigator.of(context).pop();
    } on MsAuthException catch (e) {
      if (!mounted) return;
      setState(() {
        _phase = _Phase.waiting;
        _status = '手动登录失败，可继续在网页中登录';
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('手动登录失败: ${e.message}'),
          backgroundColor: AjplColors.statusError,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _phase = _Phase.waiting;
        _status = '手动登录失败，可继续在网页中登录';
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('手动登录失败: $e'),
          backgroundColor: AjplColors.statusError,
        ),
      );
    } finally {
      service.dispose();
    }
  }

  List<Widget> _buildSaving() {
    return [
      const SizedBox(height: 10),
      Row(
        children: [
          const SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(
              strokeWidth: 1.8,
              valueColor: AlwaysStoppedAnimation<Color>(AjplColors.amethystBright),
            ),
          ),
          const SizedBox(width: 10),
          Text(_status, style: const TextStyle(color: AjplColors.textSecondary, fontSize: 12)),
        ],
      ),
      const SizedBox(height: 10),
    ];
  }

  List<Widget> _buildDone() {
    return [
      const SizedBox(height: 6),
      _ResultBox(
        color: AjplColors.statusOk,
        icon: Icons.check_circle_rounded,
        title: '登录成功',
        lines: [
          '玩家名: $_playerName',
          'UUID: $_playerUuid',
          '已保存 refresh_token, 下次启动自动刷新',
        ],
      ),
      const SizedBox(height: 10),
      const Center(
        child: Text('正在返回账号页...',
            style: TextStyle(color: AjplColors.textMuted, fontSize: 11)),
      ),
    ];
  }

  List<Widget> _buildFailed() {
    return [
      const SizedBox(height: 6),
      _ResultBox(
        color: AjplColors.statusError,
        icon: Icons.error_outline_rounded,
        title: _noGame ? '该账号没有 Minecraft Java 版' : '登录失败',
        lines: [_error ?? '未知错误'],
      ),
      const SizedBox(height: 14),
      if (_noGame) ...[
        AjplPrimaryButton(
          label: '购买 Minecraft Java 版',
          icon: Icons.shopping_bag_outlined,
          onPressed: _openStore,
          height: 46,
        ),
        const SizedBox(height: 8),
        const Text(
          '购买时必须使用刚刚登录的那个微软账号; 付款后到账通常需要几分钟, 到账后再重新验证即可',
          textAlign: TextAlign.center,
          style: TextStyle(color: AjplColors.textMuted, fontSize: 11, height: 1.5),
        ),
        const SizedBox(height: 6),
        Center(
          child: TextButton(
            onPressed: _start,
            child: const Text(
              '我已完成购买, 重新验证',
              style: TextStyle(color: AjplColors.lavender, fontSize: 12),
            ),
          ),
        ),
        Center(
          child: TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('关闭',
                style: TextStyle(color: AjplColors.textMuted, fontSize: 12)),
          ),
        ),
      ] else ...[
        AjplPrimaryButton(
          label: '重试',
          icon: Icons.refresh_rounded,
          onPressed: _start,
          height: 44,
        ),
        const SizedBox(height: 8),
        Center(
          child: TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('关闭',
                style: TextStyle(color: AjplColors.textMuted, fontSize: 12)),
          ),
        ),
      ],
    ];
  }

  Future<void> _openStore() async {
    try {
      final ok = await launchUrl(
        Uri.parse(_storeUrl),
        mode: LaunchMode.externalApplication,
      );
      if (!ok && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('无法打开浏览器, 请手动访问 $_storeUrl'),
            backgroundColor: AjplColors.statusWarn,
          ),
        );
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('无法打开浏览器, 请手动访问 $_storeUrl'),
          backgroundColor: AjplColors.statusWarn,
        ),
      );
    }
  }
}

class _StepLine extends StatelessWidget {
  const _StepLine({required this.index, required this.text});
  final String index;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 16,
            height: 16,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AjplColors.amethyst.withOpacity(0.18),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(
              index,
              style: const TextStyle(
                color: AjplColors.amethystBright,
                fontSize: 10,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(color: AjplColors.textSecondary, fontSize: 11.5, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniAction extends StatelessWidget {
  const _MiniAction({required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 13, color: AjplColors.lavender),
              const SizedBox(width: 4),
              Text(label, style: const TextStyle(color: AjplColors.lavender, fontSize: 11)),
            ],
          ),
        ),
      ),
    );
  }
}

class _ResultBox extends StatelessWidget {
  const _ResultBox({
    required this.color,
    required this.icon,
    required this.title,
    required this.lines,
  });
  final Color color;
  final IconData icon;
  final String title;
  final List<String> lines;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withOpacity(0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withOpacity(0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: color, size: 18),
              const SizedBox(width: 8),
              Text(
                title,
                style: TextStyle(color: color, fontSize: 13, fontWeight: FontWeight.w700),
              ),
            ],
          ),
          const SizedBox(height: 8),
          for (final line in lines)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                line,
                style: const TextStyle(color: AjplColors.textSecondary, fontSize: 11.5, height: 1.45),
              ),
            ),
        ],
      ),
    );
  }
}

/// 提示行（· 开头）
class _HintLine extends StatelessWidget {
  const _HintLine(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('· ',
              style: TextStyle(color: AjplColors.textMuted, fontSize: 11.5)),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                  color: AjplColors.textMuted, fontSize: 11.5, height: 1.5),
            ),
          ),
        ],
      ),
    );
  }
}

/// PCL 风格的小按钮
class _PclButton extends StatelessWidget {
  const _PclButton({
    required this.label,
    required this.onTap,
    this.muted = false,
  });

  final String label;
  final VoidCallback onTap;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    final color = muted ? AjplColors.textMuted : AjplColors.lavender;
    return Material(
      color: AjplColors.bgCard,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: muted
                  ? AjplColors.borderStrong
                  : AjplColors.amethyst.withOpacity(0.45),
            ),
          ),
          child: Text(
            label,
            style: TextStyle(color: color, fontSize: 12, height: 1.2),
          ),
        ),
      ),
    );
  }
}

/// 手动登录：粘贴 refresh_token
class _ManualTokenDialog extends StatefulWidget {
  const _ManualTokenDialog();

  @override
  State<_ManualTokenDialog> createState() => _ManualTokenDialogState();
}

class _ManualTokenDialogState extends State<_ManualTokenDialog> {
  final TextEditingController _ctrl = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  /// 容忍整段 JSON / 带引号的粘贴，只取 refresh_token 的值
  String _normalize(String raw) {
    var text = raw.trim();
    if (text.isEmpty) return '';
    final lower = text.toLowerCase();
    final idx = lower.indexOf('refresh_token');
    if (idx >= 0) {
      final quote = text.indexOf('"', idx);
      if (quote >= 0) {
        final endQuote = text.indexOf('"', quote + 1);
        final colon = text.indexOf(':', quote);
        if (endQuote > 0 && colon > endQuote) {
          final startVal = text.indexOf('"', colon);
          if (startVal > 0) {
            final endVal = text.indexOf('"', startVal + 1);
            if (endVal > startVal) text = text.substring(startVal + 1, endVal);
          }
        }
      }
    }
    return text.replaceAll(RegExp(r'[\s"\r\n]'), '');
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text ?? '';
    if (text.isEmpty) return;
    setState(() {
      _ctrl.text = _normalize(text);
      _error = null;
    });
  }

  void _submit() {
    final token = _normalize(_ctrl.text);
    if (token.length < 20) {
      setState(() => _error = '这段内容看起来不是 refresh_token');
      return;
    }
    Navigator.of(context).pop(token);
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: AjplColors.bgSurface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 14),
        constraints: const BoxConstraints(maxWidth: 460),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              '手动登录',
              style: TextStyle(
                  color: AjplColors.textPrimary,
                  fontSize: 15,
                  fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            const Text(
              '粘贴其他启动器保存的 refresh_token（通常在 accounts.json 或登录缓存里），可直接跳过网页登录。'
              '也支持直接粘贴整段 JSON，会自动提取。',
              style: TextStyle(
                  color: AjplColors.textMuted, fontSize: 11.5, height: 1.55),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _ctrl,
              maxLines: 4,
              minLines: 3,
              style: const TextStyle(
                  color: AjplColors.textPrimary, fontSize: 11.5),
              decoration: InputDecoration(
                hintText: 'M.C5xx... 或整段 JSON',
                hintStyle:
                    const TextStyle(color: AjplColors.textMuted, fontSize: 11.5),
                filled: true,
                fillColor: AjplColors.bgCard,
                errorText: _error,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide:
                      BorderSide(color: AjplColors.borderStrong),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide:
                      BorderSide(color: AjplColors.borderStrong),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                _PclButton(label: '从剪贴板粘贴', onTap: _paste),
                const Spacer(),
                _PclButton(
                  label: '取消',
                  onTap: () => Navigator.of(context).pop(),
                  muted: true,
                ),
                const SizedBox(width: 8),
                _PclButton(label: '登录', onTap: _submit),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
