import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/ajpl_colors.dart';
import '../../core/ajpl_theme.dart';
import '../../data/models/mc_instance.dart';
import '../../data/services/instance_store.dart';
import '../../data/services/instance_paths.dart';
import '../../data/services/mc_version.dart';
import '../../data/services/mcmod_service.dart';
import '../../data/services/modrinth_service.dart';
import '../../data/services/settings_store.dart';
import '../widgets/amethyst_logo.dart';
import '../widgets/vanilla_panel.dart';

/// 下载中心：基于 Modrinth，支持 Mod / 整合包 / 数据包 / 资源包 / 光影包。
/// 原版游戏下载按需求暂不接入。
class DownloadPage extends StatefulWidget {
  const DownloadPage({super.key});

  @override
  State<DownloadPage> createState() => _DownloadPageState();
}

class _NavItem {
  const _NavItem(this.label, this.icon, this.type);
  final String label;
  final IconData icon;

  /// null 表示未接入（原版游戏）
  final String? type;
}

class _DownloadPageState extends State<DownloadPage> {
  static const int _limit = 20;

  static const List<_NavItem> _navItems = <_NavItem>[
    _NavItem('原版游戏', Icons.videogame_asset_rounded, 'vanilla'),
    _NavItem('Mod', Icons.extension_rounded, 'mod'),
    _NavItem('整合包', Icons.inventory_2_rounded, 'modpack'),
    _NavItem('数据包', Icons.data_object_rounded, 'datapack'),
    _NavItem('资源包', Icons.image_rounded, 'resourcepack'),
    _NavItem('光影包', Icons.wb_sunny_rounded, 'shaderpack'),
  ];

  static const List<String> _loaders = <String>['fabric', 'forge', 'neoforge', 'quilt'];

  /// 未装实例时也能按版本筛选
  static const List<String> _fallbackVersions = <String>[
    '1.21.4', '1.21.3', '1.21.1', '1.20.6', '1.20.4', '1.20.1',
    '1.19.4', '1.19.2', '1.18.2', '1.16.5', '1.12.2',
  ];

  final TextEditingController _queryCtrl = TextEditingController();

  String _type = 'mod';
  String? _gameVersion;
  String? _loader;
  String _sort = 'relevance';

  int _offset = 0;
  int _total = 0;
  List<ModrinthProject> _hits = <ModrinthProject>[];
  bool _loading = false;
  String? _error;
  int _reqSeq = 0;

  /// Modrinth 项目 id → MC百科词条（中文名 / 地址）
  final Map<String, McmodHit> _zh = <String, McmodHit>{};

  McmodService get _mcmodApi => context.read<McmodService>();

  ModrinthService get _api => context.read<ModrinthService>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _search());
  }

  @override
  void dispose() {
    _queryCtrl.dispose();
    super.dispose();
  }

  String get _mcDirPath {
    final dir = context.read<LauncherSettings>().gameDirectory.trim();
    if (dir.isEmpty || dir.contains('默认')) {
      return '${Platform.environment['APPDATA']}\\.minecraft';
    }
    return dir;
  }

  String? get _loaderFacet {
    if (_type != 'mod' && _type != 'modpack') return null;
    return _loader;
  }

  bool get _loaderRelevant => _type == 'mod' || _type == 'modpack';

  Future<void> _search({bool resetOffset = true}) async {
    if (resetOffset) _offset = 0;
    final seq = ++_reqSeq;
    var query = _queryCtrl.text.trim();
    setState(() {
      _loading = true;
      _error = null;
    });

    // 中文关键词：先到 MC 百科拿英文原名，再用它去 Modrinth 搜
    String? mappedNote;
    if (query.isNotEmpty && McmodService.hasChinese(query)) {
      try {
        final en = await _mcmodApi
            .englishFor(query)
            .timeout(const Duration(seconds: 8));
        if (en != null && en.trim().isNotEmpty) {
          mappedNote = '「$query」已按 MC 百科匹配为「${en.trim()}」';
          query = en.trim();
        } else {
          mappedNote = 'MC 百科没查到「$query」的英文名，先按原文搜索';
        }
      } catch (_) {
        mappedNote = 'MC 百科响应超时，先按原文搜索';
      }
    }

    try {
      final page = await _api.search(
        projectType: _type,
        query: query,
        gameVersion: _gameVersion,
        loader: _loaderFacet,
        sort: _sort,
        offset: _offset,
        limit: _limit,
      );
      if (!mounted || seq != _reqSeq) return;
      setState(() {
        _hits = page.hits;
        _total = page.totalHits;
        _loading = false;
        _zh.clear();
      });
      if (mappedNote != null) _snack(mappedNote);
      unawaited(_applyLocalNames());
      unawaited(_resolveChineseNames(seq));
    } catch (e) {
      if (!mounted || seq != _reqSeq) return;
      setState(() {
        _error = '$e';
        _loading = false;
      });
    }
  }

  /// 先用内置字典把能立刻对上的中文名铺上（不联网、不等）
  Future<void> _applyLocalNames() async {
    await _mcmodApi.preload();
    if (!mounted) return;
    var changed = false;
    for (final p in _hits) {
      if (_zh.containsKey(p.id)) continue;
      final local = _mcmodApi.localFor(p.title);
      if (local != null) {
        _zh[p.id] = local;
        changed = true;
      }
    }
    if (changed && mounted) setState(() {});
  }

  /// 4 路并发把结果标题拿去 MC 百科找中文名（MC 百科单请求很慢），最多补前 12 条
  Future<void> _resolveChineseNames(int seq) async {
    final targets = _hits.take(12).toList();
    for (var i = 0; i < targets.length; i += 4) {
      if (!mounted || seq != _reqSeq) return;
      final batch = targets.skip(i).take(4).toList();
      await Future.wait(batch.map((p) async {
        if (_zh.containsKey(p.id)) return;
        try {
          final hit = await _mcmodApi
              .matchProject(p.title, slug: p.slug)
              .timeout(const Duration(seconds: 12));
          if (hit == null) return;
          if (!mounted || seq != _reqSeq) return;
          setState(() => _zh[p.id] = hit);
        } catch (_) {}
      }));
    }
  }

  void _switchType(String type) {
    if (_type == type) return;
    setState(() {
      _type = type;
      _offset = 0;
      if (type != 'mod' && type != 'modpack') _loader = null;
    });
    // 原版游戏走 Mojang 清单，不查 Modrinth
    if (type == 'vanilla') return;
    _search();
  }

  void _reset() {
    _queryCtrl.clear();
    setState(() {
      _gameVersion = null;
      _loader = null;
      _sort = 'relevance';
      _offset = 0;
    });
    _search();
  }

  @override
  Widget build(BuildContext context) {
    final instances = context.watch<InstanceStore>().instances;
    final gameVersions = <String>[];
    for (final i in instances) {
      if (!gameVersions.contains(i.version)) gameVersions.add(i.version);
    }
    for (final v in _fallbackVersions) {
      if (!gameVersions.contains(v)) gameVersions.add(v);
    }
    final gv = _gameVersion;
    if (gv != null && !gameVersions.contains(gv)) gameVersions.add(gv);

    return Scaffold(
      backgroundColor: AjplColors.bgDeep,
      body: Row(
        children: [
          _buildNav(),
          Container(width: 1, color: AjplColors.divider),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: _type == 'vanilla'
                    ? <Widget>[
                        Expanded(
                          child: VanillaPanel(
                            onInstalled: () => setState(() {}),
                          ),
                        ),
                      ]
                    : <Widget>[
                        _buildHeader(),
                        const SizedBox(height: 14),
                        _buildSearchCard(gameVersions),
                        const SizedBox(height: 12),
                        Expanded(child: _buildResults()),
                        _buildPager(),
                      ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNav() {
    return SizedBox(
      width: 188,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 18, 12, 12),
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 10, bottom: 12),
            child: Row(
              children: [
                const AmethystLogo(size: 20),
                const SizedBox(width: 8),
                Text(
                  '下载中心',
                  style: TextStyle(
                    color: AjplColors.textPrimary.withOpacity(0.9),
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    fontFamily: AjplTheme.brandFamily,
                    letterSpacing: 1,
                  ),
                ),
              ],
            ),
          ),
          for (final item in _navItems)
            _NavTile(
              item: item,
              selected: item.type == _type,
              onTap: () => _switchType(item.type!),
            ),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    final label = _navItems.firstWhere((e) => e.type == _type).label;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text(
          '$label 下载',
          style: const TextStyle(
            color: AjplColors.textPrimary,
            fontSize: 20,
            fontWeight: FontWeight.w700,
            fontFamily: AjplTheme.brandFamily,
            letterSpacing: 1,
          ),
        ),
        const SizedBox(width: 10),
        Padding(
          padding: const EdgeInsets.only(bottom: 3),
          child: Text(
            '来源 Modrinth · 共 ${_total > 0 ? _total : '—'} 个结果',
            style: const TextStyle(color: AjplColors.textMuted, fontSize: 11.5),
          ),
        ),
      ],
    );
  }

  Widget _buildSearchCard(List<String> gameVersions) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        color: AjplColors.bgSurface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AjplColors.border),
      ),
      child: Column(
        children: [
          Row(
            children: [
              SizedBox(
                width: 46,
                child: Text('名称', style: _labelStyle),
              ),
              Expanded(
                child: SizedBox(
                  height: 34,
                  child: TextField(
                    controller: _queryCtrl,
                    onSubmitted: (_) => _search(),
                    style: const TextStyle(color: AjplColors.textPrimary, fontSize: 12.5),
                    decoration: InputDecoration(
                      isDense: true,
                      hintText: '例如 sodium / 机械动力 / Complementary',
                      hintStyle: const TextStyle(color: AjplColors.textMuted, fontSize: 12),
                      filled: true,
                      fillColor: AjplColors.bgCard,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(7),
                        borderSide: const BorderSide(color: AjplColors.border),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(7),
                        borderSide: const BorderSide(color: AjplColors.amethyst),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              SizedBox(width: 46, child: Text('排序', style: _labelStyle)),
              _dropdown<String>(
                value: _sort,
                width: 150,
                items: const <String, String>{
                  'relevance': '相关度',
                  'downloads': '下载量',
                  'follows': '关注数',
                  'newest': '最新发布',
                  'updated': '最近更新',
                },
                onChanged: (v) => setState(() => _sort = v ?? 'relevance'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              SizedBox(width: 46, child: Text('版本', style: _labelStyle)),
              Expanded(
                child: _dropdown<String?>(
                  value: _gameVersion ?? '',
                  items: <String, String>{
                    '': '全部',
                    for (final v in gameVersions) v: v,
                  },
                  onChanged: (v) => setState(() => _gameVersion = (v == null || v.isEmpty) ? null : v),
                ),
              ),
              const SizedBox(width: 12),
              SizedBox(width: 46, child: Text('来源', style: _labelStyle)),
              SizedBox(
                width: 150,
                child: Container(
                  height: 32,
                  alignment: Alignment.centerLeft,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    color: AjplColors.bgCard,
                    borderRadius: BorderRadius.circular(7),
                    border: Border.all(color: AjplColors.border),
                  ),
                  child: const Text('全部（Modrinth）',
                      style: TextStyle(color: AjplColors.textSecondary, fontSize: 12)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              SizedBox(width: 46, child: Text('类型', style: _labelStyle)),
              _dropdown<String?>(
                value: _loader ?? '',
                width: 150,
                enabled: _loaderRelevant,
                items: <String, String>{
                  '': _loaderRelevant ? '全部加载器' : '全部',
                  for (final l in _loaders) l: l,
                },
                onChanged: (v) => setState(() => _loader = (v == null || v.isEmpty) ? null : v),
              ),
              const Spacer(),
              _ActionButton(label: '搜索', primary: true, onTap: _loading ? null : () => _search()),
              const SizedBox(width: 10),
              _ActionButton(label: '重置条件', onTap: _loading ? null : _reset),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildResults() {
    if (_loading && _hits.isEmpty) {
      return const Center(
        child: SizedBox(
          width: 26,
          height: 26,
          child: CircularProgressIndicator(
            strokeWidth: 2.4,
            valueColor: AlwaysStoppedAnimation<Color>(AjplColors.amethystBright),
          ),
        ),
      );
    }
    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off_rounded, color: AjplColors.statusError, size: 34),
            const SizedBox(height: 10),
            Text(
              _error!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AjplColors.statusError, fontSize: 12, height: 1.5),
            ),
            const SizedBox(height: 12),
            _ActionButton(label: '重试', onTap: () => _search()),
          ],
        ),
      );
    }
    if (_hits.isEmpty) {
      return const Center(
        child: Text('没有找到结果, 换个关键词或条件试试',
            style: TextStyle(color: AjplColors.textMuted, fontSize: 12)),
      );
    }
    return ListView.separated(
      itemCount: _hits.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final p = _hits[index];
        return _ResultTile(
          project: p,
          zhName: _zh[p.id]?.zh,
          onTap: () => _openDetail(p),
        );
      },
    );
  }

  Widget _buildPager() {
    final pages = pageCount(_total, _limit);
    final current = (_offset ~/ _limit) + 1;
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Row(
        children: [
          Text(
            pages <= 1 ? '共 $_total 个结果' : '共 $_total 个结果 · 第 $current / $pages 页',
            style: const TextStyle(color: AjplColors.textMuted, fontSize: 11),
          ),
          const Spacer(),
          _ActionButton(
            label: '上一页',
            onTap: (_loading || _offset <= 0) ? null : () {
              _offset = (_offset - _limit).clamp(0, 1 << 30);
              _search(resetOffset: false);
            },
          ),
          const SizedBox(width: 10),
          _ActionButton(
            label: '下一页',
            onTap: (_loading || _offset + _limit >= _total) ? null : () {
              _offset += _limit;
              _search(resetOffset: false);
            },
          ),
        ],
      ),
    );
  }

  Future<void> _openDetail(ModrinthProject project) async {
    final instances = context.read<InstanceStore>().instances;
    final picked = await showDialog<_InstallPick>(
      context: context,
      builder: (_) => _ProjectDialog(
        project: project,
        loader: _loaderFacet,
        type: _type,
        typeLabel: _navItems.firstWhere((e) => e.type == _type).label,
        instances: instances,
        initialTarget: context.read<InstanceStore>().selected,
        mcDir: _mcDirPath,
        mcOf: _mcVersionOf,
        loaderOf: _loaderOf,
        zhName: _zh[project.id]?.zh,
        mcmodUrl: _zh[project.id]?.url,
      ),
    );
    if (picked != null && mounted) {
      await _install(project, picked.version, targetInstance: picked.target);
    }
  }

  String _folderOf(String type) {
    switch (type) {
      case 'mod':
        return 'mods';
      case 'resourcepack':
        return 'resourcepacks';
      case 'shaderpack':
        return 'shaderpacks';
      case 'modpack':
        return 'modpacks';
      case 'datapack':
        return 'datapacks';
      default:
        return '';
    }
  }

  /// 按"资源设置 - 文件名格式"生成落盘文件名
  String _fileNameFor(ModrinthProject p, ModrinthVersion v, ModrinthFile f) {
    final fmt = context.read<LauncherSettings>().fileNameFormat;
    if (fmt == '原文件名') return f.filename;
    if (_type != 'mod' && _type != 'resourcepack' && _type != 'shaderpack') {
      return f.filename;
    }
    final name = p.title.replaceAll(RegExp(r'[<>:"/\\|?*]'), '_').trim();
    final prefix = fmt.contains('版本') ? '[$name-${v.versionNumber}]' : '[$name]';
    return '$prefix ${f.filename}';
  }

  Future<void> _install(
    ModrinthProject project,
    ModrinthVersion version, {
    McInstance? targetInstance,
  }) async {
    final file = version.primaryFile;
    if (file == null) {
      _snack('该版本没有可用文件');
      return;
    }
    final mcDir = _mcDirPath;
    final label = _navItems.firstWhere((e) => e.type == _type).label;

    // 数据包：必须指定存档，不走"选择游戏"流程
    if (_type == 'datapack') {
      final dpGameDir =
          gameDirOf(mcDir, context.read<InstanceStore>().selected?.version ?? '');
      final world = await _pickWorld(dpGameDir);
      if (world == null || !mounted) return;
      final dest = world.isEmpty
          ? File('$dpGameDir\\datapacks\\${file.filename}')
          : File('$dpGameDir\\saves\\$world\\datapacks\\${file.filename}');
      ensureDir(dest.parent.path);
      final ok = await _downloadWithProgress('正在下载 ${project.title}', file, dest);
      if (!mounted) return;
      if (ok) _snack('数据包已安装到 ${dest.parent.path}');
      return;
    }

    final store = context.read<InstanceStore>();
    final target = targetInstance ?? store.selected;
    final folder = _folderOf(_type);
    final targetMc = target == null ? null : _mcVersionOf(target);
    final targetLoader = target == null ? null : _loaderOf(target);
    // 默认保存目录：当前选中实例的资源目录（版本隔离时是 versions/<版本>/mods）
    final targetDir = target == null ? mcDir : _gameDirOf(target);
    final supportedMc =
        version.gameVersions.map(normalizeMcVersion).toSet();
    // 只做轻提示，不再拦下载（下载就是弹保存对话框，选哪个版本由用户自己看着文件）
    final mcMismatch = targetMc != null &&
        supportedMc.isNotEmpty &&
        !supportedMc.contains(targetMc);
    final fileLoaders = version.loaders.map((e) => e.toLowerCase()).toSet();
    final loaderMismatch = (_type == 'mod' || _type == 'modpack') &&
        targetLoader != null &&
        fileLoaders.isNotEmpty &&
        !fileLoaders.contains(targetLoader);
    final noLoader = _type == 'mod' && target != null && targetLoader == null;
    final needShaderHint = _type == 'shaderpack' && !_hasShaderLoader(targetDir);

    // 像 PCL 一样：点下载直接弹系统保存对话框，让用户自己选保存位置
    final defaultDir = '$targetDir\\$folder';
    ensureDir(defaultDir);
    final suggested = _fileNameFor(project, version, file);
    String? chosen;
    try {
      final ext = suggested.contains('.')
          ? suggested.split('.').last.toLowerCase()
          : null;
      chosen = await FilePicker.platform.saveFile(
        dialogTitle: '选择${label}保存位置',
        fileName: suggested,
        initialDirectory: defaultDir,
        type: ext == null ? FileType.any : FileType.custom,
        allowedExtensions: ext == null ? null : <String>[ext],
        lockParentWindow: true,
      );
    } catch (e) {
      if (mounted) _snack('打开保存对话框失败: $e', error: true);
      return;
    }
    if (chosen == null || chosen.trim().isEmpty) return;
    if (!mounted) return;

    final dest = File(chosen);
    ensureDir(dest.parent.path);
    final ok = await _downloadWithProgress('正在下载 ${project.title}', file, dest);
    if (!mounted) return;
    if (!ok) return;
    switch (_type) {
      case 'modpack':
        _snack('整合包已保存到 ${dest.path}（自动安装将在后续版本接入）');
        break;
      case 'shaderpack':
        _snack(needShaderHint
            ? '光影包已保存到 ${dest.path}。提示：该版本没有 Iris / Oculus，光影不会生效'
            : '光影包已保存到 ${dest.path}');
        break;
      case 'resourcepack':
        _snack('资源包已保存到 ${dest.path}');
        break;
      default:
        final notes = <String>[];
        if (mcMismatch) notes.add('该文件不支持 $targetMc');
        if (loaderMismatch) notes.add('加载器不符（文件是 ${version.loaders.join('/')}）');
        if (noLoader) notes.add('该版本是原版，没有加载器');
        _snack(notes.isEmpty
            ? '模组已保存到 ${dest.path}'
            : '模组已保存到 ${dest.path}（${notes.join('；')}）');
    }
  }

  Future<bool> _downloadWithProgress(
    String title,
    ModrinthFile file,
    File dest,
  ) async {
    final progress = ValueNotifier<double>(0);
    final message = ValueNotifier<String>('准备下载 ${file.filename}');
    unawaited(
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _ProgressDialog(
          title: title,
          progress: progress,
          message: message,
        ),
      ),
    );
    var failed = false;
    String? error;
    try {
      await _api.download(
        file,
        dest,
        onProgress: (received, total) {
          if (total > 0) progress.value = received / total;
          message.value = '${formatBytes(received)} / ${formatBytes(total)}';
        },
      );
    } catch (e) {
      failed = true;
      error = '$e';
    }
    if (!mounted) return false;
    Navigator.of(context).pop();
    if (failed) {
      _snack('下载失败: $error', error: true);
      return false;
    }
    return true;
  }

  Future<bool?> _confirm(String title, String content, {String okLabel = '确定'}) {
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AjplColors.bgSurface,
        title: Text(title,
            style: const TextStyle(color: AjplColors.textPrimary, fontSize: 15)),
        content: Text(content,
            style: const TextStyle(
                color: AjplColors.textSecondary, fontSize: 12, height: 1.6)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消', style: TextStyle(color: AjplColors.textMuted)),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(okLabel,
                style: const TextStyle(color: AjplColors.amethystBright)),
          ),
        ],
      ),
    );
  }

  /// 返回 cancel / anyway / install
  Future<String?> _askShaderSetup(String? mcVersion, String? loader) {
    final vanilla = loader == null;
    final needForge = loader == 'forge';
    final modName = needForge ? 'Oculus' : 'Iris';
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AjplColors.bgSurface,
        title: Row(
          children: [
            const Icon(Icons.wb_sunny_rounded,
                color: AjplColors.statusWarn, size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Text(vanilla ? '该游戏是原版，装不了光影' : '该游戏还没有光影加载模组',
                  style: const TextStyle(
                      color: AjplColors.textPrimary, fontSize: 15)),
            ),
          ],
        ),
        content: Text(
          vanilla
              ? '光影包只是着色器文件，必须有 Iris（Fabric/Quilt）或 Oculus（Forge）这类'
                  '模组才能渲染，而它们本身又要求游戏先装模组加载器。\n'
                  '这个版本目前检测不到 Fabric / Forge / NeoForge / Quilt 加载器，'
                  '此时下载的光影包不会生效。'
              : '光影包本身不包含渲染功能，需要 $modName（或 OptiFine）才能生效。\n'
                  '当前 mods 目录里没有检测到 iris / oculus / optifine。\n'
                  '要我先帮你装 $modName${mcVersion == null ? '' : '（$mcVersion）'} 吗？',
          style: const TextStyle(
              color: AjplColors.textSecondary, fontSize: 12, height: 1.65),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop('cancel'),
            child: const Text('取消', style: TextStyle(color: AjplColors.textMuted)),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop('anyway'),
            child: const Text('只下光影', style: TextStyle(color: AjplColors.textSecondary)),
          ),
          if (!vanilla)
            TextButton(
              onPressed: () => Navigator.of(ctx).pop('install'),
              child: Text('安装 $modName',
                  style: const TextStyle(color: AjplColors.amethystBright)),
            ),
        ],
      ),
    );
  }

  bool _hasShaderLoader(String gameDir) {
    final dir = Directory('$gameDir\\mods');
    if (!dir.existsSync()) return false;
    for (final f in dir.listSync()) {
      if (f is! File) continue;
      final n = f.path.split(Platform.pathSeparator).last.toLowerCase();
      if (!n.endsWith('.jar')) continue;
      if (n.contains('iris') || n.contains('oculus') || n.contains('optifine')) {
        return true;
      }
    }
    return false;
  }

  Future<bool> _installShaderLoader(
    McInstance target,
    String? mcVersion,
    String? loader,
  ) async {
    final needForge = loader == 'forge';
    final slug = needForge ? 'oculus' : 'iris';
    final name = needForge ? 'Oculus' : 'Iris';
    final tries = <String>[
      if (loader != null) loader,
      if (loader != 'fabric') 'fabric',
    ];
    List<ModrinthVersion> found = <ModrinthVersion>[];
    for (final l in tries) {
      try {
        found = await _api.versions(slug, gameVersion: mcVersion, loader: l);
      } catch (_) {
        found = <ModrinthVersion>[];
      }
      if (found.isNotEmpty) break;
    }
    if (!mounted) return false;
    if (found.isEmpty) {
      _snack('没找到适配该游戏版本的 $name，请手动安装光影加载模组', error: true);
      return false;
    }
    final v = found.first;
    final f = v.primaryFile;
    if (f == null) {
      _snack('$name 该版本没有可用文件', error: true);
      return false;
    }
    final loadersDir = '${_gameDirOf(target)}\\mods';
    ensureDir(loadersDir);
    final ok = await _downloadWithProgress(
      '正在安装 $name ${v.versionNumber}',
      f,
      File('$loadersDir\\${f.filename}'),
    );
    if (!mounted) return ok;
    if (ok) _snack('已安装 $name ${v.versionNumber} 到 $loadersDir');
    return ok;
  }

  /// 该实例实际的游戏目录（版本隔离时为 versions/<版本>）
  String _gameDirOf(McInstance i) => gameDirOf(_mcDirPath, i.version);

  String? _mcVersionOf(McInstance i) => _resolveMcVersion(i.version);

  String? _resolveMcVersion(String id, [int depth = 0]) {
    final json = _readVersionJson(id);
    if (json == null) return normalizeMcVersion(id);
    final parent = json['inheritsFrom'] as String?;
    if (parent != null && parent.isNotEmpty && depth < 5) {
      return _resolveMcVersion(parent, depth + 1);
    }
    return normalizeMcVersion(json['id'] as String? ?? id);
  }

  Map<String, dynamic>? _readVersionJson(String id) {
    final f = File('${_mcDirPath}\\versions\\$id\\$id.json');
    if (!f.existsSync()) return null;
    try {
      final raw = jsonDecode(f.readAsStringSync());
      return raw is Map<String, dynamic> ? raw : null;
    } catch (_) {
      return null;
    }
  }

  String? _loaderOf(McInstance i) {
    var id = i.version;
    var json = _readVersionJson(id);
    var depth = 0;
    while (json != null && depth < 5) {
      final libs = json['libraries'];
      if (libs is List) {
        for (final l in libs) {
          final entry = (l is Map ? (l['name'] ?? '') : '').toString().toLowerCase();
          if (entry.contains('neoforge')) return 'neoforge';
          if (entry.contains('quilt-loader')) return 'quilt';
          if (entry.contains('fabric-loader')) return 'fabric';
          if (entry.contains('forge')) return 'forge';
        }
      }
      final parent = json['inheritsFrom'] as String?;
      if (parent == null || parent.isEmpty) break;
      id = parent;
      json = _readVersionJson(id);
      depth++;
    }
    return null;
  }

  /// 返回 null=取消；''=游戏根目录 datapacks；否则为存档名
  /// [gameDir] 传该实例实际游戏目录，版本隔离时存档在 versions/<版本>/saves
  Future<String?> _pickWorld(String gameDir) async {
    final savesDir = Directory('$gameDir\\saves');
    final worlds = savesDir.existsSync()
        ? savesDir
            .listSync()
            .whereType<Directory>()
            .map((d) => d.path.split(Platform.pathSeparator).last)
            .toList()
        : <String>[];
    String choice = worlds.isEmpty ? '' : worlds.first;
    return showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          backgroundColor: AjplColors.bgSurface,
          title: const Text('选择数据包安装位置',
              style: TextStyle(color: AjplColors.textPrimary, fontSize: 15)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                worlds.isEmpty
                    ? '没有检测到存档, 将放到游戏根目录 datapacks（需要手动移动进存档）。'
                    : '数据包必须放进某个存档的 datapacks 目录才生效。',
                style: const TextStyle(color: AjplColors.textMuted, fontSize: 11.5, height: 1.5),
              ),
              const SizedBox(height: 12),
              if (worlds.isNotEmpty)
                DropdownButtonFormField<String>(
                  value: choice,
                  dropdownColor: AjplColors.bgElevated,
                  style: const TextStyle(color: AjplColors.textPrimary, fontSize: 12),
                  decoration: const InputDecoration(
                    filled: true,
                    fillColor: AjplColors.bgCard,
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                  items: worlds
                      .map((w) => DropdownMenuItem<String>(value: w, child: Text(w)))
                      .toList(),
                  onChanged: (v) => setLocal(() => choice = v ?? choice),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(null),
              child: const Text('取消', style: TextStyle(color: AjplColors.textMuted)),
            ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(choice),
              child: const Text('确定', style: TextStyle(color: AjplColors.amethystBright)),
            ),
          ],
        ),
      ),
    );
  }

  void _snack(String text, {bool error = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(text, style: const TextStyle(fontSize: 12)),
        backgroundColor: error ? AjplColors.statusError : AjplColors.bgElevated,
        duration: Duration(seconds: error ? 6 : 3),
      ),
    );
  }
}

TextStyle get _labelStyle =>
    const TextStyle(color: AjplColors.textSecondary, fontSize: 12);

class _NavTile extends StatelessWidget {
  const _NavTile({required this.item, required this.selected, required this.onTap});

  final _NavItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final muted = item.type == null;
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Material(
        color: selected ? AjplColors.amethyst.withOpacity(0.14) : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
            child: Row(
              children: [
                Icon(
                  item.icon,
                  size: 17,
                  color: selected
                      ? AjplColors.amethystBright
                      : (muted ? AjplColors.textMuted : AjplColors.lavender),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    item.label,
                    style: TextStyle(
                      color: selected
                          ? AjplColors.amethystBright
                          : (muted ? AjplColors.textMuted : AjplColors.textSecondary),
                      fontSize: 12.5,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                ),
                if (muted)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                    decoration: BoxDecoration(
                      color: AjplColors.statusWarn.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: const Text('待开发',
                        style: TextStyle(color: AjplColors.statusWarn, fontSize: 8.5)),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ResultTile extends StatefulWidget {
  const _ResultTile({required this.project, this.zhName, required this.onTap});

  final ModrinthProject project;
  final String? zhName;
  final VoidCallback onTap;

  @override
  State<_ResultTile> createState() => _ResultTileState();
}

class _ResultTileState extends State<_ResultTile> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.project;
    final zh = widget.zhName;
    final hasZh = zh != null && zh.trim().isNotEmpty;
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Material(
        color: _hover ? AjplColors.bgCard : AjplColors.bgSurface,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          onTap: widget.onTap,
          borderRadius: BorderRadius.circular(10),
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: _hover ? AjplColors.amethyst.withOpacity(0.55) : AjplColors.border,
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _ProjectIcon(url: p.iconUrl, letter: p.title),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              hasZh ? zh : p.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: AjplColors.textPrimary,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          if (p.author != null)
                            Text('by ${p.author}',
                                style: const TextStyle(
                                    color: AjplColors.textMuted, fontSize: 10)),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        p.description,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            color: AjplColors.textSecondary, fontSize: 11.5),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          const Icon(Icons.download_rounded,
                              size: 11, color: AjplColors.lavender),
                          const SizedBox(width: 3),
                          Text(formatCount(p.downloads),
                              style: const TextStyle(
                                  color: AjplColors.textMuted, fontSize: 10)),
                          const SizedBox(width: 10),
                          const Icon(Icons.schedule_rounded,
                              size: 11, color: AjplColors.lavender),
                          const SizedBox(width: 3),
                          Text(formatRelative(p.updated),
                              style: const TextStyle(
                                  color: AjplColors.textMuted, fontSize: 10)),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Wrap(
                              spacing: 4,
                              children: [
                                for (final c in p.categories.take(4))
                                  Container(
                                    padding:
                                        const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                    decoration: BoxDecoration(
                                      color: AjplColors.bgElevated,
                                      borderRadius: BorderRadius.circular(3),
                                    ),
                                    child: Text(c,
                                        style: const TextStyle(
                                            color: AjplColors.textMuted, fontSize: 9)),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right_rounded,
                    color: AjplColors.textMuted, size: 18),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ProjectIcon extends StatelessWidget {
  const _ProjectIcon({required this.url, required this.letter});

  final String? url;
  final String letter;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: AjplColors.bgCard,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: AjplColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: url == null || url!.isEmpty
          ? Center(
              child: Text(
                letter.isEmpty ? '?' : letter.substring(0, 1).toUpperCase(),
                style: const TextStyle(
                    color: AjplColors.amethystBright,
                    fontSize: 18,
                    fontWeight: FontWeight.w700),
              ),
            )
          : Image.network(
              url!,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => const Icon(Icons.extension_rounded,
                  color: AjplColors.amethystDim, size: 20),
            ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({required this.label, this.onTap, this.primary = false});

  final String label;
  final VoidCallback? onTap;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return Opacity(
      opacity: enabled ? 1 : 0.45,
      child: Material(
        color: primary ? AjplColors.amethyst.withOpacity(0.22) : AjplColors.bgCard,
        borderRadius: BorderRadius.circular(7),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(7),
          child: Container(
            height: 32,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(7),
              border: Border.all(
                color: primary ? AjplColors.amethyst : AjplColors.border,
              ),
            ),
            child: Text(
              label,
              style: TextStyle(
                color: primary ? AjplColors.amethystBright : AjplColors.textSecondary,
                fontSize: 12,
                fontWeight: primary ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

Widget _dropdown<T>({
  required T value,
  required Map<String, String> items,
  required ValueChanged<T?> onChanged,
  double? width,
  bool enabled = true,
  String? initialLabel,
}) {
  return SizedBox(
    width: width,
    child: Container(
      height: 32,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: AjplColors.bgCard,
        borderRadius: BorderRadius.circular(7),
        border: Border.all(color: AjplColors.border),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: (value is String) ? (value as String) : null,
          isExpanded: true,
          isDense: true,
          dropdownColor: AjplColors.bgElevated,
          iconSize: 16,
          iconEnabledColor: AjplColors.lavender,
          style: TextStyle(
            color: enabled ? AjplColors.textSecondary : AjplColors.textMuted,
            fontSize: 12,
          ),
          hint: initialLabel == null
              ? null
              : Text(initialLabel,
                  style: const TextStyle(color: AjplColors.textSecondary, fontSize: 12)),
          items: items.entries
              .map((e) => DropdownMenuItem<String>(
                    value: e.key,
                    child: Text(e.value, overflow: TextOverflow.ellipsis),
                  ))
              .toList(),
          onChanged: enabled
              ? (v) {
                  if (v == null) {
                    onChanged(null);
                    return;
                  }
                  if (T == String) {
                    onChanged(v as T);
                  } else {
                    onChanged((v.isEmpty ? null : v) as T?);
                  }
                }
              : null,
        ),
      ),
    ),
  );
}

class _ProjectDialog extends StatefulWidget {
  const _ProjectDialog({
    required this.project,
    required this.loader,
    required this.type,
    required this.typeLabel,
    required this.instances,
    required this.initialTarget,
    required this.mcDir,
    required this.mcOf,
    required this.loaderOf,
    this.zhName,
    this.mcmodUrl,
  });

  final ModrinthProject project;
  final String? loader;
  final String type;
  final String typeLabel;
  final List<McInstance> instances;
  final McInstance? initialTarget;
  final String mcDir;
  final String? Function(McInstance) mcOf;
  final String? Function(McInstance) loaderOf;

  /// MC百科的中文名 / 词条地址（可为空）
  final String? zhName;
  final String? mcmodUrl;

  @override
  State<_ProjectDialog> createState() => _ProjectDialogState();
}

class _ProjectDialogState extends State<_ProjectDialog> {
  List<ModrinthVersion> _versions = <ModrinthVersion>[];
  bool _loading = true;
  String? _error;
  String? _mc;
  String? _targetId;

  /// 版本通道筛选：all / release / preview
  String _channel = 'all';

  /// 列表页没查到中文名时，详情页自己补一次
  McmodHit? _hit;

  String? get _zhName {
    final z = widget.zhName;
    if (z != null && z.trim().isNotEmpty) return z;
    final h = _hit;
    return (h != null && h.zh.isNotEmpty) ? h.zh : null;
  }

  String? get _mcmodUrl {
    final u = widget.mcmodUrl;
    if (u != null && u.isNotEmpty) return u;
    final url = _hit?.url;
    if (url != null && url.isNotEmpty) return url;
    // 没有词条时也给一个搜索结果链接，保证「打开 MC 百科」始终可用
    return _mcmodApi.browseUrl(widget.project.title);
  }

  McmodService get _mcmodApi => context.read<McmodService>();

  @override
  void initState() {
    super.initState();
    _targetId = widget.initialTarget?.id ??
        (widget.instances.isNotEmpty ? widget.instances.first.id : null);
    _load();
    if (widget.mcmodUrl == null) unawaited(_loadMcmod());
  }

  Future<void> _loadMcmod() async {
    try {
      final hit = await context
          .read<McmodService>()
          .matchProject(widget.project.title, slug: widget.project.slug);
      if (hit == null || !mounted) return;
      setState(() => _hit = hit);
    } catch (_) {}
  }

  McInstance? get _target {
    if (widget.instances.isEmpty) return null;
    return widget.instances.firstWhere(
      (e) => e.id == _targetId,
      orElse: () => widget.instances.first,
    );
  }

  String? get _targetLoader {
    final t = _target;
    return t == null ? null : widget.loaderOf(t);
  }

  /// 只有 mod / 整合包需要判断加载器；资源包、光影包、数据包不看加载器
  bool get _checkLoader => widget.type == 'mod' || widget.type == 'modpack';

  /// 该文件能不能被目标游戏的加载器加载
  bool _loaderMismatch(ModrinthVersion v) {
    if (!_checkLoader) return false;
    final have = _targetLoader;
    if (have == null || v.loaders.isEmpty) return false;
    return !v.loaders.map((e) => e.toLowerCase()).contains(have);
  }

  Future<void> _load() async {
    try {
      final list = await context.read<ModrinthService>().versions(
            widget.project.id,
            loader: widget.loader,
          );
      if (!mounted) return;
      setState(() {
        _versions = list;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '$e';
        _loading = false;
      });
    }
  }

  /// 下拉里只放纯数字版本号（26.4 / 1.21.1 / 1.20.4），
  /// 快照（24w14a）、预发布（1.21.1-rc1）、带加载器后缀的都排除
  static final RegExp _cleanVer = RegExp(r'^\d+\.\d+(\.\d+)?$');

  List<String> get _mcOptions {
    final set = <String>{};
    for (final v in _versions) {
      for (final g in v.gameVersions) {
        final n = normalizeMcVersion(g);
        if (_cleanVer.hasMatch(n)) set.add(n);
      }
    }
    return set.toList()..sort(_mcDesc);
  }

  int _mcDesc(String a, String b) {
    final pa = a.split('.');
    final pb = b.split('.');
    for (var i = 0; i < 4; i++) {
      final x = i < pa.length
          ? (int.tryParse(pa[i].replaceAll(RegExp(r'\D'), '')) ?? 0)
          : 0;
      final y = i < pb.length
          ? (int.tryParse(pb[i].replaceAll(RegExp(r'\D'), '')) ?? 0)
          : 0;
      if (x != y) return y - x;
    }
    return b.compareTo(a);
  }

  String get _url {
    final t = widget.project.projectType;
    var seg = 'mod';
    if (t == 'modpack') {
      seg = 'modpack';
    } else if (t == 'resourcepack') {
      seg = 'resourcepack';
    } else if (t == 'shaderpack') {
      seg = 'shader';
    } else if (t == 'datapack') {
      seg = 'datapack';
    }
    return 'https://modrinth.com/$seg/${widget.project.slug}';
  }

  Future<void> _openSite() async {
    try {
      final ok = await launchUrl(Uri.parse(_url),
          mode: LaunchMode.externalApplication);
      if (!ok) _toast('打不开浏览器，链接已复制');
    } catch (_) {
      _toast('打不开浏览器，链接已复制');
    }
    await Clipboard.setData(ClipboardData(text: _url));
  }

  Future<void> _openMcmod() async {
    final url = _mcmodUrl;
    if (url == null || url.isEmpty) return;
    try {
      final ok = await launchUrl(Uri.parse(url),
          mode: LaunchMode.externalApplication);
      if (!ok) _toast('打不开浏览器，链接已复制');
    } catch (_) {
      _toast('打不开浏览器，链接已复制');
    }
    await Clipboard.setData(ClipboardData(text: url));
  }

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg, style: const TextStyle(fontSize: 12)),
        backgroundColor: AjplColors.bgElevated,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Widget _meta(IconData icon, String text) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 11, color: AjplColors.lavender),
        const SizedBox(width: 3),
        Text(text,
            style: const TextStyle(color: AjplColors.textMuted, fontSize: 10.5)),
      ],
    );
  }

  Widget _header(ModrinthProject p) {
    final zh = _zhName;
    final hasZh = zh != null && zh.trim().isNotEmpty;
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 16, 12, 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _ProjectIcon(url: p.iconUrl, letter: p.title),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  hasZh ? zh : p.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      color: AjplColors.textPrimary,
                      fontSize: 15,
                      fontWeight: FontWeight.w700),
                ),
                if (hasZh)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      p.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          color: AjplColors.lavender, fontSize: 10.5),
                    ),
                  ),
                const SizedBox(height: 5),
                Text(
                  p.description,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      color: AjplColors.textSecondary,
                      fontSize: 11.5,
                      height: 1.5),
                ),
                const SizedBox(height: 9),
                Wrap(
                  spacing: 14,
                  runSpacing: 5,
                  children: [
                    _meta(Icons.tag_rounded, '全版本'),
                    _meta(Icons.download_rounded, '${formatCount(p.downloads)} 次下载'),
                    _meta(Icons.schedule_rounded, '更新 ${formatRelative(p.updated)}'),
                    _meta(Icons.public_rounded, 'Modrinth'),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    _ActionButton(label: '转到 Modrinth', onTap: _openSite),
                    if (_mcmodUrl != null && _mcmodUrl!.isNotEmpty) ...[
                      const SizedBox(width: 10),
                      _ActionButton(label: '打开 MC 百科', onTap: _openMcmod),
                    ],
                    const SizedBox(width: 10),
                    _ActionButton(
                      label: '复制名称',
                      onTap: () async {
                        await Clipboard.setData(ClipboardData(text: p.title));
                        _toast('已复制项目名');
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.close_rounded,
                size: 18, color: AjplColors.textMuted),
          ),
        ],
      ),
    );
  }

  List<ModrinthVersion> _visible() {
    if (_mc == null) {
      final all = List<ModrinthVersion>.from(_versions);
      all.sort((a, b) => (b.published ?? DateTime(2000))
          .compareTo(a.published ?? DateTime(2000)));
      return all;
    }
    final list = _versions.where((v) {
      final hit = v.gameVersions.any((g) => normalizeMcVersion(g) == _mc);
      if (!hit) return false;
      if (_channel == 'release' && v.versionType != 'release') return false;
      if (_channel == 'preview' && v.versionType == 'release') return false;
      return true;
    }).toList();
    list.sort((a, b) => (b.published ?? DateTime(2000))
        .compareTo(a.published ?? DateTime(2000)));
    return list;
  }

  String get _channelLabel {
    switch (_channel) {
      case 'release':
        return '正式版';
      case 'preview':
        return '预览版';
      default:
        return '全部通道';
    }
  }

  Widget _filters() {
    final opts = _mcOptions;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      child: Row(
        children: [
          Expanded(
            child: _DropdownField(
              hint: '游戏版本',
              value: _mc ?? '全部版本',
              items: ['全部版本', ...opts],
              onPick: (v) => setState(() {
                _mc = v == '全部版本' ? null : v;
                if (_mc == null) _channel = 'all';
              }),
            ),
          ),
          // 没选具体版本时不显示通道筛选，避免两个条件互相打架
          if (_mc != null) ...[
            const SizedBox(width: 10),
            Expanded(
              child: _DropdownField(
                hint: '版本通道',
                value: _channelLabel,
                items: const ['全部通道', '正式版', '预览版'],
                onPick: (v) => setState(() {
                  _channel = v == '正式版'
                      ? 'release'
                      : (v == '预览版' ? 'preview' : 'all');
                }),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _versionRow(ModrinthVersion v, String style) {
    final file = v.primaryFile;
    final showFile = style.contains('文件名');
    final loaders = v.loaders.join('/');
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 12, 10),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AjplColors.bgCard,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              v.loaders.isEmpty || v.loaders.first.isEmpty
                  ? '?'
                  : v.loaders.first.substring(0, 1).toUpperCase(),
              style: const TextStyle(
                  color: AjplColors.amethystBright,
                  fontSize: 13,
                  fontWeight: FontWeight.w700),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  v.name.isNotEmpty ? v.name : v.versionNumber,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      color: AjplColors.textPrimary,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 3),
                Text(
                  '${formatBytes(file?.size ?? 0)} · 下载 ${formatCount(v.downloads)} 次'
                  ' · ${formatRelative(v.published)}'
                  '${loaders.isEmpty ? '' : ' · $loaders'}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      color: AjplColors.textMuted, fontSize: 10.5),
                ),
                if (showFile && file != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      file.filename,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          color: AjplColors.lavender, fontSize: 10),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          if (v.isPrerelease) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
              decoration: BoxDecoration(
                color: AjplColors.amethyst.withOpacity(0.16),
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: AjplColors.amethyst.withOpacity(0.5)),
              ),
              child: Text(
                v.channelLabel,
                style: const TextStyle(
                    color: AjplColors.amethystBright, fontSize: 9.5),
              ),
            ),
            const SizedBox(width: 8),
          ],
          if (_loaderMismatch(v)) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
              decoration: BoxDecoration(
                color: AjplColors.statusError.withOpacity(0.10),
                borderRadius: BorderRadius.circular(4),
                border: Border.all(
                  color: AjplColors.statusError.withOpacity(0.45),
                ),
              ),
              child: const Text(
                '此加载器不符合',
                style: TextStyle(color: AjplColors.statusError, fontSize: 9.5),
              ),
            ),
            const SizedBox(width: 8),
          ],
          _ActionButton(
            label: '下载',
            primary: true,
            onTap: () => Navigator.of(context).pop(_InstallPick(v, _target)),
          ),
        ],
      ),
    );
  }

  Widget _body(String style) {
    final items = _visible();
    if (items.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(28),
        child: Text('该条件下没有可用版本',
            style: TextStyle(color: AjplColors.textMuted, fontSize: 12)),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
      itemCount: items.length,
      itemBuilder: (context, i) {
        final v = items[i];
        return Container(
          margin: const EdgeInsets.only(bottom: 8),
          decoration: BoxDecoration(
            color: AjplColors.bgSurface,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: AjplColors.border),
          ),
          child: _versionRow(v, style),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.project;
    final style = context.watch<LauncherSettings>().modManageStyle;
    return Dialog(
      backgroundColor: AjplColors.bgVoid,
      insetPadding: const EdgeInsets.symmetric(horizontal: 36, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680, maxHeight: 660),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _header(p),
            const Divider(height: 1, color: AjplColors.divider),
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
                child: SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor:
                        AlwaysStoppedAnimation<Color>(AjplColors.amethystBright),
                  ),
                ),
              )
            else if (_error != null)
              Padding(
                padding: const EdgeInsets.all(20),
                child: Text(_error!,
                    style: const TextStyle(
                        color: AjplColors.statusError, fontSize: 11.5)),
              )
            else ...[
              _filters(),
              const Divider(height: 1, color: AjplColors.divider),
              Flexible(child: _body(style)),
            ],
          ],
        ),
      ),
    );
  }
}

/// 详情页的选择结果：要下载的文件 + 目标游戏版本
class _InstallPick {
  const _InstallPick(this.version, this.target);

  final ModrinthVersion version;
  final McInstance? target;
}

class _ProgressDialog extends StatelessWidget {
  const _ProgressDialog({
    required this.title,
    required this.progress,
    required this.message,
  });

  final String title;
  final ValueNotifier<double> progress;
  final ValueNotifier<String> message;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: AjplColors.bgSurface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: SizedBox(
        width: 360,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      color: AjplColors.textPrimary,
                      fontSize: 13,
                      fontWeight: FontWeight.w600)),
              const SizedBox(height: 14),
              ValueListenableBuilder<double>(
                valueListenable: progress,
                builder: (_, value, __) => ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: value <= 0 ? null : value,
                    minHeight: 6,
                    backgroundColor: AjplColors.bgCard,
                    valueColor:
                        const AlwaysStoppedAnimation<Color>(AjplColors.amethystBright),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              ValueListenableBuilder<String>(
                valueListenable: message,
                builder: (_, value, __) => Text(value,
                    style: const TextStyle(color: AjplColors.textMuted, fontSize: 11)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 详情页顶部的下拉筛选框
class _DropdownField extends StatelessWidget {
  const _DropdownField({
    required this.hint,
    required this.value,
    required this.items,
    required this.onPick,
  });

  final String hint;
  final String value;
  final List<String> items;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<String>(
      tooltip: hint,
      color: AjplColors.bgElevated,
      position: PopupMenuPosition.under,
      onSelected: onPick,
      itemBuilder: (context) => [
        for (final it in items)
          PopupMenuItem<String>(
            value: it,
            height: 36,
            child: Text(
              it,
              style: TextStyle(
                fontSize: 12,
                color: it == value
                    ? AjplColors.amethystBright
                    : AjplColors.textSecondary,
                fontWeight: it == value ? FontWeight.w700 : FontWeight.w400,
              ),
            ),
          ),
      ],
      child: Container(
        height: 34,
        padding: const EdgeInsets.symmetric(horizontal: 11),
        decoration: BoxDecoration(
          color: AjplColors.bgCard,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: AjplColors.border),
        ),
        child: Row(
          children: [
            Text('$hint ',
                style:
                    const TextStyle(color: AjplColors.textMuted, fontSize: 10.5)),
            Expanded(
              child: Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    color: AjplColors.textPrimary,
                    fontSize: 12,
                    fontWeight: FontWeight.w600),
              ),
            ),
            const Icon(Icons.expand_more_rounded,
                size: 16, color: AjplColors.lavender),
          ],
        ),
      ),
    );
  }
}
