import 'package:ajpl_launcher/data/services/mcmod_service.dart';
import 'package:flutter_test/flutter_test.dart';

const String _sample = '''
<div class="search-result-list">
  <div class="result-item"><div class="head"><div class="class-category"><ul><li><a class="c_24" href="//www.mcmod.cn/class/category/24-1.html"></a></li></ul></div><a target="_blank" href="https://www.mcmod.cn/class/2785.html">钠 (<em>Sodium</em>)</a></div><div class="body">[h1=概述]<em>Sodium</em> 是适用于 MC 1.16+ 的优化模组，<b>大幅</b>提升渲染性能。</div><div class="foot"><span>地址</span></div></div>
  <div class="result-item"><div class="head"><a target="_blank" href="https://www.mcmod.cn/class/3701.html">钠 · 扩展 (<em>Sodium</em> Extra)</a></div><div class="body">拓展模组，把 OptiFine 的选项带到钠里。</div><div class="foot"><span>地址</span></div></div>
  <div class="result-item"><div class="head"><a target="_blank" href="https://www.mcmod.cn/class/2400.html">机械动力 (<em>Create</em>)</a></div><div class="body">大型科技向模组。</div><div class="foot"></div></div>
  <div class="result-item"><div class="head"><a target="_blank" href="https://www.mcmod.cn/class/9999.html">Fabric API</a></div><div class="body">基础前置模组。</div><div class="foot"></div></div>
</div>
''';

void main() {
  test('解析百科搜索页：中文名/英文名/地址/摘要', () {
    final hits = McmodService.parseSearchHtml(_sample);
    expect(hits.length, 4);

    expect(hits[0].zh, '钠');
    expect(hits[0].en, 'Sodium');
    expect(hits[0].url, 'https://www.mcmod.cn/class/2785.html');
    expect(hits[0].summary.contains('渲染性能'), isTrue);
    expect(hits[0].summary.contains('<b>'), isFalse);

    expect(hits[1].zh, '钠 · 扩展');
    expect(hits[1].en, 'Sodium Extra');

    expect(hits[2].zh, '机械动力');
    expect(hits[2].en, 'Create');

    // 纯英文词条：中文名留空
    expect(hits[3].zh, '');
    expect(hits[3].en, 'Fabric API');
  });

  test('中文关键词识别', () {
    expect(McmodService.hasChinese('机械动力'), isTrue);
    expect(McmodService.hasChinese('sodium'), isFalse);
    expect(McmodService.hasChinese('Create 机械'), isTrue);
  });
}
