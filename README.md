<div align="center">
  <h1 align="center">
    <img src=".github/logo.png?v=3" alt="MacOS Cleaner Logo" width="130"><br>
    <b>MacOS Cleaner</b>
  </h1>
  <p>
    Free, native, privacy-first cleaner and application uninstaller for macOS.<br>
    Built with Swift 6 and SwiftUI. Review everything before cleaning. Deleted files go to Trash by default.
  </p>

  <p>
    <strong>Requirements: macOS 26.0 or later. Apple Silicon only (Intel Macs are not supported).</strong>
  </p>

  <p>
    <a href="README.md"><img src="https://img.shields.io/badge/English-007AFF?style=flat" alt="English"></a>
    <a href="README.zh-CN.md"><img src="https://img.shields.io/badge/%E7%AE%80%E4%BD%93%E4%B8%AD%E6%96%87-333333?style=flat" alt="简体中文"></a>
    <a href="README.zh-TW.md"><img src="https://img.shields.io/badge/%E7%B9%81%E9%AB%94%E4%B8%AD%E6%96%87-333333?style=flat" alt="繁體中文"></a>
    <a href="README.ja.md"><img src="https://img.shields.io/badge/%E6%97%A5%E6%9C%AC%E8%AA%9E-333333?style=flat" alt="日本語"></a>
    <a href="README.ko.md"><img src="https://img.shields.io/badge/%ED%95%9C%EA%B5%AD%EC%96%B4-333333?style=flat" alt="한국어"></a>
    <a href="README.es.md"><img src="https://img.shields.io/badge/Espa%C3%B1ol-333333?style=flat" alt="Español"></a>
    <a href="README.pt-BR.md"><img src="https://img.shields.io/badge/Portugu%C3%AAs%20%28BR%29-333333?style=flat" alt="Português (BR)"></a>
  </p>

  <p>
    <a href="https://github.com/AlexTkDev/MacOSCleaner/releases/latest/download/MacOSCleaner.dmg"><img src="https://img.shields.io/badge/Direct_Download-.dmg-007AFF?style=for-the-badge&logo=apple&logoColor=white" alt="Download DMG"></a>
    &nbsp;
    <a href="https://alextkdev.github.io/MacOSCleaner/"><img src="https://img.shields.io/badge/Official_Website-Visit_Site-238636?style=for-the-badge&logo=safari&logoColor=white" alt="Official Website"></a> &nbsp; <a href="https://github.com/AlexTkDev/MacOSCleaner"><img src="https://img.shields.io/github/stars/AlexTkDev/MacOSCleaner?style=for-the-badge&logo=github&label=Star%20on%20GitHub&color=f5c518" alt="Star MacOSCleaner on GitHub"></a>
  </p>

  <p>
    <a href="https://github.com/AlexTkDev/MacOSCleaner/releases/latest"><img src="https://img.shields.io/github/v/release/AlexTkDev/MacOSCleaner?style=flat&logo=apple&logoColor=white&color=007AFF" alt="Release"></a>
    <a href="https://github.com/AlexTkDev/MacOSCleaner/actions/workflows/build.yml"><img src="https://img.shields.io/github/actions/workflow/status/AlexTkDev/MacOSCleaner/build.yml?branch=release&style=flat&label=CI" alt="CI"></a>
    <a href="https://github.com/AlexTkDev/MacOSCleaner/releases"><img src="https://img.shields.io/github/downloads/AlexTkDev/MacOSCleaner/total?style=flat" alt="Downloads"></a>
    <a href="https://github.com/AlexTkDev/MacOSCleaner/commits/release"><img src="https://img.shields.io/github/last-commit/AlexTkDev/MacOSCleaner/release?style=flat" alt="Last commit"></a>
    <a href="https://apple.com"><img src="https://img.shields.io/badge/macOS-26%2B-black?style=flat&logo=apple&logoColor=white" alt="macOS 26+"></a>
    <a href="https://swift.org"><img src="https://img.shields.io/badge/Swift-6.0-FA7343?style=flat&logo=swift&logoColor=white" alt="Swift 6"></a>
    <a href="https://developer.apple.com/xcode/swiftui/"><img src="https://img.shields.io/badge/SwiftUI-Native-0071E3?style=flat&logo=swift&logoColor=white" alt="SwiftUI"></a>
    <img src="https://img.shields.io/badge/Languages-14-success?style=flat" alt="Languages: 14">
    <a href="LICENSE"><img src="https://img.shields.io/badge/License-GPLv3%2BCommons-blue?style=flat" alt="License"></a>
    <a href="SECURITY.md"><img src="https://img.shields.io/badge/Security-Policy-blue?style=flat" alt="Security Policy"></a>
  </p>

  <p>
    <a href="https://trendshift.io/repositories/105013" target="_blank" rel="noopener">
      <img src="https://trendshift.io/api/badge/trendshift/repositories/105013/daily?language=Swift" alt="#10 Swift Repository Of The Day on Trendshift" width="250" height="55">
    </a>
    <a href="https://theusefulmedia.com/apps/usefuls/2026/macoscleaner/?utm_source=badge"><img src="https://theusefulmedia.com/apps/api/usefuls/badge/macoscleaner--mac.svg?t=dark" alt="The Usefuls 2026: Mac App of the Year" height="55">
</a>
  </p>

  <p>
    <a href="#features">✨ Features</a> &nbsp;•&nbsp;
    <a href="#demo">🎬 Demo</a> &nbsp;•&nbsp;
    <a href="#build-from-source">🛠️ Build from Source</a> &nbsp;•&nbsp;
    <a href="https://github.com/AlexTkDev/MacOSCleaner/discussions/66">🗺️ Roadmap</a> &nbsp;•&nbsp;
    <a href="https://github.com/AlexTkDev/MacOSCleaner/wiki">📖 Documentation</a>
  </p>
</div>

---

<a id="safety"></a>
## 🛡️ Safety and Architecture

| Principle | Technical Implementation |
| :--- | :--- |
| **No Telemetry** | No background daemons, analytics, or remote logging. Only optional GitHub Releases update checks use the network (configurable in Settings). |
| **Safe Deletion** | Cleanup, Uninstaller, Disk Analyzer, Duplicates, and Startup Services move files to Trash (`trashItem(at:)`) by default. Bypass Trash is a Settings switch and is off by default. Package managers, Docker, simulator runtimes, DNS flush, and Time Machine thinning run the tool's own command and do not go through Trash. |
| **Protected Paths** | **System & SIP:** Refuses SIP paths, `/System`, `/bin`, `/sbin`, `/private`, font/icon caches (`com.apple.fontd`, `com.apple.iconservices`, `/Library/Fonts`, `~/Library/Fonts`), and per-user Darwin directories (`/var/folders/…/C`, `…/X`). `/Library` and `/usr` are refused except known cache and tool locations.<br>**User folders:** Protects Documents, Desktop, Downloads, Movies, Music, and Pictures. Files inside can be removed only when you pick them yourself (for example in Large Files or Duplicates).<br>**Secrets & IDEs:** Blocks `~/.ssh`, `~/.gnupg`, `.env`, `.npmrc`, `.yarnrc`, `.pypirc`, IDE folders (`.vscode`, `.idea`, `.zed`), and Finder favorites (`FavoriteItems.sfl3` / `.sfl4`). |
| **Non-Destructive Scan** | Scanning never quits apps or changes files. Cleaning asks open apps to quit and never force-quits them. |
| **Your Data Stays Yours** | Leftovers that look like licenses, game saves, keys, documents, databases, or virtual machine disks are listed with a reason but never preselected. The same applies to files shared with another installed app from the same vendor. |
| **Source-Available** | Native Swift 6 with actors and structured concurrency. Core cleanup and scan rules live in readable source. |
| **On-Device AI** | File hashes and `FoundationModels` explanations run locally on your Mac with no cloud calls. |
| **Native UI** | Built with SwiftUI and macOS 26 Liquid Glass materials. No Electron or web wrappers. |

---

<a id="demo"></a>
## 🎬 Demo & Screenshots

<p align="center">
  <a href="https://youtu.be/WRcOeyLliuE">
    <img src="https://img.shields.io/badge/▶️_Watch_on_YouTube-Demo_Video-FF0000?style=for-the-badge&logo=youtube&logoColor=white" alt="Watch Demo Video on YouTube">
  </a>
  <a href="https://youtu.be/WRcOeyLliuE">
    <img src="assets/screenshots/Dashboard_v3-2.png" alt="Watch MacOSCleaner demo on YouTube" width="90%">
  </a>
</p>

<p align="center">
  <img src="assets/screenshots/Cleanup_Scan_v3-2.png" width="48%" alt="Smart Cleanup">
  <img src="assets/screenshots/Uninstaller_2_versions_v3-2.png" width="48%" alt="App Uninstaller">
</p>
<p align="center">
  <img src="assets/screenshots/Privacy_v3-2.png" width="48%" alt="Privacy Inspector">
  <img src="assets/screenshots/Disk_analyzer_v3-2.png" width="48%" alt="Disk Space Analyzer">
</p>

<p align="center">
  <a href="assets/screenshots">View high-resolution screenshots</a>
</p>

---

## 🚀 Quick Download & Install

1. **Direct Download:** Grab [`MacOSCleaner.dmg`](https://github.com/AlexTkDev/MacOSCleaner/releases/latest/download/MacOSCleaner.dmg) (release notes and SHA-256 on [GitHub Releases](https://github.com/AlexTkDev/MacOSCleaner/releases/latest)).
2. **Mount & Drag:** Open the `.dmg` and drag `MacOSCleaner.app` into `/Applications`.
3. **If macOS says it can't verify MacOSCleaner:** On macOS 26, Gatekeeper can block the first launch (“Apple could not verify “MacOSCleaner” is free of malware”) because the app is ad-hoc signed. Only do this with the DMG from the official [GitHub Releases](https://github.com/AlexTkDev/MacOSCleaner/releases/latest) page.
   1. Move `MacOSCleaner.app` to `/Applications` (step 2).
   2. Try to open it once. Then go to **System Settings → Privacy & Security**, scroll down, click **Open Anyway**, and confirm.
   3. Or, in Terminal:

      ```bash
      xattr -dr com.apple.quarantine /Applications/MacOSCleaner.app
      ```

      > *This clears the quarantine flag macOS sets on that download. It does not change the app or system security.*

---

<a id="features"></a>
## ✨ Features

### 🧹 Smart Cleanup
- **41 cleanup categories:** Covers system caches, user logs, browser caches, **311** applications, and **117** developer toolchains (Xcode, Docker, `uv`, `mise`, Rust, Go `modcache`, Python, Node, CocoaPods).
- **Project & AI caches:** Detects old project build folders (checked by project markers), forgotten installers (`.dmg`, `.pkg`, `.iso`, `.zip` inspected without mounting), local AI models (Ollama, Hugging Face, LM Studio, MLX, Whisper), Claude Code and WhisperKit caches, and safe Time Machine snapshot thinning (`thinlocalsnapshots`).
- **Browser safety:** Targets exact cache templates per bundle ID — profiles and extensions stay untouched. Review-only items are unchecked by default.
- **Scan modes:** **Economy** (utility priority) or **Power** (performance cores, high priority) in Settings → Cleanup, applied across all scan sections. First launch picks the mode from hardware (≤ 4 P-cores or ≤ 8 GB RAM defaults to Economy; higher-core Apple Silicon defaults to Power), and Power steps down to Economy in Low Power Mode or under thermal pressure.
- **Large files, backups & Homebrew:** Large & Old Files lists items over 50, 100, or 500 MB with last-opened dates. iOS backups are grouped per device. `brew autoremove` is a separate item. **Select All** never ticks user data.
- **Exclusions & history:** Exclude folders and volumes from every scan in Settings → Cleanup. Permanent cleanups report the APFS free-space change, history opens with `⌘Y`, and debug logs appear only when debug mode is on.

### 🗑️ App Uninstaller & Leftovers
- **Broad discovery:** Finds apps in `/Applications`, `~/Applications`, and writable `/Volumes/.../Applications` (including symlinked `.app` targets), even when Spotlight indexing is off.
- **Deep leftover scan:** Indexes **30** evidence signals and **2,640** known remnant paths using bounded concurrency and low memory.
- **3-stage removal:** Sends a quit request, runs `launchd` bootout, then moves files to Trash. If an app does not quit (for example due to an unsaved document), removal stops and nothing is deleted. Includes Dock cleanup, inline TCC chips, Intel-only badges, and word-boundary matching to avoid false positives.
- **Filters & Reset Data:** Sort by size, last use, or name, and filter unused (3/6/12 months) and Intel apps. **Reset Data** clears an app's selected files while keeping the app installed.
- **Multi-version & permissions:** With multiple versions installed, removing one deletes only its `.app` and keeps shared data. Root-owned apps prompt for an administrator password, and permission errors link to App Management and Full Disk Access settings.
- **Standalone Leftovers scanner:** Groups remnants by app, finds orphaned Homebrew Caskroom entries, supports admin escalation, organizes `LaunchAgents`/`LaunchDaemons` under `Launch Agents`, and skips active Homebrew, MacPorts, and Nix services so CLI tools are not flagged.
- **Restart notice:** Shows a restart banner when removing system daemons, `.kext`/`.systemextension` bundles, privileged helpers, or hardware plug-ins.

### 🗂️ Duplicate Finder & Disk Space Analyzer
- **Duplicate Finder:** Master-Detail split view with a 3-stage check (size → 4 KB header SHA-256 → full SHA-256), Quick Look (`Space`), high-res photo previews, middle-truncated paths, and `Select All Duplicates` / `Deselect All`. Files are hashed again before removal, changed files are skipped, and one intact copy always stays. APFS clones and hardlinks are marked, and the reclaimable size accounts for them.
- **Disk Space Analyzer:** On-demand folder drill-down with breadcrumbs, APFS allocated block sizing (`totalFileAllocatedSizeKey`), hardlink deduplication, Quick Look (`Space`), and category filters (Videos, Audio, Photos, Apps, Documents, Archives).
- Both tools accept a dropped folder, skip offloaded iCloud files without downloading them, and only scan external volumes you pick.

### ⚙️ Processes, Startup Services & Privacy
- **Processes & Startup Services:** Live CPU/RAM monitor (safeguarding `kernel_task` and `launchd`) plus Startup Services grouping LaunchAgents, LaunchDaemons, and Login Items (`sfltool dumpbtm`) with code-signature checks (`Needs Attention` filter), disable/bootout, and removal. Disabling a startup item does not close its app if you have it open.
- **AI & MCP Orphans:** Finds AI agents and MCP servers left running without a parent process or idle past a set limit (2, 4, or 8 hours). Reads only `argc/argv` via `KERN_PROCARGS2` and never reads `envp`, so environment variables and API keys are never accessed. Processes managed by `launchd` and your whitelist are left alone.
- **Privacy Inspector:** Read-only TCC permission audit (`tccutil reset` for user grants), on-demand active socket snapshot for current-UID processes, and read-only browser extension audit with risk ratings across Safari, Chrome, Edge, Brave, Arc, and Firefox.
- **Live Dashboard:** Shows Used, Free, Purgeable, and Available space, with Available matching Finder. Progressive disk-usage rings animate category progress and live byte counts while scanning, paired with redesigned Recent Operations cards (relative dates, proportional freed-space bars, and `Trash` / `Permanent` / `Mixed` mode chips).

### 🧠 Native macOS & Apple Intelligence
- On-device `FoundationModels` classifies items as safe, caution, or danger with streaming explanations and an Apple Intelligence storage overview in Settings.
- Siri and Shortcuts automation via **6 App Intents**, with authentication required for destructive actions.
- Native Swift 6 / SwiftUI Liquid Glass interface with a `48pt` navigation rail, keyboard shortcuts (`⌘1`–`⌘9`, `⌘Y`, `⌘,`, `⌘F`), and **14 languages** (including RTL Arabic).

<details>
<summary>Technical details</summary>

- **Performance & Shell:** `ScanResourcePolicy` (`Economy` / `Power`, same categories in both modes; timed-out categories and directory sizing retry once at `2×` timeout with `Size unknown` fallback), off-pool `BlockingIO` executor with `CancellationFlag`, `CleanupEventBatcher`, single-flight `UserShellEnvironment` `PATH` cache (`fish` / `nushell` quoting), `DarwinUserDirectories` safety guards, and system restart via `loginwindow`.
- **Uninstaller & Sizing:** single-pass `ResidualScanIndex` (`URLResourceValues` bulk snapshot), in-process `SecStaticCode` signature verification, iterative POSIX directory sizing (`fstatat` with `SF_DATALESS` and inode cycle guards), versioned plist name preservation (for example `python3.8.plist`), and active `homebrew.mxcl.*` / `homebrew.cask.*` / MacPorts / Nix service checks.
- **System & Privacy APIs:** read-only SQLite URI (`?mode=ro&immutable=1`) for `TCC.db`, `libproc` (`proc_pidfdinfo`) socket snapshots, Chromium extension tab navigation via Apple Events (with clipboard fallback).
- **App Intents:** `GetStorageStatusIntent` (read-only), plus `.requiresAuthentication`-guarded `CleanCategoryIntent`, `CleanDeveloperCachesIntent`, `EmptyTrashIntent`, `RunScheduledCleanupIntent`, and `CleanOrphanedAIAgentsIntent`.
- **UI Containers:** `GlassEffectContainer`, `HSplitView`, `LazyVStack`.
- **Localizations (14):** English, Russian, Ukrainian, German, French, Spanish, Italian, Japanese, Simplified & Traditional Chinese, Korean, Polish, Brazilian Portuguese, Arabic.

</details>

Complete feature breakdowns live in the [MacOSCleaner Wiki](https://github.com/AlexTkDev/MacOSCleaner/wiki). Practical cleanup walkthroughs live in [Developer Cleanup Guides](https://alextkdev.github.io/MacOSCleaner/guides/).

---

<a id="build-from-source"></a>
## 🛠️ Build from Source

**Prerequisites:** macOS 26.0+, Xcode 26+, [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```bash
git clone https://github.com/AlexTkDev/MacOSCleaner.git
cd MacOSCleaner/MacOSCleaner
xcodegen
open MacOSCleaner.xcodeproj
```

Build and run with **⌘R**, or run tests with **⌘U**.

### Verify Release Checksums & Signature

Compare the downloaded `.dmg` checksum against the SHA-256 value published on [GitHub Releases](https://github.com/AlexTkDev/MacOSCleaner/releases):

```bash
shasum -a 256 MacOSCleaner.dmg
codesign -dv --verbose=4 /Applications/MacOSCleaner.app
```

## ⚠️ Known Limitations

- **Not an antivirus:** Startup checks inspect signatures, binaries, and launch paths — not malware databases.
- **TCC access:** User `TCC.db` reads require Full Disk Access; system `TCC.db` is SIP-protected. `tccutil reset` resets prior decisions rather than blocking future prompts.
- **Full Disk Access after updates:** Because ad-hoc builds change `CDHash` on each update, macOS can keep ignoring the old entry. Select `MacOSCleaner` in **System Settings → Privacy & Security → Full Disk Access**, click `−`, and add it again. On macOS 27.3+, the Partial FDA matrix checks individual grants separately.
- **Spotlight disabled:** App listing still works when `mdutil -a -i off` is set; `mdfind` lookups are skipped and Spotlight fields are thinner.
- **External volumes:** Auto-cleanup never targets `/Volumes` roots. Time Machine backups and OS folders (`.Spotlight-V100`, `.Trashes`) stay blocked, and read-only/ejected volume errors are reported directly.
- **Socket audit (`EPERM`):** Non-root `proc_pidfdinfo` reads only sockets owned by the current user; root daemons show `EPERM`.
- **Browser extensions:** Inspection is read-only; clicking opens the browser's management page (or copies its URL if Automation is denied).
- **On-demand only:** Nothing runs in the background between launches.

---

<a id="community"></a>
## ⭐️ Support & Community

If you find MacOSCleaner useful, please consider giving it a ⭐️ on GitHub. It helps more users discover the project and directly supports ongoing development.

- <a href="https://github.com/AlexTkDev/MacOSCleaner/stargazers"><img src="https://img.shields.io/badge/GitHub-⭐️_Star_Repository-gold?style=flat&logo=github&logoColor=black" alt="Star Repository" align="absmiddle"></a> — [Star the repository](https://github.com/AlexTkDev/MacOSCleaner/stargazers) and watch releases for update notifications.
- <a href="https://github.com/AlexTkDev/MacOSCleaner/discussions"><img src="https://img.shields.io/badge/Discussions-Forum-181717?style=flat&logo=discourse&logoColor=white" alt="Discussions" align="absmiddle"></a> — [Ask questions, propose features, and share feedback.](https://github.com/AlexTkDev/MacOSCleaner/discussions)
- <a href="https://github.com/AlexTkDev/MacOSCleaner/issues"><img src="https://img.shields.io/badge/Issues-Tracker-E5534B?style=flat&logo=instabug&logoColor=white" alt="Issue Tracker" align="absmiddle"></a> — [Report bugs or suggest rule improvements.](https://github.com/AlexTkDev/MacOSCleaner/issues)
- <a href="https://github.com/AlexTkDev/MacOSCleaner/wiki"><img src="https://img.shields.io/badge/Wiki-Documentation-238636?style=flat&logo=gitbook&logoColor=white" alt="Documentation" align="absmiddle"></a> — [Architecture overview and developer guides.](https://github.com/AlexTkDev/MacOSCleaner/wiki)
- <a href="https://github.com/AlexTkDev/MacOSCleaner/discussions/66"><img src="https://img.shields.io/badge/Roadmap-3.3.0_in_development-8957E5?style=flat&logo=github&logoColor=white" alt="MacOSCleaner 3.3.0 in development" align="absmiddle"></a> — [MacOSCleaner 3.3.0 in development](https://github.com/AlexTkDev/MacOSCleaner/discussions/66)

<details>
<summary><b>🏅 Featured & Listed On</b> · 60+ directories, lists and reviews worldwide</summary>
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
  <a href="https://alextkdev.github.io/MacOSCleaner/#footer-partners-heading" title="All MacOS Cleaner partners"><img src="assets/badges/all-partners-dark.svg" alt="See all partners" height="38"></a>
</p>

</details>
<br>

> *Note: See [`CONTRIBUTING.md`](CONTRIBUTING.md) before opening a pull request. Contributions are subject to the project's [Contributor License Agreement (CLA)](CLA.md).*

---

## 👨‍💻 Author

<table>
  <tr>
    <td width="72" align="center" valign="middle">
      <a href="https://github.com/AlexTkDev">
        <img src="https://github.com/AlexTkDev.png" width="64" height="64" alt="AlexTkDev">
      </a>
    </td>
    <td>
      <strong>Aleksandr (AlexTkDev)</strong><br>
      <a href="https://github.com/AlexTkDev"><img src="https://img.shields.io/badge/GitHub-Follow_%40AlexTkDev-181717?style=flat&logo=github" alt="Follow on GitHub"></a>
      <a href="https://orcid.org/0009-0002-8907-5406"><img src="https://img.shields.io/badge/ORCID-0009--0002--8907--5406-A6CE39?style=flat&logo=orcid&logoColor=white" alt="ORCID"></a>
      <a href="https://ko-fi.com/alextkdev"><img src="https://img.shields.io/badge/Ko--fi-Support-F16061?style=flat&logo=ko-fi&logoColor=white" alt="Ko-fi"></a>
      <a href="DONATE.md"><img src="https://img.shields.io/badge/Donate-Crypto-F7931A?style=flat&logo=bitcoin&logoColor=white" alt="Donate"></a>
    </td>
  </tr>
</table>

> Citation reference: [`CITATION.cff`](CITATION.cff)

---

## 📄 License

Dual-licensed:
- **[GNU GPLv3 + Commons Clause v1.0 (Non-Commercial)](LICENSE)** — free solely for personal non-commercial use, academic/educational projects, testing, and upstream contributions. Commercial resale, paid services, and commercial re-licensing are prohibited.
- **Commercial License / Permission** — required before any commercial use by a legal entity or an individual (including internal business use, enterprise deployment, client work, paid services, or proprietary distribution). Contact the author via [GitHub (@AlexTkDev)](https://github.com/AlexTkDev) or [LinkedIn](https://www.linkedin.com/in/aleksandrtk/) for licensing inquiries.
- **AI, TDM & Automated Agent Restrictions** — AI/ML training, Text and Data Mining (TDM), RAG/cloud codebase indexing, and autonomous agent code cloning are strictly prohibited (`Directive (EU) 2019/790 Art. 4(3)` & `EU AI Act Art. 53(1)(c)` opt-out; see [`LICENSE`](LICENSE), [`.well-known/tdmrep.json`](.well-known/tdmrep.json), and [`ai.txt`](ai.txt)).

> **Trademark Notice**: The license does not grant permission to use the project names ("MacOSCleaner", "MacOS Cleaner"), logos, icons, or branding in modified versions or third-party redistributions.
