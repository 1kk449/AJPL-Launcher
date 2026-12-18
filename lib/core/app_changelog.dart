/// 版本信息与更新日志。
///
/// 首页左侧直接展示 [appChangelog] 的第一条，改版时只需要在这里追加一条。
/// [appVersion] 需要与 pubspec.yaml 的 version 保持一致。
library;

/// 当前版本号（不含 v 前缀）
const String appVersion = '1.0.5-beta';

/// 官网地址，首页「前往官网」按钮使用
const String officialSite = 'https://ajpl.ccwu.cc';

/// 一条版本的更新记录
class ChangelogEntry {
  const ChangelogEntry({
    required this.version,
    required this.date,
    required this.items,
  });

  final String version;
  final String date;
  final List<String> items;
}

/// 更新日志，最新版本放最前面
const List<ChangelogEntry> appChangelog = <ChangelogEntry>[
  ChangelogEntry(
    version: '1.0.5-beta',
    date: '2026-12-15',
    items: <String>[
      '更新弹窗新增「Gitee 下载」按钮，GitHub 打不开时可直达国内镜像取包',
      '更新检测双源并行：GitHub 不可用时自动切到 Gitee',
    ],
  ),
  ChangelogEntry(
    version: '1.0.4-beta',
    date: '2026-12-14',
    items: <String>[
      '设置 → Java 管理新增「Java 下载」区块，可直接查看各版本 JDK 安装状态并下载',
      '首次启动新增引导：没有账号时提示创建账号，并检查本机 Java 运行时',
      '原版下载不再支持 1.7.3-1.8.9，下载前会校验版本目录是否已存在',
      'Java 运行时探测改为并发，5 个版本 1 秒内出结果',
      '更新检测新增 Gitee 备用源，GitHub 不可用时自动切换',
      '修复引导弹窗与后台更新检查抢焦点导致的引擎崩溃',
    ],
  ),
  ChangelogEntry(
    version: '1.0.3-beta',
    date: '2026-12-13',
    items: <String>[
      '主页左侧改为更新日志面板，新增「前往官网」入口，可直接访问 ajpl.ccwu.cc',
      '启动游戏时直接使用版本库里钉选的版本，不再依赖首页选择',
      '右侧导航栏改为点击大项才展开子项，下载与设置均为二级菜单',
      '设置拆分为通用 / 个性化 / 其他三个分区，切页更清晰',
      '页面切换、分区切换与菜单展开加入过渡动画',
      '修复切换设置分区时偶发的引擎崩溃',
    ],
  ),
  ChangelogEntry(
    version: '1.0.2-beta',
    date: '2026-12-11',
    items: <String>[
      '新增 GitHub Releases 更新检测，支持正式版 / 测试版开关',
      '下载中心接入 Modrinth，支持 Mod、整合包、数据包、资源包、光影包',
      '新增原版游戏下载与启动前文件补全',
      '首页改版为双栏布局，账号面板 PCL 化',
    ],
  ),
];