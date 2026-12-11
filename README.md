# AJPL — Amethyst Java Portable Launcher

一款 Windows 平台的 Minecraft: Java Edition 启动器，用 Flutter 写界面，深色紫水晶（Amethyst）主题。
交互习惯参考了 PCL2 与 FCL，界面与代码为本项目独立实现。

## ![首页](docs/screenshots/ui_home.png)

## 功能

**账号**
- 离线登录：用户名 → type3 UUID（与 Java `UUID.nameUUIDFromBytes` 一致）
- 微软登录：设备码（Device Code）流程，等待页提供「重新打开网页 / 无痕打开 / 手动登录（粘贴 refresh_token）/ 复制代码」
- 皮肤：正版皮肤拉取、本地皮肤上传、3D 头像与像素头像预览

**游戏**
- 版本扫描：读取 `.minecraft/versions`，区分原版 / 模组加载器（Fabric、Forge、NeoForge、Quilt）/ 整合包
- 版本库：搜索、版本号徽标、版本设置、一键启动、固定到主页
- 启动前文件补全：解析 `inheritsFrom`，补齐 client jar、libraries、natives、assetIndex 与 objects、logging，缺什么下什么
- 原版游戏下载：Mojang `version_manifest_v2`，PCL 风格列表，支持正式版 / 快照筛选
- Modrinth 资源下载：模组 / 资源包 / 整合包，按游戏版本 + 版本通道两级筛选
- JVM 管理：扫描本机 Java，支持手动指定路径

**界面**
- 首页 2:1 布局：左侧固定版本卡片，右侧账号与启动面板
- 设置：JVM 内存（按物理内存自动推荐）、下载源（官方 / 镜像 / 自动）、窗口置顶、启动时最小化
- 日志页与崩溃捕获

## 构建

需要 Flutter SDK（本项目在 `3.47-candidate` 上开发，Dart `>=3.3.0`）。

```bash
flutter pub get
build_win.bat
```

`build_win.bat` 做的事：

```bat
flutter analyze --no-pub lib
flutter build windows --release --no-tree-shake-icons
```

**为什么关掉图标裁剪**：当前 SDK 的 `--tree-shake-icons` 会误裁新引入的 Material 图标（表现为搜索、图钉等图标全部空白）。关闭后图标正常，代价是字体体积约多 0.5 MB。

产物在 `build\windows\x64\runner\Release`。

## 目录

```
lib/
  core/           主题、配色、路径
  data/models     实例、账号、日志模型
  data/services   启动、补全、下载、认证、皮肤、设置
  ui/pages        首页、版本库、下载、设置、日志、Java 管理
  ui/widgets      复用组件（版本面板、补全流程、头像等）
  ui/dialogs      账号、皮肤、版本设置、崩溃报告
assets/           模组中文名映射表
windows/runner/   Win32 宿主与图标
docs/             截图与品牌资源
```

## 配置与数据

- 游戏目录默认 `${APPDATA}\.minecraft`，可在设置中修改
- 启动器配置存于 `%APPDATA%\AJPL`（`shared_preferences`，键前缀 `ajpl.settings.`）
- 日志在 `%APPDATA%\AJPL\logs`

## 已知问题

- 偶发 `0xc0000409` 崩溃（`flutter_windows.dll` 指针事件分发断言），尚未定位，怀疑与当前 candidate 引擎版本有关。

## 第三方与许可

- 游戏资源来自 Mojang 官方接口；模组数据来自 [Modrinth](https://modrinth.com) API
- 交互设计参考 PCL2、FCL（Fold Craft Launcher）
- 许可证：待定（发布前补充 LICENSE）

Minecraft 是 Mojang Studios 的商标，本项目与其无隶属关系。