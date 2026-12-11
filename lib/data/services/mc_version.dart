/// 把「1.20.1」「1.20.1-Fabric」「1.20.1-forge-47.1.3」这类版本串归一成
/// 模组元数据里使用的 MC 版本号，用于比较。
/// - 1.20.1-Fabric / 1.20.1_Forge / 1.20.1-NeoForge  -> 1.20.1
/// - 1.21.4-neoforge-21.4.0                         -> 1.21.4
/// - 24w14a、1.20.1-rc1 之类保持原串（没有可截断的主版本号）
String normalizeMcVersion(String raw) {
  final v = raw.trim();
  if (v.isEmpty) return v;
  final m = RegExp(r'^\d+\.\d+\.\d+').firstMatch(v) ??
      RegExp(r'^\d+\.\d+').firstMatch(v);
  if (m == null) return v;
  final rest = v.substring(m.end);
  if (rest.isEmpty) return m.group(0)!;
  // 只有后面紧跟分隔符或字母（加载器 / 构建号后缀）时才截断
  if (RegExp(r'^[-_+. ]').hasMatch(rest) || RegExp(r'^[A-Za-z]').hasMatch(rest)) {
    return m.group(0)!;
  }
  return v;
}
