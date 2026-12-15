/// 版本可用性规则。
///
/// 1.7.3 ~ 1.8.9 这一段的启动参数体系（legacy userProperties + LWJGL2）
/// 目前还没完全兼容，游戏侧会抛 MalformedJsonException，
/// 所以直接禁止从下载页新装这几个版本，本地已有的仍可尝试启动。
bool isUnsupportedLegacyVersion(String versionId) {
  final id = versionId.trim().toLowerCase();
  // 只认纯数字版本号，快照 / 带后缀的一律放过
  final m = RegExp(r'^1\.(7|8)(?:\.(\d+))?$').firstMatch(id);
  if (m == null) return false;
  final minor = int.tryParse(m.group(1)!);
  final patch = int.tryParse(m.group(2) ?? '0') ?? 0;
  if (minor == 8) return true; // 1.8 / 1.8.1 ... 1.8.9
  if (minor == 7 && patch >= 3) return true; // 1.7.3 ~ 1.7.9
  return false;
}

/// 老版本统一提示文案
const String unsupportedLegacyMessage =
    '因技术问题，1.7.3-1.8.9 版本不支持下载。\n'
    '这些版本的启动参数与新版差异较大，暂未兼容。';