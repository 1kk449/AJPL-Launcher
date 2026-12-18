import 'dart:convert';
import 'dart:io';

import '../models/account.dart';
import '../models/mc_instance.dart';
import 'instance_paths.dart';
import 'log_store.dart';
import 'ms_auth_service.dart';
import 'settings_store.dart';
import 'skin_server.dart';
import 'skin_store.dart';
class McLauncher {
 McLauncher(this._log, this._settings)
 : _msAuth = MsAuthService(_log),
 _skins = SkinStore(_log),
 _skinServer = LocalSkinServer(_log);

 final LogStore _log;
 final LauncherSettings _settings;
 final MsAuthService _msAuth;
 final SkinStore _skins;
 final LocalSkinServer _skinServer;

 String get _mcDir {
 final dir = _settings.gameDirectory.trim();
 if (dir.isEmpty || dir.contains('默认')) {
 return '${Platform.environment['APPDATA']}\\.minecraft';
 }
 return dir;
 }
 String _getSystemArch() {
 final procArch = Platform.environment['PROCESSOR_ARCHITECTURE'] ?? '';
 if (procArch.contains('ARM')) return 'arm64';
 if (procArch.contains('AMD64') || procArch.contains('x86_64')) return 'x86_64';
 if (Platform.version.contains('arm64')) return 'arm64';
 return 'x86_64';
 }
 static final List<String> _javaBlacklist = <String>[
 'finalshell',
 'pdf-bookmark',
 'wechat',
 'tencent',
 'bytedance',
 ];
 bool _isBlacklistedJava(String javaPath) {
 final lower = javaPath.toLowerCase();
 for (final keyword in _javaBlacklist) {
 if (lower.contains(keyword)) {
 _log.debug('[Java黑名单] 丢弃可疑 Java: $javaPath (命中关键字: $keyword)');
 return true;
 }
 }
 return false;
 }
 Future<int?> _getJavaMajorVersion(String javaExePath) async {
 try {
 if (!File(javaExePath).existsSync()) {
 _log.debug('[Java探测] 文件不存在: $javaExePath');
 return null;
 }
 final result = await Process.run(javaExePath, ['-version']);
 final output = (result.stderr as String?) ?? (result.stdout as String?) ?? '';
 final m = RegExp(r'version "(\d+)(?:\.(\d+))?').firstMatch(output);
 if (m == null) {
 _log.debug('[Java探测] 正则未匹配: $javaExePath 输出: ${output.length > 200 ? output.substring(0, 200) : output}');
 return null;
 }
 final first = int.tryParse(m.group(1)!);
 if (first == null) return null;
 int major;
 if (first == 1) {
 final second = int.tryParse(m.group(2) ?? '');
 major = second ?? 8;
 } else {
 major = first;
 }
 _log.debug('[Java探测] $javaExePath -> Java $major');
 return major;
 } catch (e) {
 _log.debug('[Java探测] 执行失败: $javaExePath, 错误: $e');
 return null;
 }
 }
 Future<String?> _scanRuntimeDirectory(String mcRoot, int requireMajor) async {
 final runtimeDir = Directory('$mcRoot\\runtime');
 if (!runtimeDir.existsSync()) {
 _log.debug('[Runtime扫描] runtime 目录不存在: ${runtimeDir.path}');
 return null;
 }
 _log.debug('[Runtime扫描] 扫描 ${runtimeDir.path}, 目标 Java $requireMajor');
 try {
 await for (final entry in runtimeDir.list(recursive: true, followLinks: false)) {
 if (entry is File && entry.path.toLowerCase().endsWith('\\bin\\java.exe')) {
 if (_isBlacklistedJava(entry.path)) continue;
 final major = await _getJavaMajorVersion(entry.path);
 if (major == null) {
 _log.debug('[Runtime扫描] 跳过损坏: ${entry.path}');
 continue;
 }
 if (major == requireMajor) {
 _log.debug('[Runtime扫描] 命中: ${entry.path} (Java $major)');
 return entry.path;
 }
 _log.debug('[Runtime扫描] 跳过不匹配: ${entry.path} (Java $major, 需要 $requireMajor)');
 }
 }
 } catch (e) {
 _log.warn('[Runtime扫描] 异常: $e');
 }
 _log.debug('[Runtime扫描] 未找到 Java $requireMajor');
 return null;
 }

 Future<LaunchProcess> launch(McInstance instance, Account account) async {
 final mcDir = Directory(_mcDir);
 if (!mcDir.existsSync()) {
 throw Exception('游戏目录不存在: $_mcDir');
 }
 final sysArch = _getSystemArch();
 _log.info('本机架构: $sysArch');

 final verDir = Directory('${mcDir.path}\\versions\\${instance.version}');
 final jsonFile = File('${verDir.path}\\${instance.version}.json');
 if (!jsonFile.existsSync()) {
 throw Exception('版本 ${instance.version} 的 version.json 不存在');
 }

 _log.info('正在解析版本 ${instance.version} ...');
 final versionJson = jsonDecode(jsonFile.readAsStringSync()) as Map<String, dynamic>;
 final merged = await _mergeInherits(versionJson, mcDir.path);

 final mainClass = merged['mainClass'] as String?;
 if (mainClass == null) throw Exception('version.json 缺少 mainClass');

 _log.info('主类: $mainClass');
 final javaVersionInfo = merged['javaVersion'] as Map<String, dynamic>?;
 final requireJavaMajor = javaVersionInfo?['majorVersion'] as int? ?? 8;
 _log.debug('游戏要求 Java 主版本: $requireJavaMajor');
 final java = await _findJava(requireJavaMajor, mcDir.path, instance.version);
 final actualJavaMajor = await _getJavaMajorVersion(java);
 if (actualJavaMajor == null) {
 throw Exception('无法探测 Java 版本: $java, 该 Java 运行时可能损坏, 请更换');
 }
 _log.info('实际 Java 版本: $actualJavaMajor');
 _log.info('使用 Java: $java');
 // natives 目录：优先复用已经解压好的（例如 PCL 下载的版本自带 <版本>-natives），
 // 复用时不改动用户已有文件，也不重新解压；没有可用目录才自己从 jar 解压。
 final nativesPick = _locateOrCreateNativesDir(mcDir, verDir, instance.version);
 final nativesDir = nativesPick.dir;
 _log.info('Natives 目录: ${nativesDir.path} (${nativesPick.reused ? '复用' : '新建'})');
 var nativeJars = <String>[];
 if (!nativesPick.reused) {
 nativeJars = await _extractNatives(merged, mcDir.path, nativesDir);
 }
 try {
 _verifyNativesExtracted(nativesDir.path, merged: merged);
 } catch (e) {
 if (!nativesPick.reused) rethrow;
 // 复用的目录不完整（比如只解压了一半），清空后自己重来一次
 _log.warn('[Natives] 复用的目录校验失败，改为自行解压: $e');
 try {
 nativesDir.deleteSync(recursive: true);
 } catch (_) {}
 nativesDir.createSync(recursive: true);
 nativeJars = await _extractNatives(merged, mcDir.path, nativesDir);
 _verifyNativesExtracted(nativesDir.path, merged: merged);
 }
 _log.debug('[Natives] 本次从 ${nativeJars.length} 个 jar 解压');
 final classpath = _buildClasspath(merged, mcDir.path, verDir.path, instance.version);
 final cpCount = classpath.split(';').where((e) => e.isNotEmpty).length;
 _log.info('Classpath 共 $cpCount 项');
 final args = merged['arguments'] as Map<String, dynamic>?;
 final jvmArgsRaw = args?['jvm'] as List<dynamic>? ?? const [];
 final gameArgsRaw = args?['game'] as List<dynamic>? ?? const [];
 List<dynamic> legacyArgs = const [];
 if (args == null) {
 // 1.12.2 及更早用的是旧字段 minecraftArguments（不是 minecraftArgs），
 // 取错字段会导致启动参数全空、进程起来就退出。
 final legacyStr = (merged['minecraftArguments'] ?? merged['minecraftArgs']) as String?;
 if (legacyStr != null && legacyStr.trim().isNotEmpty) {
 legacyArgs = legacyStr
 .split(' ')
 .where((e) => e.isNotEmpty)
 .toList();
 _log.debug('[Args] 旧格式 minecraftArguments, 共 ${legacyArgs.length} 段');
 }
 }

 final features = <String, bool>{
 'is_demo_user': false,
 'has_custom_resolution': false,
 'has_quick_plays_support': false,
 'is_quick_play_singleplayer': false,
 'is_quick_play_multiplayer': false,
 'is_quick_play_realms': false,
 };

 // 正版账号: 每次启动都用 refresh_token 换一份全新的 Minecraft 令牌
 AuthInfo? msAuth;
 if (account is MicrosoftAccount) {
 final rt = account.refreshToken;
 if (rt == null || rt.trim().isEmpty) {
 throw Exception('微软账号 ${account.username} 缺少 refresh_token, 请在账号页重新登录');
 }
 _log.info('[MSA] 正在刷新正版令牌: ${account.username}');
 final session = await _msAuth.refresh(rt);
 msAuth = AuthInfo(
 username: session.username,
 uuid: session.uuid,
 accessToken: session.accessToken,
 userType: 'msa',
 );
 _log.info('[MSA] 正版令牌就绪: ${session.username} (${session.uuid})');
 }

 // ===== 离线皮肤: authlib-injector + 本地 Yggdrasil 皮肤服务 =====
 String? skinAgentArg;
 String? skinPrefetchArg;
 var skinInjected = false;
 if (account.type == AccountType.offline && _skins.hasSkin(account.uuid)) {
 try {
 final jar = await _skins.ensureInjector();
 if (jar != null) {
 final root = await _skinServer.start(
 uuid: account.uuid,
 name: account.username,
 skin: _skins.fileFor(account.uuid),
 slim: _skins.isSlim(account.uuid),
 );
 skinAgentArg = '-javaagent:$jar=$root';
 skinPrefetchArg =
 '-Dauthlibinjector.yggdrasil.prefetched=${_skinServer.prefetchedMeta}';
 skinInjected = true;
 _log.info('[皮肤] 已启用本地皮肤注入: $root');
 }
 } catch (e) {
 _log.warn('[皮肤] 注入失败, 本次按普通离线方式启动: $e');
 }
 }

 final vars = _buildVars(
 account: account,
 instance: instance,
 mcDir: mcDir.path,
 gameDir: gameDirOf(mcDir.path, instance.version),
 verJson: merged,
 classpath: classpath,
 nativesDir: nativesDir.path,
 msAuth: msAuth,
 );

 if (skinInjected) {
 // authlib-injector 规范: UUID 无符号, user_type 为 mojang
 vars['auth_uuid'] = account.uuid.replaceAll('-', '');
 vars['user_type'] = 'mojang';
 vars['auth_access_token'] = 'ajpl-local-skin-token';
 }

 final jvmArgs = _resolveArgs(jvmArgsRaw, vars, features, sysArch);
 var gameArgs = _resolveArgs(gameArgsRaw.isEmpty ? legacyArgs : gameArgsRaw, vars, features, sysArch);
 // --authServerType 只有 1.16+ 的启动参数体系认识，旧版（1.12.2 等）
// 会把它当未知参数忽略并打一条 "Completely ignored arguments" 警告，
// 所以只在新格式版本上追加。
 if (args != null &&
 account.type != AccountType.microsoft &&
 !skinInjected) {
 gameArgs = <String>[
 ...gameArgs,
 '--authServerType',
 'offline',
 ];
 _log.debug('[Auth] 离线账号, 追加 --authServerType offline');
 } else if (skinInjected) {
 _log.debug('[Auth] 已注入 authlib-injector, 跳过 --authServerType offline');
 }
 final customJvm = _settings.extraJvmArgs.trim();
 final customJvmList = customJvm.isEmpty ? <String>[] : customJvm.split(RegExp(r'\s+'));
 final memArgs = <String>[
 '-Xmx${_settings.maxMemoryMb}M',
 '-Xms${_settings.initialMemoryMb}M',
 ];
 final nativePathJavaStyle = nativesDir.path.replaceAll('\\', '/');
 final nativeArgs = <String>[
 '-Djava.library.path=$nativePathJavaStyle',
 '-Dorg.lwjgl.librarypath=$nativePathJavaStyle',
 ];
 // 与主流启动器对齐的兼容开关：
 // - fml.* 两条是 1.7~1.12 的 Forge 需要的，否则会因证书/补丁校验直接崩
 // - allowAmbiguousCommands 让老版本 Java 能接受未加引号的参数
 // - log4j2 关闭 lookup，规避 Log4Shell，老版本整合包经常依赖
 // - 输出统一 UTF-8，避免中文日志乱码
 final compatArgs = <String>[
 '-XX:-OmitStackTraceInFastThrow',
 '-Djdk.lang.Process.allowAmbiguousCommands=True',
 '-Dfml.ignoreInvalidMinecraftCertificates=True',
 '-Dfml.ignorePatchDiscrepancies=True',
 '-Dlog4j2.formatMsgNoLookups=true',
 '-Dstdout.encoding=utf-8',
 '-Dstderr.encoding=utf-8',
 ];
 final jvmModuleArgs = <String>[];
 if (actualJavaMajor >= 9) {
 jvmModuleArgs.addAll(<String>[
 '--enable-native-access=ALL-UNNAMED',
 '--add-exports',
 'java.base/jdk.internal.misc=ALL-UNNAMED',
 ]);
 }

 final skinArgs = <String>[
 if (skinAgentArg != null) skinAgentArg,
 if (skinPrefetchArg != null) skinPrefetchArg,
 ];

 // 新版 json 的 arguments.jvm 里自带 "-cp ${classpath}"，
 // 旧版（1.6~1.12.2）没有 arguments 字段，必须自己补 -cp，否则找不到主类。
 final hasClasspathArg = jvmArgs.any((a) => a == '-cp' || a == '-classpath');
 final classpathArgs = <String>[
 if (!hasClasspathArg) ...['-cp', classpath],
 ];

 final fullArgs = <String>[
 ...jvmModuleArgs,
 ...memArgs,
 ...nativeArgs,
 ...compatArgs,
 ...skinArgs,
 ...customJvmList,
 ...jvmArgs,
 ...classpathArgs,
 mainClass,
 ...gameArgs,
 ];

 _log.info('正在启动游戏进程...');
 _log.debug('完整命令: java ${fullArgs.join(' ')}');
 final env = Map<String, String>.from(Platform.environment);
 final oldPath = env['PATH'] ?? '';
 env['PATH'] = '${nativesDir.path};$oldPath';

 final process = await Process.start(
 java,
 fullArgs,
 workingDirectory: mcDir.path,
 environment: env,
 mode: ProcessStartMode.normal,
 );

 _log.info('游戏进程已启动 (PID: ${process.pid})');
 process.stdout.transform(utf8.decoder).transform(const LineSplitter()).listen((line) {
 if (line.trim().isNotEmpty) _log.game(line);
 });
 process.stderr.transform(utf8.decoder).transform(const LineSplitter()).listen((line) {
 if (line.trim().isNotEmpty) _log.game('[STDERR] $line');
 });

 return LaunchProcess(process: process);
 }
 Future<String> _findJava(int requireMajor, String mcRoot, String versionName) async {
 final custom = _settings.javaPath.trim();
 if (custom.isNotEmpty) {
 _log.debug('[Java查找] 用户设置 javaPath: $custom');

 if (_isBlacklistedJava(custom)) {
 throw Exception(
 '设置中指定的 Java 是无效残缺运行时 (命中黑名单路径).\n'
 '请在设置中更换为正常的 Java $requireMajor 运行时',
 );
 }

 if (!File(custom).existsSync()) {
 throw Exception('设置中指定的 Java 路径不存在: $custom, 请检查设置');
 }
 final actual = await _getJavaMajorVersion(custom);
 if (actual == null) {
 throw Exception('设置中指定的 Java 无法正常执行: $custom, 该运行时可能损坏');
 }
 _log.debug('[Java查找] 用户 Java 实际版本: $actual, 要求: $requireMajor');
 if (actual != requireMajor) {
 throw Exception(
 '该 Minecraft 版本要求 Java $requireMajor, '
 '当前选中 Java 为 $actual, 请更换对应版本 Java 运行时',
 );
 }
 _log.info('使用用户指定的 Java (Java $actual): $custom');
 return custom;
 }
 final pool = _settings.javaCandidates;
 _log.debug('[Java查找] 候选池大小: ${pool.length}, 目标 Java $requireMajor');
 String? poolHit;
 for (final c in pool) {
 if (_isBlacklistedJava(c.path)) continue;
 if (!File(c.path).existsSync()) continue;
 if (c.majorVersion != requireMajor) continue;
 final realMajor = await _getJavaMajorVersion(c.path);
 if (realMajor != requireMajor) continue;
 _log.info('命中候选池: ${c.path} (Java $requireMajor, 来源: ${c.source})');
 poolHit = c.path;
 break;
 }
 if (poolHit != null) return poolHit;
 final runtimeJava = await _scanRuntimeDirectory(mcRoot, requireMajor);
 if (runtimeJava != null) {
 _log.info('使用 runtime 中的 Java: $runtimeJava');
 return runtimeJava;
 }
 throw Exception(
 '未找到该版本所需的 Java 运行时, 需要 Java $requireMajor.\n'
 '请打开"Java 管理"页面扫描安装 Java, 或手动在设置里指定 Java 路径',
 );
 }
 /// 找一个已经解压好的 natives 目录复用；找不到就新建 <版本目录>\<版本>-natives。
 ///
 /// 顺序贴近常见启动器的习惯：版本目录内 → versions\<版本>\<版本>-natives（PCL 用这个）
 /// → 老版本的 bin\<版本>-natives。复用时不删除已有文件。
 ({Directory dir, bool reused}) _locateOrCreateNativesDir(
 Directory mcDir,
 Directory verDir,
 String version,
 ) {
 final candidates = <String>[
 '${verDir.path}\\$version-natives',
 '${mcDir.path}\\versions\\$version\\$version-natives',
 '${mcDir.path}\\bin\\$version-natives',
 ];
 for (final p in candidates) {
 final d = Directory(p);
 if (d.existsSync() && _hasUsableNatives(d)) {
 _log.info('[Natives] 复用已解压目录: $p');
 return (dir: d, reused: true);
 }
 }
 // 兜底：版本目录里任意 *-natives 子目录（PCL 有时候按 version json 的 id 命名）
 try {
 for (final e in verDir.listSync(followLinks: false)) {
 if (e is! Directory) continue;
 final name = e.path.replaceAll('\\', '/').split('/').last.toLowerCase();
 if (name.endsWith('-natives') && _hasUsableNatives(e)) {
 _log.info('[Natives] 复用版本目录内的 natives: ${e.path}');
 return (dir: e, reused: true);
 }
 }
 } catch (e) {
 _log.warn('[Natives] 扫描版本目录失败: $e');
 }
 final target = Directory(candidates.first);
 if (target.existsSync()) {
 try {
 target.deleteSync(recursive: true);
 } catch (e) {
 _log.warn('[Natives] 清理旧目录失败: $e');
 }
 }
 target.createSync(recursive: true);
 return (dir: target, reused: false);
 }
 /// 目录内是否已经有可用的 native dll，避免把空目录当成可用
 bool _hasUsableNatives(Directory dir) {
 try {
 return dir.listSync(recursive: true, followLinks: false).whereType<File>().any((f) {
 final n = f.path.toLowerCase();
 if (!n.endsWith('.dll')) return false;
 return n.contains('lwjgl') ||
 n.contains('openal') ||
 n.contains('jinput') ||
 n.contains('jemalloc') ||
 n.contains('glfw');
 });
 } catch (_) {
 return false;
 }
 }
 /// 在 libraries 里按 group/artifact/version 扫一遍，兜底找 natives jar。
 ///
 /// PCL 生成的 version.json 经常不带 downloads.classifiers，甚至没有 downloads，
 /// 只靠 json 里的路径会判成"jar 不存在"，这里直接看磁盘上的实际文件。
 String? _scanNativeJarInLibraries(Map<String, dynamic> lib, String mcDir) {
 final parts = (lib['name'] as String).split(':');
 if (parts.length < 3) return null;
 final group = parts[0].replaceAll('.', '\\');
 final artifactId = parts[1];
 final ver = parts[2];
 final dir = Directory('$mcDir\\libraries\\$group\\$artifactId\\$ver');
 if (!dir.existsSync()) return null;
 try {
 final jars = dir
 .listSync()
 .whereType<File>()
 .where((f) => f.path.toLowerCase().endsWith('.jar'))
 .where((f) {
 final name = f.path.replaceAll('\\', '/').split('/').last.toLowerCase();
 if (!name.contains('natives-windows') && !name.contains('native-windows')) {
 return false;
 }
 // 64 位系统不要 32 位的 natives
 if (name.contains('x86') && !name.contains('x86_64')) return false;
 return true;
 })
 .toList();
 if (jars.isEmpty) return null;
 _log.info('[NativePath] 扫描到磁盘上的 native jar: ${jars.first.path}');
 return jars.first.path;
 } catch (e) {
 _log.warn('[NativePath] 扫描 libraries 失败: $e');
 return null;
 }
 }
 bool _isNativeLibrary(Map<String, dynamic> lib) {
 final name = lib['name'] as String;
 final parts = name.split(':');
 if (parts.length >= 4 && parts[3].startsWith('natives-')) return true;
 if (lib['natives'] != null) return true;
 return false;
 }
 bool _isNativeArchMatch(Map<String, dynamic> lib, String sysArch) {
 final name = lib['name'] as String;
 final parts = name.split(':');
 if (parts.length >= 4 && parts[3].startsWith('natives-')) {
 final classifier = parts[3].toLowerCase();
 if ((classifier.endsWith('-x86') || classifier.contains('-x86-') || classifier.contains('x86_32'))
 && sysArch == 'x86_64') {
 _log.debug('[NativeArch] 64位系统跳过 x86 native: $name');
 return false;
 }
 if (classifier.contains('arm64') && sysArch != 'arm64') {
 _log.debug('[NativeArch] 非arm64系统跳过 arm64 native: $name');
 return false;
 }
 if (classifier.contains('x86_64') && sysArch != 'x86_64' && sysArch != 'x86') {
 _log.debug('[NativeArch] 非64位系统跳过 x86_64 native: $name');
 return false;
 }
 if (sysArch == 'x86' && (classifier.contains('x86_64') || classifier.contains('arm64'))) {
 _log.debug('[NativeArch] 32位系统跳过 64/arm native: $name');
 return false;
 }
 return true;
 }
 return true;
 }
 bool _isNativeOsMatch(Map<String, dynamic> lib) {
 final name = lib['name'] as String;
 final parts = name.split(':');
 if (parts.length >= 4 && parts[3].startsWith('natives-')) {
 final classifier = parts[3].toLowerCase();
 if (classifier.contains('natives-linux') || classifier.contains('natives-macos')) {
 _log.debug('跳过非 Windows 的 native 分类器: $name');
 return false;
 }
 }
 final natives = lib['natives'] as Map<String, dynamic>?;
 if (natives != null && natives['windows'] == null) {
 _log.debug('旧格式 lib 无 windows natives 字段, 跳过: $name');
 return false;
 }
 return true;
 }
 String? _getNativeJarPath(Map<String, dynamic> lib, String mcDir) {
 final name = lib['name'] as String;
 final parts = name.split(':');
 final downloads = lib['downloads'] as Map<String, dynamic>?;
 final sysArch = _getSystemArch();
 final natives = lib['natives'] as Map<String, dynamic>?;
 if (natives != null) {
 var nativeKey = natives['windows'] as String?;
 if (nativeKey == null) {
 _log.debug('[NativePath] 旧格式 lib 无 windows natives, 跳过: $name');
 return null;
 }
 final mojangArch = sysArch == 'x86_64' ? 'x86_64' : (sysArch == 'x86' ? 'x86' : 'x86_64');
 nativeKey = nativeKey.replaceAll('\${arch}', mojangArch);
 final classifiers = downloads?['classifiers'] as Map<String, dynamic>?;
 final classifierInfo = classifiers?[nativeKey] as Map<String, dynamic>?;
 if (classifierInfo != null) {
 final clsPath = classifierInfo['path'] as String?;
 if (clsPath != null) {
 final full = '$mcDir\\libraries\\${clsPath.replaceAll('/', '\\')}';
 _log.debug('[NativePath] 旧格式 classifiers 获取: $name → $nativeKey → $full');
 return full;
 }
 }
 if (parts.length >= 3) {
 final group = parts[0].replaceAll('.', '\\');
 final artifactId = parts[1];
 final ver = parts[2];
 final manual = '$mcDir\\libraries\\$group\\$artifactId\\$ver\\$artifactId-$ver-$nativeKey.jar';
 _log.debug('[NativePath] 旧格式手动构造: $name → $nativeKey → $manual');
 return manual;
 }

 _log.warn('[NativePath] 旧格式拿不到 native jar, 跳过: $name (nativeKey=$nativeKey)');
 return null;
 }
 if (parts.length >= 4 && parts[3].startsWith('natives-')) {
 final artifact = downloads?['artifact'] as Map<String, dynamic>?;
 final artPath = artifact?['path'] as String?;
 if (artPath != null) {
 final full = '$mcDir\\libraries\\${artPath.replaceAll('/', '\\')}';
 _log.debug('[NativePath] 新格式 artifact 获取: $name → $full');
 return full;
 }
 if (parts.length >= 3) {
 final group = parts[0].replaceAll('.', '\\');
 final artifactId = parts[1];
 final ver = parts[2];
 final manual = '$mcDir\\libraries\\$group\\$artifactId\\$ver\\$artifactId-$ver-${parts[3]}.jar';
 _log.debug('[NativePath] 新格式手动构造: $name → $manual');
 return manual;
 }
 }

 _log.debug('[NativePath] 不是 native 库, 跳过: $name');
 return null;
 }

 Future<List<String>> _extractNatives(
 Map<String, dynamic> json,
 String mcDir,
 Directory nativesDir,
 ) async {
 final sysArch = _getSystemArch();
 final nativeJarPaths = <String>[];
 final extractFutures = <Future<void>>[];

 final libs = (json['libraries'] as List<dynamic>?) ?? <dynamic>[];

 for (final lib in libs) {
 final libMap = lib as Map<String, dynamic>;
 if (!_isLibAllowed(libMap, sysArch)) continue;
 if (!_isNativeLibrary(libMap)) continue;
 if (!_isNativeOsMatch(libMap)) continue;
 if (!_isNativeArchMatch(libMap, sysArch)) {
 _log.debug('跳过不匹配架构的 native: ${libMap['name']}');
 continue;
 }

 var nativeJarPath = _getNativeJarPath(libMap, mcDir);
 // json 推出来的路径不存在时（PCL 生成的版本很常见），回退扫磁盘
 if (nativeJarPath == null || !File(nativeJarPath).existsSync()) {
 final scanned = _scanNativeJarInLibraries(libMap, mcDir);
 if (scanned != null) {
 _log.info('[Natives] 改用磁盘上找到的 jar: ${libMap['name']}');
 nativeJarPath = scanned;
 }
 }
 if (nativeJarPath == null) continue;
 if (!File(nativeJarPath).existsSync()) {
 _log.warn('Native jar 不存在, 跳过: ${libMap['name']} ($nativeJarPath)');
 continue;
 }

 nativeJarPaths.add(nativeJarPath);
 _log.debug('待提取 native: ${libMap['name']}');
 extractFutures.add(_extractJarNatives(nativeJarPath, nativesDir.path));
 }

 if (nativeJarPaths.isEmpty) {
 _log.warn('[Natives] 没有任何匹配的 native jar 可以提取');
 return nativeJarPaths;
 }

 await Future.wait(extractFutures);
 _log.info('已提取 ${nativeJarPaths.length} 个 native 库到 ${nativesDir.path}');
 return nativeJarPaths;
 }
 Future<void> _extractJarNatives(String jarPath, String targetDir) async {
 final sysArch = _getSystemArch();
 final psScript = r'''
Add-Type -AssemblyName System.IO.Compression.FileSystem
$jar = @'
__JAR_PATH__
'@
$dir = @'
__TARGET_DIR__
'@
$arch = '__SYS_ARCH__'
if (-not (Test-Path $jar)) { throw "jar不存在: $jar" }
if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
$zip = [System.IO.Compression.ZipFile]::OpenRead($jar)
$count = 0
foreach ($entry in $zip.Entries) {
 if ($entry.FullName -match '\.dll$') {
 $name = [System.IO.Path]::GetFileName($entry.FullName)
 if (-not $name) { continue }
 # FIX: 64 位系统拒绝输出 *-x86.dll / *_x86.dll, 防 32 位 dll 覆盖
 if ($arch -eq 'x86_64' -and ($name -match '-x86\.dll$' -or $name -match '_x86\.dll$')) { continue }
 $dest = Join-Path $dir $name
 [System.IO.Compression.ZipFileExtensions]::ExtractToFile($entry, $dest, $true)
 $count++
 }
}
$zip.Dispose()
Write-Output "EXTRACTED_COUNT=$count"
''';
 final filledScript = psScript
 .replaceAll('__JAR_PATH__', jarPath)
 .replaceAll('__TARGET_DIR__', targetDir)
 .replaceAll('__SYS_ARCH__', sysArch);
 final encoded = _psEncodeUtf16LeBase64(filledScript);

 final result = await Process.run(
 'powershell',
 ['-NoProfile', '-NonInteractive', '-EncodedCommand', encoded],
 );

 if (result.exitCode != 0) {
 final err = (result.stderr as String?)?.trim() ?? (result.stdout as String?)?.trim() ?? '';
 throw Exception('PowerShell 解压失败 (exit=${result.exitCode}): $err');
 }

 final out = (result.stdout as String?) ?? '';
 final m = RegExp(r'EXTRACTED_COUNT=(\d+)').firstMatch(out);
 final extractedCount = m != null ? int.tryParse(m.group(1)!) ?? 0 : 0;
 if (extractedCount == 0) {
 _log.warn('[Natives解压] jar内未找到任何 dll 文件: $jarPath');
 throw Exception('Natives解压失败: jar内无 dll 文件, jar=$jarPath');
 }

 _log.debug('[Natives解压] 从 ${jarPath.split('\\').last} 提取 $extractedCount 个 dll');
 }
 String _psEncodeUtf16LeBase64(String script) {
 final units = <int>[];
 for (final c in script.codeUnits) {
 units.add(c & 0xFF);
 units.add((c >> 8) & 0xFF);
 }
 return base64Encode(units);
 }

 Future<Map<String, dynamic>> _mergeInherits(
 Map<String, dynamic> json,
 String mcDir,
 ) async {
 final parent = json['inheritsFrom'] as String?;
 if (parent == null) return json;

 final parentJsonFile = File('$mcDir\\versions\\$parent\\$parent.json');
 if (!parentJsonFile.existsSync()) {
 _log.warn('父版本 $parent 的 json 不存在, 跳过合并');
 return json;
 }
 final parentJson = jsonDecode(parentJsonFile.readAsStringSync()) as Map<String, dynamic>;
 final mergedParent = await _mergeInherits(parentJson, mcDir);

 final merged = Map<String, dynamic>.from(mergedParent);
 for (final entry in json.entries) {
 if (entry.key == 'libraries') {
 final parentLibs = (mergedParent['libraries'] as List<dynamic>?) ?? <dynamic>[];
 final childLibs = entry.value as List<dynamic>;
 merged['libraries'] = [...parentLibs, ...childLibs];
 } else if (entry.key == 'arguments') {
 final parentArgs = (mergedParent['arguments'] as Map<String, dynamic>?) ?? <String, dynamic>{};
 final childArgs = entry.value as Map<String, dynamic>;
 merged['arguments'] = {
 'jvm': [...(parentArgs['jvm'] as List<dynamic>? ?? []), ...(childArgs['jvm'] as List<dynamic>? ?? [])],
 'game': [...(parentArgs['game'] as List<dynamic>? ?? []), ...(childArgs['game'] as List<dynamic>? ?? [])],
 };
 } else {
 merged[entry.key] = entry.value;
 }
 }
 return merged;
 }

 String _buildClasspath(
 Map<String, dynamic> json,
 String mcDir,
 String verDir,
 String version,
 ) {
 final sysArch = _getSystemArch();
 final libs = (json['libraries'] as List<dynamic>?) ?? <dynamic>[];
 final paths = <String>[];

 for (final lib in libs) {
 final libMap = lib as Map<String, dynamic>;
 if (!_isLibAllowed(libMap, sysArch)) continue;
 if (_isNativeLibrary(libMap)) continue;

 final name = libMap['name'] as String;
 final parts = name.split(':');
 if (parts.length < 3) continue;

 final group = parts[0].replaceAll('.', '\\');
 final artifact = parts[1];
 final ver = parts[2];
 final fileName = '$artifact-$ver.jar';
 final libPath = '$mcDir\\libraries\\$group\\$artifact\\$ver\\$fileName';

 final downloads = libMap['downloads'] as Map<String, dynamic>?;
 final artPath = downloads?['artifact']?['path'] as String?;
 final actualPath = artPath != null
 ? '$mcDir\\libraries\\${artPath.replaceAll('/', '\\')}'
 : libPath;

 if (File(actualPath).existsSync()) {
 paths.add(actualPath);
 }
 }

 final clientJar = '$verDir\\$version.jar';
 if (File(clientJar).existsSync()) {
 paths.add(clientJar);
 } else {
 _log.warn('client jar 不存在: $clientJar');
 }

 return paths.join(';');
 }
 bool _isLibAllowed(Map<String, dynamic> lib, [String? sysArch]) {
 final rules = lib['rules'] as List<dynamic>?;
 if (rules == null || rules.isEmpty) return true;

 final arch = sysArch ?? _getSystemArch();

 for (final rule in rules) {
 final ruleMap = rule as Map<String, dynamic>;
 final action = ruleMap['action'] as String?;
 if (action == null) continue;

 final os = ruleMap['os'] as Map<String, dynamic>?;
 if (os != null) {
 final osName = os['name'] as String?;
 if (osName != null && osName != 'windows') continue;
 final osArch = os['arch'] as String?;
 if (osArch != null) {
 bool archMatch;
 if (osArch == 'x86_64' || osArch == 'amd64') {
 archMatch = arch == 'x86_64';
 } else if (osArch == 'x86') {
 archMatch = arch == 'x86';
 } else if (osArch == 'arm64' || osArch == 'aarch64') {
 archMatch = arch == 'arm64';
 } else {
 archMatch = osArch == arch;
 }
 if (!archMatch) continue;
 }
 }
 return action == 'allow';
 }
 return true;
 }

 List<String> _resolveArgs(
 List<dynamic> rawArgs,
 Map<String, String> vars,
 Map<String, bool> features,
 String sysArch,
 ) {
 final result = <String>[];
 for (final arg in rawArgs) {
 if (arg is String) {
 result.add(_replaceVars(arg, vars));
 } else if (arg is Map<String, dynamic>) {
 final rules = arg['rules'] as List<dynamic>?;
 final value = arg['value'];
 if (rules != null && !_checkRules(rules, features, sysArch)) continue;
 if (value is String) {
 result.add(_replaceVars(value, vars));
 } else if (value is List) {
 for (final v in value) {
 result.add(_replaceVars(v as String, vars));
 }
 }
 }
 }
 return result;
 }
 bool _checkRules(List<dynamic> rules, Map<String, bool> features, [String? sysArch]) {
 final arch = sysArch ?? _getSystemArch();
 for (final rule in rules) {
 final ruleMap = rule as Map<String, dynamic>;
 final action = ruleMap['action'] as String?;
 if (action == null) continue;

 final os = ruleMap['os'] as Map<String, dynamic>?;
 if (os != null) {
 final osName = os['name'] as String?;
 if (osName != null && osName != 'windows') continue;
 final osArch = os['arch'] as String?;
 if (osArch != null) {
 bool archMatch;
 if (osArch == 'x86_64' || osArch == 'amd64') {
 archMatch = arch == 'x86_64';
 } else if (osArch == 'x86') {
 archMatch = arch == 'x86';
 } else if (osArch == 'arm64' || osArch == 'aarch64') {
 archMatch = arch == 'arm64';
 } else {
 archMatch = osArch == arch;
 }
 if (!archMatch) continue;
 }
 }

 final featuresReq = ruleMap['features'] as Map<String, dynamic>?;
 if (featuresReq != null) {
 var match = true;
 for (final entry in featuresReq.entries) {
 if ((features[entry.key] ?? false) != entry.value) {
 match = false;
 break;
 }
 }
 if (!match) continue;
 }
 return action == 'allow';
 }
 return false;
 }

 String _replaceVars(String input, Map<String, String> vars) {
 var result = input;
 for (final entry in vars.entries) {
 result = result.replaceAll('\${${entry.key}}', entry.value);
 }
 return result;
 }

 Map<String, String> _buildVars({
 required Account account,
 required McInstance instance,
 required String mcDir,
 required String gameDir,
 required Map<String, dynamic> verJson,
 required String classpath,
 required String nativesDir,
 AuthInfo? msAuth,
 }) {
 final assetIndex = (verJson['assetIndex'] as Map<String, dynamic>?)?['id'] as String? ?? 'legacy';
 return {
 'auth_player_name': msAuth?.username ?? account.username,
 'version_name': instance.version,
 'game_directory': gameDir,
 'assets_root': '$mcDir\\assets',
 'assets_index_name': assetIndex,
 'auth_uuid': msAuth?.uuid ?? account.uuid,
 'auth_access_token': msAuth?.accessToken ?? account.playOffline().accessToken,
 'clientid': '',
 'auth_xuid': '',
 'user_type': account.type == AccountType.microsoft ? 'msa' : 'legacy',
 'version_type': verJson['type'] as String? ?? 'release',
 'natives_directory': nativesDir,
 'launcher_name': 'AJPL',
 'launcher_version': '1.0.5-beta',
 'classpath': classpath,
 'resolution_width': '854',
 'resolution_height': '480',
 };
 }
 void _verifyNativesExtracted(
 String nativesPath, {
 required Map<String, dynamic> merged,
 }) {
 final dir = Directory(nativesPath);
 if (!dir.existsSync()) {
 _log.error('[Natives校验] natives 目录根本不存在: $nativesPath');
 throw Exception('Natives解压失败, 目标目录不存在, 启动终止');
 }

 final foundDlls = dir
 .listSync(recursive: true, followLinks: false)
 .whereType<File>()
 .map((f) => f.path.toLowerCase())
 .toList();

 _log.info('[Natives校验] 磁盘实际 dll 清单 (${foundDlls.length} 个):');
 for (final p in foundDlls) {
 final name = p.replaceAll('\\', '/').split('/').last;
 _log.info('[Natives校验] $name');
 }

 if (foundDlls.isEmpty) {
 _log.error('[Natives校验] natives 目录内没有任何文件!');
 _log.error('[Natives校验] 目录内容: ${dir.listSync().map((e) => e.path).join(', ')}');
 throw Exception('Natives解压失败, 目标目录未生成 dll 文件, 启动终止');
 }

 // 老版本（1.12.2 及更早）走 LWJGL 2，只有 lwjgl.dll / lwjgl64.dll，
 // 没有 lwjgl_opengl.dll、lwjgl_stb.dll、jemalloc.dll 这些 LWJGL 3 的文件，
 // 所以期望清单必须按实际使用的 lwjgl 版本判断，不能写死。
 final isLwjgl2 = _usesLwjgl2(merged);
 _log.info('[Natives校验] 运行时: ${isLwjgl2 ? 'LWJGL 2' : 'LWJGL 3'}');

 bool hasAny(List<String> names) => foundDlls.any(
 (p) => names.any((n) => p.endsWith('\\$n') || p.endsWith('/$n')),
 );

 final missing = <String>[];
 if (!hasAny(const ['lwjgl.dll', 'lwjgl64.dll'])) {
 missing.add('lwjgl.dll');
 }
 if (!isLwjgl2 && !hasAny(const ['lwjgl_opengl.dll'])) {
 missing.add('lwjgl_opengl.dll');
 }

 if (missing.isNotEmpty) {
 _log.error('[Natives校验] 关键 DLL 缺失: ${missing.join(', ')}');
 throw Exception(
 'Natives解压失败, 缺少关键运行时文件: ${missing.join(', ')}\n'
 '该版本目录下的 lwjgl native jar 可能没有下载完整，'
 '请在版本库重新下载该版本，或先用其他启动器启动一次让它补齐文件',
 );
 }

 // 这些只在部分 LWJGL3 版本里出现，缺了不拦启动
 final optionalMissing = <String>[
 if (!hasAny(const ['lwjgl_stb.dll'])) 'lwjgl_stb.dll',
 if (!hasAny(const ['jemalloc.dll'])) 'jemalloc.dll',
 if (!hasAny(const ['lwjgl_tinyfd.dll'])) 'lwjgl_tinyfd.dll',
 ];
 if (optionalMissing.isNotEmpty) {
 _log.debug('[Natives校验] 可选 DLL 缺失 (不影响启动): ${optionalMissing.join(', ')}');
 }

 _log.info('[Natives校验] 关键 DLL 全部到位 (共 ${foundDlls.length} 个文件)');
 }

/// 版本是否使用 LWJGL 2（1.12.2 及更早）
bool _usesLwjgl2(Map<String, dynamic> merged) {
 final libs = merged['libraries'] as List<dynamic>? ?? const <dynamic>[];
 for (final raw in libs) {
 if (raw is! Map<String, dynamic>) continue;
 final name = raw['name'] as String? ?? '';
 if (name.startsWith('org.lwjgl.lwjgl:')) return true;
 }
 return false;
}
}

class LaunchProcess {
 final Process process;
 LaunchProcess({required this.process});
}
