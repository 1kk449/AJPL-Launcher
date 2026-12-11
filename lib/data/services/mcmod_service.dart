import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart' show rootBundle;

import 'log_store.dart';

/// MC百科（mcmod.cn）搜到的一条结果
class McmodHit {
  const McmodHit({
    required this.zh,
    required this.en,
    required this.url,
    required this.summary,
  });

  /// 中文名（可能是空字符串）
  final String zh;

  /// 英文名 / 原名
  final String en;

  /// 百科词条地址
  final String url;

  /// 词条摘要（纯文本，截断）
  final String summary;

  String get displayName => zh.isNotEmpty ? zh : en;
}

/// MC百科没有公开 API，这里用搜索页解析的方式拿中文名 / 词条地址。
/// 只做「展示 + 跳转」，不下载文件（百科本身不托管 jar）。
class McmodService {
  McmodService(this._log);

  final LogStore _log;
  final Map<String, List<McmodHit>> _cache = <String, List<McmodHit>>{};
  final Map<String, Future<List<McmodHit>>> _inflight =
      <String, Future<List<McmodHit>>>{};
  DateTime _lastRequest = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _cooldownUntil = DateTime.fromMillisecondsSinceEpoch(0);

  /// 复用同一个 HttpClient，保持长连接（每次新建连接握手要 6~20 秒）
  late final HttpClient _client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 6)
    ..idleTimeout = const Duration(seconds: 60)
    ..userAgent = _ua;

  static const String _ua =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/120.0 Safari/537.36';
  static const String _searchBase = 'https://search.mcmod.cn/s';

  static final RegExp _itemRe =
      RegExp(r'<div class="result-item">(.*?)<div class="foot">', dotAll: true);
  static final RegExp _headRe = RegExp(r'<div class="head">(.*?)<div class="body">', dotAll: true);
  static final RegExp _bodyRe = RegExp(r'<div class="body">(.*?)</div>', dotAll: true);
  static final RegExp _linkRe = RegExp(
      r'<a[^>]*href="(https://www\.mcmod\.cn/class/\d+\.html)"[^>]*>(.*?)</a>',
      dotAll: true);
  static final RegExp _cjkRe = RegExp(r'[\u4e00-\u9fff]');

  /// 关键词里是否含中文
  static bool hasChinese(String text) => _cjkRe.hasMatch(text);

  /// 内置常用模组中文名字典（英文名 → 中文名 + 百科词条 id），
  /// 让列表不用等网络就能显示中文。
  final Map<String, McmodHit> _local = <String, McmodHit>{};
  bool _localLoaded = false;

  Future<void> preload() async {
    if (_localLoaded) return;
    _localLoaded = true;
    try {
      final raw = await rootBundle.loadString('assets/data/mod_names_zh.json');
      final map = jsonDecode(raw) as Map<String, dynamic>;
      for (final e in map.entries) {
        final v = e.value as Map<String, dynamic>;
        final zh = (v['zh'] as String?) ?? '';
        final id = (v['id'] as String?) ?? '';
        if (zh.isEmpty || id.isEmpty) continue;
        _local[_norm(e.key)] = McmodHit(
          zh: zh,
          en: e.key,
          url: 'https://www.mcmod.cn/class/$id.html',
          summary: '',
        );
      }
      _log.debug('[MC百科] 内置中文名字典 ${_local.length} 条');
    } catch (e) {
      _log.debug('[MC百科] 读取内置字典失败: $e');
    }
  }

  /// 同步查内置字典（调用前要先 preload 过）
  McmodHit? localFor(String title) => _local[_norm(title)];

  /// 没有词条时也能打开百科：退化成站内搜索链接（不需要应用联网）
  String browseUrl(String title) {
    final local = localFor(title);
    if (local != null && local.url.isNotEmpty) return local.url;
    return '$_searchBase?key=${Uri.encodeComponent(title)}';
  }

  /// 搜索 MC百科（带缓存 + 最小请求间隔，避免被限流）
  Future<List<McmodHit>> search(String key) {
    final k = key.trim();
    if (k.isEmpty) return Future<List<McmodHit>>.value(<McmodHit>[]);
    final cached = _cache[k];
    if (cached != null) return Future<List<McmodHit>>.value(cached);
    final running = _inflight[k];
    if (running != null) return running;

    final future = _doSearch(k).whenComplete(() => _inflight.remove(k));
    _inflight[k] = future;
    return future;
  }

  /// 诊断开关：暂时关掉联网查询，验证崩溃是否来自 MC百科 HTTP
  static const bool enableOnlineLookup = false;

  Future<List<McmodHit>> _doSearch(String key) async {
    if (!enableOnlineLookup) return <McmodHit>[];
    if (DateTime.now().isBefore(_cooldownUntil)) {
      return <McmodHit>[];
    }
    final since = DateTime.now().difference(_lastRequest);
    if (since < const Duration(milliseconds: 350)) {
      await Future<void>.delayed(
        const Duration(milliseconds: 350) - since,
      );
    }
    _lastRequest = DateTime.now();
    final uri = Uri.parse(_searchBase)
        .replace(queryParameters: <String, String>{'key': key});
    final body = await _get(uri);
    if (body == null) {
      _log.debug('[MC百科] 搜索失败: $key');
      return <McmodHit>[];
    }
    // 百科限流页：不缓存，并冷却一段时间，避免越刷越被封
    if (body.contains('搜索太频繁')) {
      _cooldownUntil = DateTime.now().add(const Duration(seconds: 45));
      _log.debug('[MC百科] 被限流，冷却 45 秒');
      return <McmodHit>[];
    }
    final hits = parseSearchHtml(body);
    _cache[key] = hits;
    _log.debug('[MC百科] "$key" 命中 ${hits.length} 条（${body.length} 字节）');
    return hits;
  }

  /// 用 Modrinth 的标题 / slug 去百科找对应词条（先查内置字典，再走网络）
  Future<McmodHit?> matchProject(String title, {String? slug}) async {
    await preload();
    final local = localFor(title);
    if (local != null) return local;
    final hits = await search(title);
    if (hits.isEmpty) return null;
    final t = _norm(title);
    final s = _norm(slug ?? '');
    for (final h in hits) {
      final e = _norm(h.en);
      if (e.isEmpty) continue;
      if (e == t || (s.isNotEmpty && e == s)) return h;
    }
    for (final h in hits) {
      final e = _norm(h.en);
      if (e.isEmpty) continue;
      if (t.length > 3 && (e.contains(t) || t.contains(e))) return h;
      if (s.length > 3 && (e.contains(s) || s.contains(e))) return h;
    }
    return null;
  }

  /// 中文关键词 → 英文名（用于把中文搜索转成 Modrinth 能搜的词）
  Future<String?> englishFor(String chineseKeyword) async {
    final hits = await search(chineseKeyword);
    if (hits.isEmpty) return null;
    for (final h in hits) {
      if (h.en.isNotEmpty && _norm(h.en) != _norm(chineseKeyword)) return h.en;
    }
    return null;
  }

  Future<String?> _get(Uri uri) async {
    try {
      final req = await _client.getUrl(uri);
      req.headers.set('Accept-Language', 'zh-CN,zh;q=0.9');
      final res = await req.close().timeout(const Duration(seconds: 10));
      if (res.statusCode != 200) {
        await res.drain<void>();
        _log.debug('[MC百科] HTTP ${res.statusCode}: $uri');
        return null;
      }
      final bytes = <int>[];
      await for (final chunk in res.timeout(const Duration(seconds: 10))) {
        bytes.addAll(chunk);
      }
      return utf8.decode(bytes, allowMalformed: true);
    } catch (e) {
      _log.debug('[MC百科] 请求异常: $e');
      return null;
    }
  }

  static String _norm(String s) =>
      s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

  /// 解析搜索结果页 HTML（独立出来便于测试）
  static List<McmodHit> parseSearchHtml(String html) {
    final out = <McmodHit>[];
    for (final m in _itemRe.allMatches(html)) {
      final item = m.group(1) ?? '';
      final head = _headRe.firstMatch(item)?.group(1) ?? '';
      final bodyRaw = _bodyRe.firstMatch(item)?.group(1) ?? '';
      final link = _linkRe.firstMatch(head);
      if (link == null) continue;
      final url = link.group(1)!.replaceFirst('https://www.mcmod.cn', 'https://www.mcmod.cn');
      final rawTitle = _clean(link.group(2) ?? '');
      if (rawTitle.isEmpty) continue;

      String zh = '';
      String en = rawTitle;
      final paren = RegExp(r'\(([^()]+)\)').firstMatch(rawTitle);
      if (paren != null) {
        final inside = paren.group(1)!.trim();
        final outside = rawTitle.replaceRange(paren.start, paren.end, '').trim();
        en = inside;
        zh = outside;
        if (!_cjkRe.hasMatch(zh)) {
          zh = '';
          en = rawTitle;
        }
      } else if (!_cjkRe.hasMatch(rawTitle)) {
        zh = '';
      } else {
        zh = rawTitle;
        en = rawTitle;
      }
      final summary = _clean(bodyRaw);
      out.add(McmodHit(
        zh: zh,
        en: en,
        url: url,
        summary: summary.length > 180 ? '${summary.substring(0, 180)}…' : summary,
      ));
    }
    return out;
  }

  static String _clean(String html) {
    var s = html
        .replaceAll(RegExp(r'<script[\s\S]*?<\/script>'), '')
        .replaceAll(RegExp(r'<style[\s\S]*?<\/style>'), '')
        .replaceAll(RegExp(r'<[^>]+>'), ' ')
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&emsp;', ' ')
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll(RegExp(r'&#(\d+);'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return s;
  }
}
