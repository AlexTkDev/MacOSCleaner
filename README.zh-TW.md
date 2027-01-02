<div align="center">
  <h1 align="center">
    <img src=".github/logo.png?v=3" alt="MacOS Cleaner Logo" width="130"><br>
    <b>MacOS Cleaner</b>
  </h1>
  <p>
    免費、原生、隱私優先的 macOS 清理與應用程式解除安裝工具。<br>
    使用 Swift 6 與 SwiftUI 打造。清理前可檢視所有內容。刪除的檔案預設移至垃圾桶。
  </p>

  <p>
    <strong>系統需求：macOS 26.0 或以上版本。僅支援 Apple Silicon（不支援 Intel Mac）。</strong>
  </p>

  <p>
    <a href="README.md"><img src="https://img.shields.io/badge/English-333333?style=flat" alt="English"></a>
    <a href="README.zh-CN.md"><img src="https://img.shields.io/badge/%E7%AE%80%E4%BD%93%E4%B8%AD%E6%96%87-333333?style=flat" alt="简体中文"></a>
    <a href="README.zh-TW.md"><img src="https://img.shields.io/badge/%E7%B9%81%E9%AB%94%E4%B8%AD%E6%96%87-007AFF?style=flat" alt="繁體中文"></a>
    <a href="README.ja.md"><img src="https://img.shields.io/badge/%E6%97%A5%E6%9C%AC%E8%AA%9E-333333?style=flat" alt="日本語"></a>
    <a href="README.ko.md"><img src="https://img.shields.io/badge/%ED%95%9C%EA%B5%AD%EC%96%B4-333333?style=flat" alt="한국어"></a>
    <a href="README.es.md"><img src="https://img.shields.io/badge/Espa%C3%B1ol-333333?style=flat" alt="Español"></a>
    <a href="README.pt-BR.md"><img src="https://img.shields.io/badge/Portugu%C3%AAs%20%28BR%29-333333?style=flat" alt="Português (BR)"></a>
  </p>

  <p>
    <a href="https://github.com/AlexTkDev/MacOSCleaner/releases/latest/download/MacOSCleaner.dmg"><img src="https://img.shields.io/badge/Direct_Download-.dmg-007AFF?style=for-the-badge&logo=apple&logoColor=white" alt="下載 DMG"></a>
    &nbsp;
    <a href="https://alextkdev.github.io/MacOSCleaner/"><img src="https://img.shields.io/badge/Official_Website-Visit_Site-238636?style=for-the-badge&logo=safari&logoColor=white" alt="官方網站"></a> &nbsp; <a href="https://github.com/AlexTkDev/MacOSCleaner"><img src="https://img.shields.io/github/stars/AlexTkDev/MacOSCleaner?style=for-the-badge&logo=github&label=Star%20on%20GitHub&color=f5c518" alt="在 GitHub 上為 MacOSCleaner 加星"></a>
  </p>

  <p>
    <a href="https://github.com/AlexTkDev/MacOSCleaner/releases/latest"><img src="https://img.shields.io/github/v/release/AlexTkDev/MacOSCleaner?style=flat&logo=apple&logoColor=white&color=007AFF" alt="Release"></a>
    <a href="https://github.com/AlexTkDev/MacOSCleaner/actions/workflows/build.yml"><img src="https://img.shields.io/github/actions/workflow/status/AlexTkDev/MacOSCleaner/build.yml?branch=release&style=flat&label=CI" alt="CI"></a>
    <a href="https://github.com/AlexTkDev/MacOSCleaner/releases"><img src="https://img.shields.io/github/downloads/AlexTkDev/MacOSCleaner/total?style=flat" alt="Downloads"></a>
    <a href="https://github.com/AlexTkDev/MacOSCleaner/commits/release"><img src="https://img.shields.io/github/last-commit/AlexTkDev/MacOSCleaner/release?style=flat" alt="Last commit"></a>
    <a href="https://apple.com"><img src="https://img.shields.io/badge/macOS-26%2B-black?style=flat&logo=apple&logoColor=white" alt="macOS 26+"></a>
    <a href="https://swift.org"><img src="https://img.shields.io/badge/Swift-6.0-FA7343?style=flat&logo=swift&logoColor=white" alt="Swift 6"></a>
    <a href="https://developer.apple.com/xcode/swiftui/"><img src="https://img.shields.io/badge/SwiftUI-Native-0071E3?style=flat&logo=swift&logoColor=white" alt="SwiftUI"></a>
    <img src="https://img.shields.io/badge/Languages-14-success?style=flat" alt="語言：14">
    <a href="LICENSE"><img src="https://img.shields.io/badge/License-GPLv3%2BCommons-blue?style=flat" alt="授權條款"></a>
    <a href="SECURITY.md"><img src="https://img.shields.io/badge/Security-Policy-blue?style=flat" alt="安全性政策"></a>
  </p>

  <p>
    <a href="https://trendshift.io/repositories/105013" target="_blank" rel="noopener">
      <img src="https://trendshift.io/api/badge/trendshift/repositories/105013/daily?language=Swift" alt="#10 Swift Repository Of The Day on Trendshift" width="250" height="55">
    </a>
    <a href="https://theusefulmedia.com/apps/usefuls/2026/macoscleaner/?utm_source=badge"><img src="https://theusefulmedia.com/apps/api/usefuls/badge/macoscleaner--mac.svg?t=dark" alt="The Usefuls 2026: Mac App of the Year" height="55">
</a>
  </p>

  <p>
    <a href="#features">✨ 功能特色</a> &nbsp;•&nbsp;
    <a href="#demo">🎬 示範與截圖</a> &nbsp;•&nbsp;
    <a href="#build-from-source">🛠️ 從原始碼建置</a> &nbsp;•&nbsp;
    <a href="https://github.com/AlexTkDev/MacOSCleaner/discussions/66">🗺️ 路線圖</a> &nbsp;•&nbsp;
    <a href="https://github.com/AlexTkDev/MacOSCleaner/wiki">📖 文件</a>
  </p>
</div>

---

<a id="safety"></a>
## 🛡️ 安全性與架構

| 原則 | 技術實作 |
| :--- | :--- |
| **無遙測資料** | 無背景常駐程式、無數據分析、無遠端日誌記錄。僅選用的 GitHub Releases 更新檢查會使用網路（可在設定中調整）。 |
| **安全刪除** | 智慧清理、應用解除安裝器、磁碟空間分析器、重複檔案查詢與開機啟動項預設將檔案移至垃圾桶（`trashItem(at:)`）。略過垃圾桶是設定中的開關，預設關閉。套件管理器、Docker、模擬器執行階段、DNS 清除與 Time Machine 快照精簡會執行工具本身的指令，不會經過垃圾桶。 |
| **受保護路徑** | **系統與 SIP：** 拒絕存取 SIP 路徑、`/System`、`/bin`、`/sbin`、`/private`、字體/圖示快取（`com.apple.fontd`、`com.apple.iconservices`、`/Library/Fonts`、`~/Library/Fonts`）以及每位使用者的 Darwin 目錄（`/var/folders/…/C`、`…/X`）。除已知快取與工具位置外，拒絕存取 `/Library` 與 `/usr`。<br>**使用者資料夾：** 保護「文件」、「桌面」、「下載項目」、「影片」、「音樂」與「圖片」。其中的檔案僅在你親自選取時才會移除（例如在大型檔案或重複檔案查詢中）。<br>**機密與 IDE：** 封鎖 `~/.ssh`、`~/.gnupg`、`.env`、`.npmrc`、`.yarnrc`、`.pypirc`、IDE 資料夾（`.vscode`、`.idea`、`.zed`）以及 Finder 喜好項目（`FavoriteItems.sfl3` / `.sfl4`）。 |
| **非破壞性掃描** | 掃描不會結束應用程式或變更檔案。清理時會要求開啟中的應用程式結束，絕不會強制結束。 |
| **你的資料屬於你** | 疑似授權檔、遊戲存檔、金鑰、文件、資料庫或虛擬機器磁碟的殘留檔案會列出並說明原因，但絕不會預先勾選。與同一開發者其他已安裝應用程式共用的檔案亦同。 |
| **原始碼公開** | 原生 Swift 6，採用 actor 與結構化並行。核心清理與掃描規則位於可讀的原始碼中。 |
| **裝置端 AI** | 檔案雜湊計算與 `FoundationModels` 說明皆在你的 Mac 本機執行，沒有任何雲端呼叫。 |
| **原生介面** | 以 SwiftUI 與 macOS 26 Liquid Glass 材質建置。無 Electron 或網頁封裝。 |

---

<a id="demo"></a>
## 🎬 示範與截圖

<p align="center">
  <a href="https://youtu.be/WRcOeyLliuE">
    <img src="https://img.shields.io/badge/▶️_Watch_on_YouTube-Demo_Video-FF0000?style=for-the-badge&logo=youtube&logoColor=white" alt="在 YouTube 觀看示範影片">
  </a>
  <a href="https://youtu.be/WRcOeyLliuE">
    <img src="assets/screenshots/Dashboard_v3-2.png" alt="在 YouTube 觀看 MacOSCleaner 示範" width="90%">
  </a>
</p>

<p align="center">
  <img src="assets/screenshots/Cleanup_Scan_v3-2.png" width="48%" alt="智慧清理">
  <img src="assets/screenshots/Uninstaller_2_versions_v3-2.png" width="48%" alt="應用解除安裝器">
</p>
<p align="center">
  <img src="assets/screenshots/Privacy_v3-2.png" width="48%" alt="隱私權檢查">
  <img src="assets/screenshots/Disk_analyzer_v3-2.png" width="48%" alt="磁碟空間分析器">
</p>

<p align="center">
  <a href="assets/screenshots">檢視高解析度截圖</a>
</p>

---

## 🚀 快速下載與安裝

1. **直接下載：** 取得 [`MacOSCleaner.dmg`](https://github.com/AlexTkDev/MacOSCleaner/releases/latest/download/MacOSCleaner.dmg)（版本資訊與 SHA-256 校驗碼請見 [GitHub Releases](https://github.com/AlexTkDev/MacOSCleaner/releases/latest)）。
2. **掛載並拖曳：** 開啟 `.dmg`，將 `MacOSCleaner.app` 拖曳至 `/Applications`。
3. **如果 macOS 顯示無法驗證 MacOSCleaner：** 在 macOS 26 上，由於應用程式採用 ad-hoc 簽章，Gatekeeper 可能會阻擋首次啟動（「Apple 無法驗證『MacOSCleaner』不含惡意軟體」）。請僅針對從官方 [GitHub Releases](https://github.com/AlexTkDev/MacOSCleaner/releases/latest) 頁面下載的 DMG 執行以下步驟。
   1. 將 `MacOSCleaner.app` 移至 `/Applications`（步驟 2）。
   2. 嘗試開啟一次。接著前往 **系統設定 → 隱私權與安全性**，向下捲動，按一下 **強制打開** 並確認。
   3. 或者，在「終端機」中執行：

      ```bash
      xattr -dr com.apple.quarantine /Applications/MacOSCleaner.app
      ```

      > *此指令會清除 macOS 為該下載項目設定的隔離標記，不會變更應用程式或系統安全性。*

---

<a id="features"></a>
## ✨ 功能特色

### 🧹 智慧清理
- **41 個清理類別：** 涵蓋系統快取、使用者日誌、瀏覽器快取、**311** 款應用程式與 **117** 套開發者工具鏈（Xcode、Docker、`uv`、`mise`、Rust、Go `modcache`、Python、Node、CocoaPods）。
- **專案與 AI 快取：** 偵測舊的專案建置資料夾（透過專案標記驗證）、遺忘的安裝程式（在不掛載的情況下檢查 `.dmg`、`.pkg`、`.iso`、`.zip`）、本機 AI 模型（Ollama、Hugging Face、LM Studio、MLX、Whisper）、Claude Code 與 WhisperKit 快取，以及安全的 Time Machine 快照精簡（`thinlocalsnapshots`）。
- **瀏覽器安全：** 依 Bundle ID 精準比對快取範本，設定檔與擴充功能維持不變。僅供檢閱的項目預設不勾選。
- **掃描模式：** 在「設定 → 清理」中選擇 **Economy**（公用程式優先權）或 **Power**（效能核心、高優先權），套用至所有掃描區段。首次啟動依硬體決定模式（≤ 4 個效能核心或 ≤ 8 GB 記憶體預設 Economy；核心數更多的 Apple Silicon 預設 Power），且在低耗電模式或過熱壓力下 Power 會降回 Economy。
- **大型檔案、備份與 Homebrew：** 大型與舊檔案會列出超過 50、100 或 500 MB 的項目與最後開啟日期。iOS 備份依裝置分組。`brew autoremove` 為獨立項目。**全選** 絕不會勾選使用者資料。
- **排除項目與歷史記錄：** 在「設定 → 清理」中將資料夾與卷宗排除於所有掃描之外。永久清理會回報 APFS 可用空間變化，按 `⌘Y` 可開啟歷史記錄，除錯日誌僅在啟用除錯模式時顯示。

### 🗑️ 應用解除安裝器與殘留檔案
- **廣泛搜尋：** 在 `/Applications`、`~/Applications` 與可寫入的 `/Volumes/.../Applications` 中尋找應用程式（包含符號連結指向的 `.app`），即使關閉 Spotlight 索引也能運作。
- **深度殘留掃描：** 以有界並行與低記憶體占用方式，索引 **30** 項證據訊號與 **2,640** 個已知殘留路徑。
- **三階段移除：** 送出結束請求、執行 `launchd` bootout，再將檔案移至垃圾桶。若應用程式未結束（例如有未儲存的文件），移除會中止且不會刪除任何檔案。包含 Dock 清理、行內 TCC 標籤、僅限 Intel 徽章，以及單字邊界比對以避免誤判。
- **篩選與重置資料：** 依大小、最後使用時間或名稱排序，並篩選未使用（3/6/12 個月）與 Intel 應用程式。**重置資料** 會清除應用程式的選取檔案，同時保留應用程式本身。
- **多版本與權限：** 安裝多個版本時，移除其中一個只會刪除其 `.app` 並保留共用資料。root 擁有的應用程式會要求輸入管理員密碼，權限錯誤會連結至「App 管理」與「完全取用磁碟」設定。
- **獨立殘留檔案掃描器：** 依應用程式分組殘留檔案，找出孤立的 Homebrew Caskroom 項目，支援管理員權限提升，將 `LaunchAgents`/`LaunchDaemons` 歸類於 `Launch Agents` 下，並略過使用中的 Homebrew、MacPorts 與 Nix 服務以免誤標 CLI 工具。
- **重新開機提示：** 移除系統常駐程式、`.kext`/`.systemextension` 套件、特權輔助程式或硬體外掛程式時會顯示重新開機橫幅。

### 🗂️ 重複檔案查詢與磁碟空間分析器
- **重複檔案查詢：** 主從分割檢視，採用三階段檢查（檔案大小 → 4 KB 檔頭 SHA-256 → 完整 SHA-256），支援快速預覽（`Space`）、高解析度照片預覽、中間截斷路徑，以及 `全選重複項` / `取消全選`。移除前會重新計算雜湊，已變更的檔案會被略過，且始終保留一份完整副本。APFS 複製與硬連結會加以標記，可釋放空間會據此計算。
- **磁碟空間分析器：** 依需求逐層瀏覽資料夾並附路徑導覽列，採用 APFS 已配置區塊大小（`totalFileAllocatedSizeKey`）、硬連結去重、快速預覽（`Space`）與類別篩選（影片、音訊、照片、應用程式、文件、封存檔）。
- 兩項工具皆支援拖放資料夾、在不下載的情況下略過已卸載的 iCloud 檔案，且僅掃描你親自選取的外接卷宗。

### ⚙️ 進程管理、開機啟動項與隱私權
- **進程管理與開機啟動項：** 即時 CPU/RAM 監控（保護 `kernel_task` 與 `launchd`），開機啟動項整合 LaunchAgents、LaunchDaemons 與登入項目（`sfltool dumpbtm`），並提供程式碼簽章檢查（`需要注意` 篩選）、停用/bootout 與移除功能。停用啟動項目不會關閉你已開啟的應用程式。
- **AI 與 MCP 孤兒進程：** 找出沒有父進程或閒置超過設定時間（2、4 或 8 小時）的 AI 代理與 MCP 伺服器。僅透過 `KERN_PROCARGS2` 讀取 `argc/argv`，從不讀取 `envp`，因此絕不會存取環境變數與 API 金鑰。由 `launchd` 管理的進程與白名單項目會保持不動。
- **隱私權檢查：** 唯讀 TCC 權限稽核（針對使用者授權使用 `tccutil reset`）、依需求擷取目前 UID 進程的運作中通訊端快照，以及跨 Safari、Chrome、Edge、Brave、Arc 與 Firefox 的唯讀瀏覽器擴充功能稽核與風險評級。
- **即時儀表盤：** 顯示已用、可用、可清除與可用空間，其中「可用」與 Finder 一致。漸進式磁碟使用圓環會在掃描時動態顯示類別進度與即時位元組數，並搭配重新設計的最近操作記錄卡片（相對日期、等比例釋放空間長條，以及 `垃圾桶` / `永久` / `混合` 模式標籤）。

### 🧠 原生 macOS 與 Apple Intelligence
- 裝置端 `FoundationModels` 會將項目分類為安全、注意或危險，並提供串流說明，設定中也提供 Apple Intelligence 儲存空間概覽。
- 透過 **6 個 App Intents** 實現 Siri 與捷徑自動化，破壞性操作需要驗證。
- 原生 Swift 6 / SwiftUI Liquid Glass 介面，配備 `48pt` 導覽列、鍵盤快速鍵（`⌘1`–`⌘9`、`⌘Y`、`⌘,`、`⌘F`）與 **14 種語言**（含從右至左的阿拉伯文）。

<details>
<summary>技術細節</summary>

- **效能與 Shell：** `ScanResourcePolicy`（`Economy` / `Power`，兩種模式涵蓋相同類別；逾時的類別與目錄大小計算會以 `2×` 逾時時間重試一次，失敗則改為 `大小未知`）、搭配 `CancellationFlag` 的池外 `BlockingIO` 執行器、`CleanupEventBatcher`、單次 `UserShellEnvironment` `PATH` 快取（支援 `fish` / `nushell` 引號規則）、`DarwinUserDirectories` 安全防護，以及透過 `loginwindow` 重新啟動系統。
- **解除安裝器與大小計算：** 單次 `ResidualScanIndex`（`URLResourceValues` 批次快照）、進程內 `SecStaticCode` 簽章驗證、迭代式 POSIX 目錄大小計算（`fstatat` 搭配 `SF_DATALESS` 與 inode 迴圈防護）、保留含版本號的 plist 名稱（例如 `python3.8.plist`），以及檢查使用中的 `homebrew.mxcl.*` / `homebrew.cask.*` / MacPorts / Nix 服務。
- **系統與隱私 API：** 用於 `TCC.db` 的唯讀 SQLite URI（`?mode=ro&immutable=1`）、`libproc`（`proc_pidfdinfo`）通訊端快照、透過 Apple Events 導覽 Chromium 擴充功能分頁（含剪貼簿備援）。
- **App Intents：** `GetStorageStatusIntent`（唯讀），以及受 `.requiresAuthentication` 保護的 `CleanCategoryIntent`、`CleanDeveloperCachesIntent`、`EmptyTrashIntent`、`RunScheduledCleanupIntent` 與 `CleanOrphanedAIAgentsIntent`。
- **介面容器：** `GlassEffectContainer`、`HSplitView`、`LazyVStack`。
- **在地化（14 種）：** 英文、俄文、烏克蘭文、德文、法文、西班牙文、義大利文、日文、簡體中文、繁體中文、韓文、波蘭文、巴西葡萄牙文、阿拉伯文。

</details>

完整功能說明請見 [MacOSCleaner Wiki](https://github.com/AlexTkDev/MacOSCleaner/wiki)。實用清理教學請見 [Developer Cleanup Guides](https://alextkdev.github.io/MacOSCleaner/guides/)。

---

<a id="build-from-source"></a>
## 🛠️ 從原始碼建置

**事前需求：** macOS 26.0+、Xcode 26+、[XcodeGen](https://github.com/yonaskolb/XcodeGen)。

```bash
git clone https://github.com/AlexTkDev/MacOSCleaner.git
cd MacOSCleaner/MacOSCleaner
xcodegen
open MacOSCleaner.xcodeproj
```

使用 **⌘R** 建置並執行，或使用 **⌘U** 執行測試。

### 驗證發行校驗碼與簽章

將下載的 `.dmg` 校驗碼與 [GitHub Releases](https://github.com/AlexTkDev/MacOSCleaner/releases) 上公布的 SHA-256 值進行比對：

```bash
shasum -a 256 MacOSCleaner.dmg
codesign -dv --verbose=4 /Applications/MacOSCleaner.app
```

## ⚠️ 已知限制

- **並非防毒軟體：** 啟動檢查會檢視簽章、二進位檔與啟動路徑，而非惡意軟體資料庫。
- **TCC 存取權：** 讀取使用者 `TCC.db` 需要「完全取用磁碟」權限；系統 `TCC.db` 受 SIP 保護。`tccutil reset` 會重置先前決定，但不會阻擋未來提示。
- **更新後的完全取用磁碟：** 由於 ad-hoc 建置每次更新都會變更 `CDHash`，macOS 可能會繼續忽略舊項目。請在 **系統設定 → 隱私權與安全性 → 完全取用磁碟** 中選取 `MacOSCleaner`，按一下 `−` 移除後再重新加入。在 macOS 27.3+ 上，Partial FDA 矩陣會分別檢查個別授權。
- **Spotlight 已停用：** 設定 `mdutil -a -i off` 時，應用程式清單仍可運作；`mdfind` 查詢會被略過，Spotlight 欄位資訊會較少。
- **外接卷宗：** 自動清理絕不會以 `/Volumes` 根目錄為目標。Time Machine 備份與系統資料夾（`.Spotlight-V100`、`.Trashes`）維持封鎖，唯讀或已退出卷宗的錯誤會直接回報。
- **通訊端稽核（`EPERM`）：** 非 root 權限下 `proc_pidfdinfo` 只會讀取目前使用者擁有的通訊端；root 常駐程式會顯示 `EPERM`。
- **瀏覽器擴充功能：** 檢查為唯讀操作；按一下會開啟瀏覽器的管理頁面（若拒絕「自動化」權限則會複製其 URL）。
- **僅依需求執行：** 在兩次啟動之間不會有任何背景程式運作。

---

<a id="community"></a>
## ⭐️ 支援與社群

如果你覺得 MacOSCleaner 有用，歡迎在 GitHub 上給它一顆 ⭐️。這有助於更多使用者發掘此專案，並直接支持後續開發。

- <a href="https://github.com/AlexTkDev/MacOSCleaner/stargazers"><img src="https://img.shields.io/badge/GitHub-⭐️_Star_Repository-gold?style=flat&logo=github&logoColor=black" alt="為儲存庫加星" align="absmiddle"></a> — [為儲存庫加星](https://github.com/AlexTkDev/MacOSCleaner/stargazers) 並關注版本以接收更新通知。
- <a href="https://github.com/AlexTkDev/MacOSCleaner/discussions"><img src="https://img.shields.io/badge/Discussions-Forum-181717?style=flat&logo=discourse&logoColor=white" alt="討論區" align="absmiddle"></a> — [提問、提出功能建議並分享意見回饋。](https://github.com/AlexTkDev/MacOSCleaner/discussions)
- <a href="https://github.com/AlexTkDev/MacOSCleaner/issues"><img src="https://img.shields.io/badge/Issues-Tracker-E5534B?style=flat&logo=instabug&logoColor=white" alt="問題追蹤" align="absmiddle"></a> — [回報錯誤或建議規則改進。](https://github.com/AlexTkDev/MacOSCleaner/issues)
- <a href="https://github.com/AlexTkDev/MacOSCleaner/wiki"><img src="https://img.shields.io/badge/Wiki-Documentation-238636?style=flat&logo=gitbook&logoColor=white" alt="文件" align="absmiddle"></a> — [架構概覽與開發者指南。](https://github.com/AlexTkDev/MacOSCleaner/wiki)
- <a href="https://github.com/AlexTkDev/MacOSCleaner/discussions/66"><img src="https://img.shields.io/badge/Roadmap-3.3.0_in_development-8957E5?style=flat&logo=github&logoColor=white" alt="MacOSCleaner 3.3.0 開發中" align="absmiddle"></a> — [MacOSCleaner 3.3.0 開發中](https://github.com/AlexTkDev/MacOSCleaner/discussions/66)

<details>
<summary><b>🏅 精選與收錄</b> - 40+ 個 Mac 應用程式目錄</summary>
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
  <a href="https://alextkdev.github.io/MacOSCleaner/#footer-partners-heading" title="All MacOS Cleaner partners"><img src="assets/badges/all-partners-dark.svg" alt="查看所有合作夥伴" height="38"></a>
</p>

</details>
<br>

> *備註：發起 Pull Request 前請先參閱 [`CONTRIBUTING.md`](CONTRIBUTING.md)。所有貢獻皆受專案的[貢獻者授權協議（CLA）](CLA.md)規範。*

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
      <a href="https://github.com/AlexTkDev"><img src="https://img.shields.io/badge/GitHub-Follow_%40AlexTkDev-181717?style=flat&logo=github" alt="在 GitHub 上追蹤"></a>
      <a href="https://orcid.org/0009-0002-8907-5406"><img src="https://img.shields.io/badge/ORCID-0009--0002--8907--5406-A6CE39?style=flat&logo=orcid&logoColor=white" alt="ORCID"></a>
      <a href="https://ko-fi.com/alextkdev"><img src="https://img.shields.io/badge/Ko--fi-Support-F16061?style=flat&logo=ko-fi&logoColor=white" alt="Ko-fi"></a>
      <a href="DONATE.md"><img src="https://img.shields.io/badge/Donate-Crypto-F7931A?style=flat&logo=bitcoin&logoColor=white" alt="贊助"></a>
    </td>
  </tr>
</table>

> 引用參考：[`CITATION.cff`](CITATION.cff)

---

## 📄 授權條款

雙重授權：
- **[GNU GPLv3 + Commons Clause v1.0（非商業）](LICENSE)** — 僅免費提供個人非商業使用、學術/教育專案、測試與上游貢獻。禁止商業轉售、付費服務及商業重新授權。
- **商業授權 / 許可** — 任何法人或個人在進行任何商業使用（包含企業內部使用、企業部署、客戶委託專案、付費服務或專有散佈）前，皆須事先取得許可。授權洽詢請透過 [GitHub (@AlexTkDev)](https://github.com/AlexTkDev) 或 [LinkedIn](https://www.linkedin.com/in/aleksandrtk/) 聯繫作者。
- **AI、TDM 與自動化代理限制** — 嚴格禁止 AI/ML 訓練、文字與資料探勘（TDM）、RAG/雲端程式碼庫索引以及自主代理程式碼複製（依據 `Directive (EU) 2019/790 Art. 4(3)` 與 `EU AI Act Art. 53(1)(c)` 退出條款；詳見 [`LICENSE`](LICENSE)、[`.well-known/tdmrep.json`](.well-known/tdmrep.json) 與 [`ai.txt`](ai.txt)）。

> **商標聲明**：本授權不授予在修改版本或第三方再散佈中使用專案名稱（"MacOSCleaner"、"MacOS Cleaner"）、標誌、圖示或品牌的權利。
