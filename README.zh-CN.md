<div align="center">
  <h1 align="center">
    <img src=".github/logo.png?v=3" alt="MacOS Cleaner Logo" width="130"><br>
    <b>MacOS Cleaner</b>
  </h1>
  <p>
    免费、原生、隐私优先的 macOS 清理与应用卸载工具。<br>
    使用 Swift 6 和 SwiftUI 构建。清理前可审查所有内容。删除的文件默认移至废纸篓。
  </p>

  <p>
    <strong>系统要求：macOS 26.0 或更高版本。仅限 Apple Silicon（不支持 Intel Mac）。</strong>
  </p>

  <p>
    <a href="README.md"><img src="https://img.shields.io/badge/English-333333?style=flat" alt="English"></a>
    <a href="README.zh-CN.md"><img src="https://img.shields.io/badge/%E7%AE%80%E4%BD%93%E4%B8%AD%E6%96%87-007AFF?style=flat" alt="简体中文"></a>
    <a href="README.zh-TW.md"><img src="https://img.shields.io/badge/%E7%B9%81%E9%AB%94%E4%B8%AD%E6%96%87-333333?style=flat" alt="繁體中文"></a>
    <a href="README.ja.md"><img src="https://img.shields.io/badge/%E6%97%A5%E6%9C%AC%E8%AA%9E-333333?style=flat" alt="日本語"></a>
    <a href="README.ko.md"><img src="https://img.shields.io/badge/%ED%95%9C%EA%B5%AD%EC%96%B4-333333?style=flat" alt="한국어"></a>
    <a href="README.es.md"><img src="https://img.shields.io/badge/Espa%C3%B1ol-333333?style=flat" alt="Español"></a>
    <a href="README.pt-BR.md"><img src="https://img.shields.io/badge/Portugu%C3%AAs%20%28BR%29-333333?style=flat" alt="Português (BR)"></a>
  </p>

  <p>
    <a href="https://github.com/AlexTkDev/MacOSCleaner/releases/latest/download/MacOSCleaner.dmg"><img src="https://img.shields.io/badge/Direct_Download-.dmg-007AFF?style=for-the-badge&logo=apple&logoColor=white" alt="下载 DMG"></a>
    &nbsp;
    <a href="https://alextkdev.github.io/MacOSCleaner/"><img src="https://img.shields.io/badge/Official_Website-Visit_Site-238636?style=for-the-badge&logo=safari&logoColor=white" alt="官方网站"></a> &nbsp; <a href="https://github.com/AlexTkDev/MacOSCleaner"><img src="https://img.shields.io/github/stars/AlexTkDev/MacOSCleaner?style=for-the-badge&logo=github&label=Star%20on%20GitHub&color=f5c518" alt="在 GitHub 上为 MacOSCleaner 加星"></a>
  </p>

  <p>
    <a href="https://github.com/AlexTkDev/MacOSCleaner/releases/latest"><img src="https://img.shields.io/github/v/release/AlexTkDev/MacOSCleaner?style=flat&logo=apple&logoColor=white&color=007AFF" alt="Release"></a>
    <a href="https://github.com/AlexTkDev/MacOSCleaner/actions/workflows/build.yml"><img src="https://img.shields.io/github/actions/workflow/status/AlexTkDev/MacOSCleaner/build.yml?branch=release&style=flat&label=CI" alt="CI"></a>
    <a href="https://github.com/AlexTkDev/MacOSCleaner/releases"><img src="https://img.shields.io/github/downloads/AlexTkDev/MacOSCleaner/total?style=flat" alt="Downloads"></a>
    <a href="https://github.com/AlexTkDev/MacOSCleaner/commits/release"><img src="https://img.shields.io/github/last-commit/AlexTkDev/MacOSCleaner/release?style=flat" alt="Last commit"></a>
    <a href="https://apple.com"><img src="https://img.shields.io/badge/macOS-26%2B-black?style=flat&logo=apple&logoColor=white" alt="macOS 26+"></a>
    <a href="https://swift.org"><img src="https://img.shields.io/badge/Swift-6.0-FA7343?style=flat&logo=swift&logoColor=white" alt="Swift 6"></a>
    <a href="https://developer.apple.com/xcode/swiftui/"><img src="https://img.shields.io/badge/SwiftUI-Native-0071E3?style=flat&logo=swift&logoColor=white" alt="SwiftUI"></a>
    <img src="https://img.shields.io/badge/Languages-14-success?style=flat" alt="语言：14">
    <a href="LICENSE"><img src="https://img.shields.io/badge/License-GPLv3%2BCommons-blue?style=flat" alt="许可证"></a>
    <a href="SECURITY.md"><img src="https://img.shields.io/badge/Security-Policy-blue?style=flat" alt="安全策略"></a>
  </p>

  <p>
    <a href="https://trendshift.io/repositories/105013" target="_blank" rel="noopener">
      <img src="https://trendshift.io/api/badge/trendshift/repositories/105013/daily?language=Swift" alt="#10 Swift Repository Of The Day on Trendshift" width="250" height="55">
    </a>
    <a href="https://theusefulmedia.com/apps/usefuls/2026/macoscleaner/?utm_source=badge"><img src="https://theusefulmedia.com/apps/api/usefuls/badge/macoscleaner--mac.svg?t=dark" alt="The Usefuls 2026: Mac App of the Year" height="55">
</a>
  </p>

  <p>
    <a href="#features">✨ 功能特性</a> &nbsp;•&nbsp;
    <a href="#demo">🎬 演示与截图</a> &nbsp;•&nbsp;
    <a href="#build-from-source">🛠️ 从源码构建</a> &nbsp;•&nbsp;
    <a href="https://github.com/AlexTkDev/MacOSCleaner/discussions/66">🗺️ 路线图</a> &nbsp;•&nbsp;
    <a href="https://github.com/AlexTkDev/MacOSCleaner/wiki">📖 文档</a>
  </p>
</div>

---

<a id="safety"></a>
## 🛡️ 安全与架构

| 原则 | 技术实现 |
| :--- | :--- |
| **无遥测** | 无后台守护进程、无分析统计、无远程日志。仅可选的 GitHub Releases 更新检查会访问网络（可在设置中配置）。 |
| **安全删除** | 智能清理、应用卸载器、磁盘空间分析器、重复文件查找和开机启动项默认将文件移至废纸篓（`trashItem(at:)`）。跳过废纸篓是设置中的开关，默认关闭。包管理器、Docker、模拟器运行时、DNS 刷新和 Time Machine 快照精简会运行工具自身命令，不经过废纸篓。 |
| **受保护路径** | **系统与 SIP：** 拒绝访问 SIP 路径、`/System`、`/bin`、`/sbin`、`/private`、字体/图标缓存（`com.apple.fontd`、`com.apple.iconservices`、`/Library/Fonts`、`~/Library/Fonts`）以及每用户 Darwin 目录（`/var/folders/…/C`、`…/X`）。除已知缓存和工具位置外，拒绝访问 `/Library` 和 `/usr`。<br>**用户文件夹：** 保护“文稿”、“桌面”、“下载”、“影片”、“音乐”和“图片”。其中的文件仅在你亲自选择时才可移除（例如在大文件或重复文件查找中）。<br>**机密与 IDE：** 阻止清理 `~/.ssh`、`~/.gnupg`、`.env`、`.npmrc`、`.yarnrc`、`.pypirc`、IDE 文件夹（`.vscode`、`.idea`、`.zed`）和访达收藏项（`FavoriteItems.sfl3` / `.sfl4`）。 |
| **非破坏性扫描** | 扫描不会退出应用或修改文件。清理时会请求打开的应用正常退出，绝不强制退出。 |
| **你的数据归你所有** | 疑似许可证、游戏存档、密钥、文档、数据库或虚拟机磁盘的残留文件会列出并注明原因，但绝不会预先勾选。与同一开发者其他已安装应用共享的文件同样如此。 |
| **源码公开** | 原生 Swift 6，采用 actor 和结构化并发。核心清理和扫描规则以可读源码形式提供。 |
| **端侧 AI** | 文件哈希计算和 `FoundationModels` 说明均在你的 Mac 本地运行，无任何云端调用。 |
| **原生界面** | 基于 SwiftUI 和 macOS 26 Liquid Glass 材质构建。无 Electron 或网页套壳。 |

---

<a id="demo"></a>
## 🎬 演示与截图

<p align="center">
  <a href="https://youtu.be/WRcOeyLliuE">
    <img src="https://img.shields.io/badge/▶️_Watch_on_YouTube-Demo_Video-FF0000?style=for-the-badge&logo=youtube&logoColor=white" alt="在 YouTube 观看演示视频">
  </a>
  <a href="https://youtu.be/WRcOeyLliuE">
    <img src="assets/screenshots/Dashboard_v3-2.png" alt="在 YouTube 观看 MacOSCleaner 演示" width="90%">
  </a>
</p>

<p align="center">
  <img src="assets/screenshots/Cleanup_Scan_v3-2.png" width="48%" alt="智能清理">
  <img src="assets/screenshots/Uninstaller_2_versions_v3-2.png" width="48%" alt="应用卸载器">
</p>
<p align="center">
  <img src="assets/screenshots/Privacy_v3-2.png" width="48%" alt="隐私检查">
  <img src="assets/screenshots/Disk_analyzer_v3-2.png" width="48%" alt="磁盘空间分析器">
</p>

<p align="center">
  <a href="assets/screenshots">查看高分辨率截图</a>
</p>

---

## 🚀 快速下载与安装

1. **直接下载：** 获取 [`MacOSCleaner.dmg`](https://github.com/AlexTkDev/MacOSCleaner/releases/latest/download/MacOSCleaner.dmg)（发布说明和 SHA-256 校验值见 [GitHub Releases](https://github.com/AlexTkDev/MacOSCleaner/releases/latest)）。
2. **挂载并拖入：** 打开 `.dmg`，将 `MacOSCleaner.app` 拖入 `/Applications`。
3. **如果 macOS 提示无法验证 MacOSCleaner：** 在 macOS 26 上，由于应用采用 ad-hoc 签名，Gatekeeper 可能会拦截首次启动（提示“Apple 无法验证“MacOSCleaner”不含恶意软件”）。请仅对从官方 [GitHub Releases](https://github.com/AlexTkDev/MacOSCleaner/releases/latest) 页面下载的 DMG 执行此操作。
   1. 将 `MacOSCleaner.app` 移至 `/Applications`（步骤 2）。
   2. 尝试打开一次。然后前往 **系统设置 → 隐私与安全性**，向下滚动，点击 **仍要打开** 并确认。
   3. 或者，在终端中运行：

      ```bash
      xattr -dr com.apple.quarantine /Applications/MacOSCleaner.app
      ```

      > *此命令会清除 macOS 为该下载文件设置的隔离标记，不会更改应用本身或系统安全性。*

---

<a id="features"></a>
## ✨ 功能特性

### 🧹 智能清理
- **41 个清理类别：** 覆盖系统缓存、用户日志、浏览器缓存、**311** 款应用以及 **117** 套开发者工具链（Xcode、Docker、`uv`、`mise`、Rust、Go `modcache`、Python、Node、CocoaPods）。
- **项目与 AI 缓存：** 检测旧的项目构建文件夹（通过项目标记验证）、被遗忘的安装包（在不挂载的情况下检查 `.dmg`、`.pkg`、`.iso`、`.zip`）、本地 AI 模型（Ollama、Hugging Face、LM Studio、MLX、Whisper）、Claude Code 与 WhisperKit 缓存，以及安全的 Time Machine 快照精简（`thinlocalsnapshots`）。
- **浏览器安全：** 按 Bundle ID 精确匹配缓存模板，配置文件和扩展保持原样。仅限审阅的项目默认不勾选。
- **扫描模式：** 在“设置 → 清理”中选择 **Economy**（实用程序优先级）或 **Power**（性能核心、高优先级），适用于所有扫描模块。首次启动根据硬件选择模式（≤ 4 个性能核心或 ≤ 8 GB 内存默认 Economy；更多核心的 Apple Silicon 默认 Power），在低电量模式或出现热压力时 Power 会自动降至 Economy。
- **大文件、备份与 Homebrew：** 大文件与旧文件列出超过 50、100 或 500 MB 的项目及上次打开日期。iOS 备份按设备分组。`brew autoremove` 作为独立项提供。**全选** 绝不会勾选用户数据。
- **排除项与历史记录：** 在“设置 → 清理”中将文件夹和宗卷排除在所有扫描之外。永久清理会报告 APFS 可用空间变化，按 `⌘Y` 可打开历史记录，调试日志仅在启用调试模式时显示。

### 🗑️ 应用卸载器与残留文件
- **广泛发现：** 在 `/Applications`、`~/Applications` 和可写的 `/Volumes/.../Applications` 中查找应用（包括软链接指向的 `.app`），即使关闭了 Spotlight 索引也能正常工作。
- **深度残留扫描：** 使用有界并发和低内存占用，索引 **30** 个证据信号和 **2,640** 个已知残留路径。
- **三阶段移除：** 发送退出请求、执行 `launchd` bootout，然后将文件移至废纸篓。如果应用未退出（例如存在未保存的文档），移除会中止且不删除任何内容。包含程序坞清理、内联 TCC 标签、仅限 Intel 徽章以及词边界匹配以避免误判。
- **筛选与重置数据：** 按大小、上次使用时间或名称排序，筛选未使用应用（3/6/12 个月）和 Intel 应用。**重置数据** 可清除应用的选定文件，同时保留应用本身。
- **多版本与权限：** 安装了多个版本时，移除其中一个仅删除对应的 `.app` 并保留共享数据。root 所有的应用会提示输入管理员密码，权限错误会提供前往“App 管理”和“完全磁盘访问权限”设置的链接。
- **独立残留文件扫描器：** 按应用分组残留文件，查找孤立的 Homebrew Caskroom 条目，支持管理员提权，将 `LaunchAgents`/`LaunchDaemons` 归类到 `Launch Agents` 下，并跳过活跃的 Homebrew、MacPorts 和 Nix 服务以免误标 CLI 工具。
- **重启提示：** 移除系统守护进程、`.kext`/`.systemextension` 捆绑包、特权辅助程序或硬件插件时会显示重启横幅。

### 🗂️ 重复文件查找与磁盘空间分析器
- **重复文件查找：** 主从分栏视图，采用三阶段校验（文件大小 → 4 KB 文件头 SHA-256 → 完整 SHA-256），支持快速查看（`Space`）、高分辨率照片预览、中间截断路径以及 `全选重复项` / `取消全选`。移除前会重新计算哈希，已变更的文件会被跳过，且始终保留一份完整副本。APFS 克隆和硬链接会被标记，可回收大小会据此计算。
- **磁盘空间分析器：** 按需逐级浏览文件夹并带面包屑导航，采用 APFS 已分配块大小统计（`totalFileAllocatedSizeKey`）、硬链接去重、快速查看（`Space`）以及类别筛选（视频、音频、照片、应用、文档、归档）。
- 两款工具均支持拖入文件夹、在不下载的情况下跳过已卸载的 iCloud 文件，并且仅扫描你亲自选择的外置宗卷。

### ⚙️ 进程管理、开机启动项与隐私
- **进程管理与开机启动项：** 实时 CPU/RAM 监控（保护 `kernel_task` 和 `launchd`），开机启动项汇总 LaunchAgents、LaunchDaemons 和登录项（`sfltool dumpbtm`），提供代码签名检查（`需要注意` 筛选）、禁用/bootout 以及移除功能。禁用启动项不会关闭你当前正在运行的应用。
- **AI 与 MCP 孤儿进程：** 查找失去父进程或空闲超过设定时长（2、4 或 8 小时）的 AI 代理和 MCP 服务器。仅通过 `KERN_PROCARGS2` 读取 `argc/argv`，从不读取 `envp`，因此绝不会访问环境变量和 API 密钥。由 `launchd` 管理的进程和白名单中的进程不受影响。
- **隐私检查：** 只读 TCC 权限审计（对用户授权使用 `tccutil reset`）、按需获取当前 UID 进程的活跃套接字快照，以及跨 Safari、Chrome、Edge、Brave、Arc 和 Firefox 的只读浏览器扩展审计与风险评级。
- **实时仪表盘：** 显示已用、空闲、可清除和可用空间，其中“可用”与访达一致。渐进式磁盘使用圆环在扫描时动态展示各类别进度与实时字节数，搭配重新设计的最近操作记录卡片（相对日期、按比例显示的释放空间条以及 `废纸篓` / `永久` / `混合` 模式标签）。

### 🧠 原生 macOS 与 Apple Intelligence
- 端侧 `FoundationModels` 将项目分类为安全、注意或危险，并提供流式说明，设置中提供 Apple Intelligence 存储概览。
- 通过 **6 个 App Intents** 实现 Siri 与快捷指令自动化，破坏性操作需要身份验证。
- 原生 Swift 6 / SwiftUI Liquid Glass 界面，配备 `48pt` 导航栏、键盘快捷键（`⌘1`–`⌘9`、`⌘Y`、`⌘,`、`⌘F`）以及 **14 种语言**（含从右到左的阿拉伯语）。

<details>
<summary>技术细节</summary>

- **性能与 Shell：** `ScanResourcePolicy`（`Economy` / `Power`，两种模式覆盖相同类别；超时的类别和目录大小计算会以 `2×` 超时时间重试一次，失败则回退为 `大小未知`）、带 `CancellationFlag` 的池外 `BlockingIO` 执行器、`CleanupEventBatcher`、单次飞行 `UserShellEnvironment` `PATH` 缓存（兼容 `fish` / `nushell` 引号规则）、`DarwinUserDirectories` 安全防护以及通过 `loginwindow` 重启系统。
- **卸载器与大小统计：** 单遍 `ResidualScanIndex`（`URLResourceValues` 批量快照）、进程内 `SecStaticCode` 签名验证、迭代式 POSIX 目录大小统计（`fstatat` 搭配 `SF_DATALESS` 和 inode 循环防护）、保留带版本号的 plist 名称（例如 `python3.8.plist`）以及活跃的 `homebrew.mxcl.*` / `homebrew.cask.*` / MacPorts / Nix 服务检查。
- **系统与隐私 API：** 用于 `TCC.db` 的只读 SQLite URI（`?mode=ro&immutable=1`）、`libproc`（`proc_pidfdinfo`）套接字快照、通过 Apple Events 跳转到 Chromium 扩展管理标签页（带剪贴板回退）。
- **App Intents：** `GetStorageStatusIntent`（只读），以及受 `.requiresAuthentication` 保护的 `CleanCategoryIntent`、`CleanDeveloperCachesIntent`、`EmptyTrashIntent`、`RunScheduledCleanupIntent` 和 `CleanOrphanedAIAgentsIntent`。
- **界面容器：** `GlassEffectContainer`、`HSplitView`、`LazyVStack`。
- **本地化（14 种）：** 英语、俄语、乌克兰语、德语、法语、西班牙语、意大利语、日语、简体中文、繁体中文、韩语、波兰语、巴西葡萄牙语、阿拉伯语。

</details>

完整功能说明见 [MacOSCleaner Wiki](https://github.com/AlexTkDev/MacOSCleaner/wiki)。实用清理指南见 [Developer Cleanup Guides](https://alextkdev.github.io/MacOSCleaner/guides/)。

---

<a id="build-from-source"></a>
## 🛠️ 从源码构建

**前置要求：** macOS 26.0+、Xcode 26+、[XcodeGen](https://github.com/yonaskolb/XcodeGen)。

```bash
git clone https://github.com/AlexTkDev/MacOSCleaner.git
cd MacOSCleaner/MacOSCleaner
xcodegen
open MacOSCleaner.xcodeproj
```

按 **⌘R** 构建并运行，或按 **⌘U** 运行测试。

### 验证发布校验和与签名

将下载的 `.dmg` 校验和与 [GitHub Releases](https://github.com/AlexTkDev/MacOSCleaner/releases) 上公布的 SHA-256 值进行比对：

```bash
shasum -a 256 MacOSCleaner.dmg
codesign -dv --verbose=4 /Applications/MacOSCleaner.app
```

## ⚠️ 已知限制

- **并非杀毒软件：** 启动项检查仅校验签名、二进制文件和启动路径，不包含恶意软件特征库。
- **TCC 访问权限：** 读取用户 `TCC.db` 需要完全磁盘访问权限；系统 `TCC.db` 受 SIP 保护。`tccutil reset` 会重置先前的授权决定，而不会阻止未来的权限弹窗。
- **更新后的完全磁盘访问权限：** 由于 ad-hoc 构建每次更新都会改变 `CDHash`，macOS 可能会继续忽略旧条目。请在 **系统设置 → 隐私与安全性 → 完全磁盘访问权限** 中选中 `MacOSCleaner`，点击 `−` 移除后重新添加。在 macOS 27.3+ 上，Partial FDA 矩阵会分别检查各项授权。
- **Spotlight 已禁用：** 当执行了 `mdutil -a -i off` 时，应用列表仍可正常工作；`mdfind` 查询会被跳过，Spotlight 相关字段会更少。
- **外置宗卷：** 自动清理绝不会针对 `/Volumes` 根目录。Time Machine 备份和系统文件夹（`.Spotlight-V100`、`.Trashes`）保持屏蔽，只读或已推出宗卷的错误会直接报告。
- **套接字审计（`EPERM`）：** 非 root 权限下 `proc_pidfdinfo` 仅读取当前用户拥有的套接字；root 守护进程会显示 `EPERM`。
- **浏览器扩展：** 检查为只读操作；点击会打开浏览器的扩展管理页面（如果拒绝了“自动化”权限则复制其 URL）。
- **仅按需运行：** 在两次启动之间没有任何内容在后台运行。

---

<a id="community"></a>
## ⭐️ 支持与社区

如果你觉得 MacOSCleaner 有用，欢迎在 GitHub 上给它一个 ⭐️。这能帮助更多用户发现该项目，并直接支持后续开发。

- <a href="https://github.com/AlexTkDev/MacOSCleaner/stargazers"><img src="https://img.shields.io/badge/GitHub-⭐️_Star_Repository-gold?style=flat&logo=github&logoColor=black" alt="为仓库加星" align="absmiddle"></a> — [为仓库加星](https://github.com/AlexTkDev/MacOSCleaner/stargazers) 并关注发布以获取更新通知。
- <a href="https://github.com/AlexTkDev/MacOSCleaner/discussions"><img src="https://img.shields.io/badge/Discussions-Forum-181717?style=flat&logo=discourse&logoColor=white" alt="讨论区" align="absmiddle"></a> — [提问、建议新功能以及分享反馈。](https://github.com/AlexTkDev/MacOSCleaner/discussions)
- <a href="https://github.com/AlexTkDev/MacOSCleaner/issues"><img src="https://img.shields.io/badge/Issues-Tracker-E5534B?style=flat&logo=instabug&logoColor=white" alt="问题追踪" align="absmiddle"></a> — [报告 Bug 或提出规则改进建议。](https://github.com/AlexTkDev/MacOSCleaner/issues)
- <a href="https://github.com/AlexTkDev/MacOSCleaner/wiki"><img src="https://img.shields.io/badge/Wiki-Documentation-238636?style=flat&logo=gitbook&logoColor=white" alt="文档" align="absmiddle"></a> — [架构概览与开发者指南。](https://github.com/AlexTkDev/MacOSCleaner/wiki)
- <a href="https://github.com/AlexTkDev/MacOSCleaner/discussions/66"><img src="https://img.shields.io/badge/Roadmap-3.3.0_in_development-8957E5?style=flat&logo=github&logoColor=white" alt="MacOSCleaner 3.3.0 开发中" align="absmiddle"></a> — [MacOSCleaner 3.3.0 开发中](https://github.com/AlexTkDev/MacOSCleaner/discussions/66)

<details>
<summary><b>🏅 推荐与收录</b> - 40+ 个 Mac 应用目录</summary>
<br>

<p align="center">
  <a href="https://startupbase.io/products/macos-cleaner?utm_source=startupbase&utm_medium=badge&utm_campaign=launch-badge-dark" target="_blank" rel="noopener noreferrer"><img src="https://statics.startupbase.io/site/badges/launched-on-sb-dark.svg" alt="Launched on StartupBase" height="38"></a>&nbsp;
  <a href="https://www.saashub.com/macoscleaner?utm_source=badge&utm_campaign=badge&utm_content=macoscleaner&badge_variant=color&badge_kind=approved"><img src="https://cdn-b.saashub.com/img/badges/approved-dark.png?v=1" alt="SaaSHub" height="38"></a>&nbsp;
  <a href="https://macnative.io/apps/macoscleaner?utm_source=macnative-badge&utm_medium=referral"><img src="https://macnative.io/badge?kind=listed&theme=dark&slug=macoscleaner&small=1&rounded=1" alt="MacNative" height="38"></a>&nbsp;
  <a href="https://devhunt.org/tool/macos-cleaner" target="_blank" title="MacOS Cleaner on DevHunt"><img src="https://devhunt.org/badge/macos-cleaner.svg" alt="MacOS Cleaner - Featured on DevHunt" height="38"></a>
</p>
<p align="center">
  <a href="https://macappindex.com/apps/macos-cleaner?ref=badge" target="_blank" title="MacOS Cleaner on Mac App Index"><img src="https://macappindex.com/apps/macos-cleaner/badge.svg?theme=dark&height=40" alt="MacOS Cleaner on Mac App Index" height="38"></a>&nbsp;
  <a href="https://macbrowse.com"><img src="https://macbrowse.com/badge/listed-dark.svg" alt="Listed on Mac Browse" height="38"></a>&nbsp;
  <a href="https://alextkdev.github.io/MacOSCleaner/#footer-partners-heading" title="All MacOS Cleaner partners"><img src="assets/badges/all-partners-dark.svg" alt="查看所有合作伙伴" height="38"></a>
</p>

</details>
<br>

> *注意：提交 Pull Request 前请先阅读 [`CONTRIBUTING.md`](CONTRIBUTING.md)。所有贡献均受项目[贡献者许可协议（CLA）](CLA.md)约束。*

---

## 👨‍💻 作者

<table>
  <tr>
    <td width="72" align="center" valign="middle">
      <a href="https://github.com/AlexTkDev">
        <img src="https://github.com/AlexTkDev.png" width="64" height="64" alt="AlexTkDev">
      </a>
    </td>
    <td>
      <strong>Aleksandr (AlexTkDev)</strong><br>
      <a href="https://github.com/AlexTkDev"><img src="https://img.shields.io/badge/GitHub-Follow_%40AlexTkDev-181717?style=flat&logo=github" alt="在 GitHub 上关注"></a>
      <a href="https://orcid.org/0009-0002-8907-5406"><img src="https://img.shields.io/badge/ORCID-0009--0002--8907--5406-A6CE39?style=flat&logo=orcid&logoColor=white" alt="ORCID"></a>
      <a href="https://ko-fi.com/alextkdev"><img src="https://img.shields.io/badge/Ko--fi-Support-F16061?style=flat&logo=ko-fi&logoColor=white" alt="Ko-fi"></a>
      <a href="DONATE.md"><img src="https://img.shields.io/badge/Donate-Crypto-F7931A?style=flat&logo=bitcoin&logoColor=white" alt="捐赠"></a>
    </td>
  </tr>
</table>

> 引用参考：[`CITATION.cff`](CITATION.cff)

---

## 📄 许可证

双重许可：
- **[GNU GPLv3 + Commons Clause v1.0（非商业）](LICENSE)** — 仅免费用于个人非商业用途、学术/教育项目、测试及上游贡献。禁止商业转售、付费服务和商业重新授权。
- **商业许可证 / 授权** — 任何法人或个人在将其用于商业用途（包括企业内部使用、企业部署、客户项目、付费服务或专有分发）之前均需获得授权。许可事宜请通过 [GitHub (@AlexTkDev)](https://github.com/AlexTkDev) 或 [LinkedIn](https://www.linkedin.com/in/aleksandrtk/) 联系作者。
- **AI、TDM 与自动化代理限制** — 严禁用于 AI/ML 训练、文本与数据挖掘（TDM）、RAG/云端代码库索引以及自主代理代码克隆（依据 `Directive (EU) 2019/790 Art. 4(3)` 与 `EU AI Act Art. 53(1)(c)` 选择退出；详见 [`LICENSE`](LICENSE)、[`.well-known/tdmrep.json`](.well-known/tdmrep.json) 及 [`ai.txt`](ai.txt)）。

> **商标声明**：本许可证不授予在修改版本或第三方再分发中使用项目名称（"MacOSCleaner"、"MacOS Cleaner"）、徽标、图标或品牌的权限。
