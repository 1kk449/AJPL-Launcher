import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/ajpl_colors.dart';
import '../../data/models/update_version.dart';

/// Gitee 镜像的 Releases 页面，GitHub 打不开时用户可以从这里手动取包。
const String giteeReleasesPage = 'https://gitee.com/kk1449/ajpl-launcher/releases';

/// 有新版本时弹出的更新窗口。
Future<void> showUpdateDialog(BuildContext context, GithubRelease release) {
  return showDialog<void>(
    context: context,
    builder: (_) => UpdateDialog(release: release),
  );
}

/// 轻量提示窗：用于“已是最新版本”“检查更新失败”这类结果。
Future<void> showUpdateMessageDialog(
  BuildContext context, {
  required String title,
  required String message,
  required IconData icon,
  required Color color,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => AlertDialog(
      backgroundColor: AjplColors.bgSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AjplColors.border),
      ),
      title: Row(
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              title,
              style: const TextStyle(
                color: AjplColors.textPrimary,
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
      content: Text(
        message,
        style: const TextStyle(
          color: AjplColors.textSecondary,
          fontSize: 12.5,
          height: 1.6,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(_),
          child: const Text(
            '知道了',
            style: TextStyle(color: AjplColors.amethystBright),
          ),
        ),
      ],
    ),
  );
}

class UpdateDialog extends StatelessWidget {
  const UpdateDialog({super.key, required this.release});

  final GithubRelease release;

  @override
  Widget build(BuildContext context) {
    // 更新日志可能很长，限制高度并允许滚动，避免撑破窗口
    final maxHeight = MediaQuery.of(context).size.height * 0.55;

    return AlertDialog(
      backgroundColor: AjplColors.bgSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AjplColors.border),
      ),
      titlePadding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
      contentPadding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
      actionsPadding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
      title: Row(
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: AjplColors.amethyst.withOpacity(0.18),
              borderRadius: BorderRadius.circular(9),
              border: Border.all(color: AjplColors.amethyst.withOpacity(0.45)),
            ),
            child: const Icon(
              Icons.system_update_rounded,
              color: AjplColors.amethystBright,
              size: 17,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        release.tagName,
                        style: const TextStyle(
                          color: AjplColors.textPrimary,
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    if (release.isPrerelease) ...[
                      const SizedBox(width: 8),
                      _Badge(
                        text: '测试版',
                        color: AjplColors.statusWarn,
                      ),
                    ],
                  ],
                ),
                if (release.displayName != release.tagName) ...[
                  const SizedBox(height: 2),
                  Text(
                    release.displayName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AjplColors.textMuted,
                      fontSize: 11,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 520,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxHeight),
          child: SingleChildScrollView(
            child: release.hasNotes
                ? _MarkdownBody(text: release.body)
                : const Text(
                    '该版本没有提供更新说明。',
                    style: TextStyle(
                      color: AjplColors.textMuted,
                      fontSize: 12.5,
                    ),
                  ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text(
            '稍后',
            style: TextStyle(color: AjplColors.textSecondary),
          ),
        ),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            foregroundColor: AjplColors.lavender,
            side: BorderSide(color: AjplColors.amethyst.withOpacity(0.45)),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          onPressed: () => _openGitee(context),
          icon: const Icon(Icons.cloud_outlined, size: 16),
          label: const Text('Gitee 下载'),
        ),
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: AjplColors.amethyst,
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          onPressed: () => _openDownload(context),
          icon: const Icon(Icons.download_rounded, size: 16),
          label: const Text('下载更新'),
        ),
      ],
    );
  }

  Future<void> _openDownload(BuildContext context) async {
    final uri = Uri.tryParse(release.downloadUrl);
    if (uri == null) {
      _toast(context, '下载地址无效');
      return;
    }
    try {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok) _toast(context, '无法打开浏览器，请手动访问下载地址');
    } catch (_) {
      _toast(context, '无法打开浏览器，请手动访问下载地址');
    }
  }

  Future<void> _openGitee(BuildContext context) async {
    final uri = Uri.tryParse(giteeReleasesPage);
    if (uri == null) {
      _toast(context, 'Gitee 地址无效');
      return;
    }
    try {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok) _toast(context, '无法打开浏览器，请手动访问 $giteeReleasesPage');
    } catch (_) {
      _toast(context, '无法打开浏览器，请手动访问 $giteeReleasesPage');
    }
  }

  void _toast(BuildContext context, String message) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: AjplColors.statusError,
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withOpacity(0.14),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withOpacity(0.5)),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: color,
          fontSize: 10,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

/// 极简 Markdown 渲染：标题、列表、引用、分隔线、粗体、行内代码、链接文字。
///
/// 不引入额外依赖，只覆盖 GitHub Release 正文里最常见的写法。
class _MarkdownBody extends StatelessWidget {
  const _MarkdownBody({required this.text});

  final String text;

  static const TextStyle _base = TextStyle(
    color: AjplColors.textSecondary,
    fontSize: 12.5,
    height: 1.6,
  );

  static const TextStyle _bold = TextStyle(
    color: AjplColors.textPrimary,
    fontSize: 12.5,
    height: 1.6,
    fontWeight: FontWeight.w700,
  );

  static const TextStyle _code = TextStyle(
    color: AjplColors.amethystBright,
    fontSize: 12,
    fontFamily: 'Consolas',
    height: 1.6,
  );

  static const TextStyle _link = TextStyle(
    color: AjplColors.statusInfo,
    fontSize: 12.5,
    height: 1.6,
    decoration: TextDecoration.underline,
    decorationColor: AjplColors.statusInfo,
  );

  @override
  Widget build(BuildContext context) {
    final lines = text.replaceAll('\r\n', '\n').split('\n');
    final children = <Widget>[];

    for (final rawLine in lines) {
      final line = rawLine.trimRight();
      final trimmed = line.trim();

      if (trimmed.isEmpty) {
        children.add(const SizedBox(height: 8));
        continue;
      }

      // 分隔线
      if (trimmed == '---' || trimmed == '***' || trimmed == '___') {
        children.add(
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 6),
            child: Divider(height: 1, color: AjplColors.divider),
          ),
        );
        continue;
      }

      // 标题
      if (trimmed.startsWith('#')) {
        final level = RegExp(r'^(#+)').firstMatch(trimmed)?.group(1)?.length ?? 1;
        final content = trimmed.replaceFirst(RegExp(r'^#+\s*'), '');
        children.add(
          Padding(
            padding: EdgeInsets.only(top: level <= 2 ? 10 : 8, bottom: 4),
            child: SelectableText.rich(
              TextSpan(
                style: TextStyle(
                  color: AjplColors.textPrimary,
                  fontSize: level <= 2 ? 14 : 13,
                  fontWeight: FontWeight.w800,
                  height: 1.45,
                ),
                children: _inline(content),
              ),
            ),
          ),
        );
        continue;
      }

      // 引用
      if (trimmed.startsWith('>')) {
        final content = trimmed.replaceFirst(RegExp(r'^>\s?'), '');
        children.add(
          Container(
            margin: const EdgeInsets.symmetric(vertical: 3),
            padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
            decoration: const BoxDecoration(
              border: Border(
                left: BorderSide(color: AjplColors.amethystDim, width: 2),
              ),
            ),
            child: SelectableText.rich(
              TextSpan(style: _base, children: _inline(content)),
            ),
          ),
        );
        continue;
      }

      // 无序列表
      final bullet = RegExp(r'^[-*+]\s+(.*)$').firstMatch(trimmed);
      if (bullet != null) {
        children.add(_listItem('•', bullet.group(1)!));
        continue;
      }

      // 有序列表
      final ordered = RegExp(r'^(\d+)[.)]\s+(.*)$').firstMatch(trimmed);
      if (ordered != null) {
        children.add(_listItem('${ordered.group(1)}.', ordered.group(2)!));
        continue;
      }

      // 普通段落
      children.add(
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: SelectableText.rich(
            TextSpan(style: _base, children: _inline(trimmed)),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: children,
    );
  }

  Widget _listItem(String marker, String content) {
    return Padding(
      padding: const EdgeInsets.only(left: 2, top: 2, bottom: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 16,
            child: Text(
              marker,
              style: const TextStyle(
                color: AjplColors.amethystBright,
                fontSize: 12.5,
                height: 1.6,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Expanded(
            child: SelectableText.rich(
              TextSpan(style: _base, children: _inline(content)),
            ),
          ),
        ],
      ),
    );
  }

  /// 处理 `**粗体**`、`` `代码` ``、`[文字](链接)` 三种行内标记。
  List<InlineSpan> _inline(String text) {
    final spans = <InlineSpan>[];
    final pattern = RegExp(
      r'\*\*([^*]+)\*\*|`([^`]+)`|\[([^\]]+)\]\(([^)]+)\)',
    );

    var last = 0;
    for (final match in pattern.allMatches(text)) {
      if (match.start > last) {
        spans.add(TextSpan(text: text.substring(last, match.start)));
      }

      if (match.group(1) != null) {
        spans.add(TextSpan(text: match.group(1), style: _bold));
      } else if (match.group(2) != null) {
        spans.add(TextSpan(text: match.group(2), style: _code));
      } else if (match.group(3) != null) {
        spans.add(TextSpan(text: match.group(3), style: _link));
      }
      last = match.end;
    }

    if (last < text.length) {
      spans.add(TextSpan(text: text.substring(last)));
    }
    return spans;
  }
}