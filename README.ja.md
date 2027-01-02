<div align="center">
  <h1 align="center">
    <img src=".github/logo.png?v=3" alt="MacOS Cleaner Logo" width="130"><br>
    <b>MacOS Cleaner</b>
  </h1>
  <p>
    無料・ネイティブ・プライバシー重視の macOS クリーナーおよびアプリアンインストーラー。<br>
    Swift 6 と SwiftUI で構築。クリーニング前にすべての内容を確認可能。削除したファイルはデフォルトでゴミ箱へ移動します。
  </p>

  <p>
    <strong>動作環境: macOS 26.0 以降。Apple Silicon 専用（Intel Mac は非対応）。</strong>
  </p>

  <p>
    <a href="README.md"><img src="https://img.shields.io/badge/English-333333?style=flat" alt="English"></a>
    <a href="README.zh-CN.md"><img src="https://img.shields.io/badge/%E7%AE%80%E4%BD%93%E4%B8%AD%E6%96%87-333333?style=flat" alt="简体中文"></a>
    <a href="README.zh-TW.md"><img src="https://img.shields.io/badge/%E7%B9%81%E9%AB%94%E4%B8%AD%E6%96%87-333333?style=flat" alt="繁體中文"></a>
    <a href="README.ja.md"><img src="https://img.shields.io/badge/%E6%97%A5%E6%9C%AC%E8%AA%9E-007AFF?style=flat" alt="日本語"></a>
    <a href="README.ko.md"><img src="https://img.shields.io/badge/%ED%95%9C%EA%B5%AD%EC%96%B4-333333?style=flat" alt="한국어"></a>
    <a href="README.es.md"><img src="https://img.shields.io/badge/Espa%C3%B1ol-333333?style=flat" alt="Español"></a>
    <a href="README.pt-BR.md"><img src="https://img.shields.io/badge/Portugu%C3%AAs%20%28BR%29-333333?style=flat" alt="Português (BR)"></a>
  </p>

  <p>
    <a href="https://github.com/AlexTkDev/MacOSCleaner/releases/latest/download/MacOSCleaner.dmg"><img src="https://img.shields.io/badge/Direct_Download-.dmg-007AFF?style=for-the-badge&logo=apple&logoColor=white" alt="DMG をダウンロード"></a>
    &nbsp;
    <a href="https://alextkdev.github.io/MacOSCleaner/"><img src="https://img.shields.io/badge/Official_Website-Visit_Site-238636?style=for-the-badge&logo=safari&logoColor=white" alt="公式サイト"></a> &nbsp; <a href="https://github.com/AlexTkDev/MacOSCleaner"><img src="https://img.shields.io/github/stars/AlexTkDev/MacOSCleaner?style=for-the-badge&logo=github&label=Star%20on%20GitHub&color=f5c518" alt="GitHub で MacOSCleaner にスターを付ける"></a>
  </p>

  <p>
    <a href="https://github.com/AlexTkDev/MacOSCleaner/releases/latest"><img src="https://img.shields.io/github/v/release/AlexTkDev/MacOSCleaner?style=flat&logo=apple&logoColor=white&color=007AFF" alt="Release"></a>
    <a href="https://github.com/AlexTkDev/MacOSCleaner/actions/workflows/build.yml"><img src="https://img.shields.io/github/actions/workflow/status/AlexTkDev/MacOSCleaner/build.yml?branch=release&style=flat&label=CI" alt="CI"></a>
    <a href="https://github.com/AlexTkDev/MacOSCleaner/releases"><img src="https://img.shields.io/github/downloads/AlexTkDev/MacOSCleaner/total?style=flat" alt="Downloads"></a>
    <a href="https://github.com/AlexTkDev/MacOSCleaner/commits/release"><img src="https://img.shields.io/github/last-commit/AlexTkDev/MacOSCleaner/release?style=flat" alt="Last commit"></a>
    <a href="https://apple.com"><img src="https://img.shields.io/badge/macOS-26%2B-black?style=flat&logo=apple&logoColor=white" alt="macOS 26+"></a>
    <a href="https://swift.org"><img src="https://img.shields.io/badge/Swift-6.0-FA7343?style=flat&logo=swift&logoColor=white" alt="Swift 6"></a>
    <a href="https://developer.apple.com/xcode/swiftui/"><img src="https://img.shields.io/badge/SwiftUI-Native-0071E3?style=flat&logo=swift&logoColor=white" alt="SwiftUI"></a>
    <img src="https://img.shields.io/badge/Languages-14-success?style=flat" alt="対応言語: 14">
    <a href="LICENSE"><img src="https://img.shields.io/badge/License-GPLv3%2BCommons-blue?style=flat" alt="ライセンス"></a>
    <a href="SECURITY.md"><img src="https://img.shields.io/badge/Security-Policy-blue?style=flat" alt="セキュリティポリシー"></a>
  </p>

  <p>
    <a href="https://trendshift.io/repositories/105013" target="_blank" rel="noopener">
      <img src="https://trendshift.io/api/badge/trendshift/repositories/105013/daily?language=Swift" alt="#10 Swift Repository Of The Day on Trendshift" width="250" height="55">
    </a>
    <a href="https://theusefulmedia.com/apps/usefuls/2026/macoscleaner/?utm_source=badge"><img src="https://theusefulmedia.com/apps/api/usefuls/badge/macoscleaner--mac.svg?t=dark" alt="The Usefuls 2026: Mac App of the Year" height="55">
</a>
  </p>

  <p>
    <a href="#features">✨ 機能</a> &nbsp;•&nbsp;
    <a href="#demo">🎬 デモ</a> &nbsp;•&nbsp;
    <a href="#build-from-source">🛠️ ソースからビルド</a> &nbsp;•&nbsp;
    <a href="https://github.com/AlexTkDev/MacOSCleaner/discussions/66">🗺️ ロードマップ</a> &nbsp;•&nbsp;
    <a href="https://github.com/AlexTkDev/MacOSCleaner/wiki">📖 ドキュメント</a>
  </p>
</div>

---

<a id="safety"></a>
## 🛡️ 安全性とアーキテクチャ

| 原則 | 技術的実装 |
| :--- | :--- |
| **テレメトリなし** | バックグラウンドデーモン、分析、リモートログ送信はありません。ネットワークを使うのはオプションの GitHub Releases 更新確認のみです（設定で変更可能）。 |
| **安全な削除** | クリーンアップ、アンインストーラー、ディスク容量分析、重複ファイル検索、スタートアップサービスはデフォルトでファイルをゴミ箱（`trashItem(at:)`）へ移動します。ゴミ箱をスキップする設定はデフォルトでオフです。パッケージマネージャー、Docker、シミュレーターランタイム、DNS フラッシュ、Time Machine スナップショット削減は各ツール自身のコマンドを実行し、ゴミ箱を経由しません。 |
| **保護されたパス** | **システムと SIP:** SIP パス、`/System`、`/bin`、`/sbin`、`/private`、フォント/アイコンキャッシュ（`com.apple.fontd`、`com.apple.iconservices`、`/Library/Fonts`、`~/Library/Fonts`）、ユーザー別 Darwin ディレクトリ（`/var/folders/…/C`、`…/X`）を拒否します。`/Library` と `/usr` は既知のキャッシュおよびツールの場所を除き拒否されます。<br>**ユーザーフォルダ:** 書類、デスクトップ、ダウンロード、ムービー、ミュージック、ピクチャを保護します。内部のファイルは自分で選択した場合（大容量ファイルや重複ファイル検索など）のみ削除できます。<br>**機密情報と IDE:** `~/.ssh`、`~/.gnupg`、`.env`、`.npmrc`、`.yarnrc`、`.pypirc`、IDE フォルダ（`.vscode`、`.idea`、`.zed`）、Finder のお気に入り（`FavoriteItems.sfl3` / `.sfl4`）をブロックします。 |
| **非破壊スキャン** | スキャン中にアプリを終了したりファイルを変更したりすることはありません。クリーンアップ時は起動中のアプリに終了を要求し、強制終了は行いません。 |
| **データはあなたのもの** | ライセンス、ゲームセーブデータ、キー、書類、データベース、仮想マシンディスクと思われる残存ファイルは理由とともに一覧表示されますが、事前選択はされません。同じ開発元の別のインストール済みアプリと共有されているファイルも同様です。 |
| **ソース公開** | actor と構造化並行処理を用いたネイティブ Swift 6 製。コアのクリーンアップ・スキャンルールは読みやすいソースコードとして公開されています。 |
| **オンデバイス AI** | ファイルハッシュ計算と `FoundationModels` による説明はクラウド通信なしで Mac 上でローカル実行されます。 |
| **ネイティブ UI** | SwiftUI と macOS 26 の Liquid Glass マテリアルで構築。Electron や Web ラッパーは使用していません。 |

---

<a id="demo"></a>
## 🎬 デモとスクリーンショット

<p align="center">
  <a href="https://youtu.be/WRcOeyLliuE">
    <img src="https://img.shields.io/badge/▶️_Watch_on_YouTube-Demo_Video-FF0000?style=for-the-badge&logo=youtube&logoColor=white" alt="YouTube でデモ動画を視聴">
  </a>
  <a href="https://youtu.be/WRcOeyLliuE">
    <img src="assets/screenshots/Dashboard_v3-2.png" alt="YouTube で MacOSCleaner のデモを視聴" width="90%">
  </a>
</p>

<p align="center">
  <img src="assets/screenshots/Cleanup_Scan_v3-2.png" width="48%" alt="スマートクリーンアップ">
  <img src="assets/screenshots/Uninstaller_2_versions_v3-2.png" width="48%" alt="アンインストーラー">
</p>
<p align="center">
  <img src="assets/screenshots/Privacy_v3-2.png" width="48%" alt="プライバシー">
  <img src="assets/screenshots/Disk_analyzer_v3-2.png" width="48%" alt="ディスク容量分析">
</p>

<p align="center">
  <a href="assets/screenshots">高解像度のスクリーンショットを見る</a>
</p>

---

## 🚀 クイックダウンロードとインストール

1. **直接ダウンロード:** [`MacOSCleaner.dmg`](https://github.com/AlexTkDev/MacOSCleaner/releases/latest/download/MacOSCleaner.dmg) を取得します（リリースノートと SHA-256 は [GitHub Releases](https://github.com/AlexTkDev/MacOSCleaner/releases/latest) にあります）。
2. **マウントしてドラッグ:** `.dmg` を開き、`MacOSCleaner.app` を `/Applications` にドラッグします。
3. **macOS が検証できないと表示した場合:** macOS 26 では ad-hoc 署名のため、初回起動時に Gatekeeper にブロックされることがあります（「Apple は “MacOSCleaner” にマルウェアが含まれていないことを検証できませんでした」）。この手順は公式の [GitHub Releases](https://github.com/AlexTkDev/MacOSCleaner/releases/latest) ページから取得した DMG にのみ行ってください。
   1. `MacOSCleaner.app` を `/Applications` に移動します（手順 2）。
   2. 一度開いてみます。その後 **システム設定 → プライバシーとセキュリティ** を開き、下にスクロールして **このまま開く** をクリックし、確認します。
   3. または、ターミナルで以下を実行します。

      ```bash
      xattr -dr com.apple.quarantine /Applications/MacOSCleaner.app
      ```

      > *これによりダウンロードファイルに付いた隔離フラグが解除されます。アプリやシステムのセキュリティ設定は変更されません。*

---

<a id="features"></a>
## ✨ 機能

### 🧹 スマートクリーンアップ
- **41 のクリーンアップカテゴリ:** システムキャッシュ、ユーザーログ、ブラウザキャッシュ、**311** 個のアプリ、**117** 個の開発ツールチェーン（Xcode、Docker、`uv`、`mise`、Rust、Go `modcache`、Python、Node、CocoaPods）に対応。
- **プロジェクトと AI のキャッシュ:** 古いプロジェクトのビルドフォルダ（プロジェクトマーカーで確認）、放置されたインストーラー（マウントせずに `.dmg`、`.pkg`、`.iso`、`.zip` を検査）、ローカル AI モデル（Ollama、Hugging Face、LM Studio、MLX、Whisper）、Claude Code や WhisperKit のキャッシュ、安全な Time Machine スナップショット削減（`thinlocalsnapshots`）を検出。
- **ブラウザの安全性:** Bundle ID ごとに正確なキャッシュテンプレートを対象とし、プロファイルや拡張機能には触れません。確認のみの項目はデフォルトでチェックが外れています。
- **スキャンモード:** 設定 → クリーンアップで **Economy**（ユーティリティ優先度）または **Power**（高性能コア・高優先度）を選択でき、すべてのスキャン項目に適用されます。初回起動時はハードウェアから自動選択され（高性能コアが 4 以下または RAM が 8 GB 以下の場合は Economy、それ以上の Apple Silicon は Power）、低電力モードやサーマルプレッシャー下では Power から Economy へ下がります。
- **大容量ファイル・バックアップ・Homebrew:** 大容量・古いファイルでは 50 / 100 / 500 MB 超の項目を最終アクセス日付きで表示。iOS バックアップはデバイス別にグループ化。`brew autoremove` は別項目として表示。**すべて選択** でもユーザーデータにはチェックが入りません。
- **除外設定と履歴:** 設定 → クリーンアップですべてのスキャンからフォルダやボリュームを除外できます。完全削除では APFS 空き容量の変化を表示し、履歴は `⌘Y` で開け、デバッグログはデバッグモードがオンのときのみ表示されます。

### 🗑️ アンインストーラーと残存ファイル
- **幅広い検出:** Spotlight のインデックス作成がオフでも、`/Applications`、`~/Applications`、書き込み可能な `/Volumes/.../Applications`（シンボリックリンクの `.app` を含む）からアプリを検出。
- **ディープ残存スキャン:** 制限付き並行処理と低メモリ消費で、**30** の根拠シグナルと **2,640** の既知の残存パスをインデックス化。
- **3 段階削除:** 終了要求を送信し、`launchd` の bootout を実行してから、ファイルをゴミ箱へ移動します。未保存の書類があるなどしてアプリが終了しない場合、削除は中止され何も削除されません。Dock の整理、インライン TCC チップ、Intel 専用バッジ、誤検出を防ぐ単語境界マッチングを備えています。
- **フィルターとデータリセット:** サイズ、最終使用日、名前で並び替えでき、未使用アプリ（3/6/12 か月）や Intel アプリで絞り込み可能。**データリセット** はアプリ本体を残したまま選択したファイルのみを削除します。
- **複数バージョンと権限:** 複数バージョンがインストールされている場合、1 つを削除するとその `.app` のみが削除され共有データは保持されます。root 所有アプリは管理者パスワードを求め、権限エラーには「アプリ管理」と「フルディスクアクセス」設定へのリンクが表示されます。
- **単体の残存ファイルスキャナー:** 残存ファイルをアプリ別にグループ化し、孤立した Homebrew Caskroom エントリを検出。管理者権限の昇格に対応し、`LaunchAgents`/`LaunchDaemons` を `Launch Agents` にまとめ、CLI ツールを誤検出しないようアクティブな Homebrew・MacPorts・Nix サービスをスキップします。
- **再起動通知:** システムデーモン、`.kext`/`.systemextension` バンドル、特権ヘルパー、ハードウェアプラグインを削除すると再起動バナーを表示します。

### 🗂️ 重複ファイル検索とディスク容量分析
- **重複ファイル検索:** 3 段階チェック（サイズ → 先頭 4 KB の SHA-256 → 完全 SHA-256）のマスター・ディテール表示。クイックルック（`Space`）、高解像度写真プレビュー、中間省略パス、`重複をすべて選択` / `選択を解除` に対応。削除前に再ハッシュして変更されたファイルはスキップし、必ず 1 つの無傷なコピーを残します。APFS クローンとハードリンクを明示し、回収可能サイズに反映します。
- **ディスク容量分析:** パンくずリスト付きのオンデマンド階層移動、APFS 割り当てブロックサイズ計算（`totalFileAllocatedSizeKey`）、ハードリンク重複除外、クイックルック（`Space`）、カテゴリフィルター（ビデオ、オーディオ、写真、アプリ、書類、アーカイブ）に対応。
- どちらのツールもフォルダのドラッグ＆ドロップに対応し、オフロード済み iCloud ファイルをダウンロードせずにスキップし、選択した外付けボリュームのみをスキャンします。

### ⚙️ プロセス・スタートアップサービス・プライバシー
- **プロセスとスタートアップサービス:** `kernel_task` と `launchd` を保護するリアルタイム CPU/RAM モニターに加え、LaunchAgents・LaunchDaemons・ログイン項目（`sfltool dumpbtm`）をまとめたスタートアップサービスを搭載。コード署名検証（`要注意` フィルター）、無効化/bootout、削除に対応。スタートアップ項目を無効化しても起動中のアプリは終了しません。
- **AI・MCP 孤立プロセス:** 親プロセスなしで動作し続けている、または指定時間（2 / 4 / 8 時間）アイドル状態の AI エージェントや MCP サーバーを検出。`KERN_PROCARGS2` 経由で `argc/argv` のみを読み取り、`envp` は一切読み取らないため、環境変数や API キーにアクセスすることはありません。`launchd` 管理下のプロセスとホワイトリスト項目は対象外です。
- **プライバシー:** 読み取り専用の TCC 権限監査（ユーザー許可に対する `tccutil reset`）、現在の UID のプロセスを対象としたオンデマンドのアクティブソケットスナップショット、Safari・Chrome・Edge・Brave・Arc・Firefox に対応した読み取り専用のブラウザ拡張機能監査とリスク評価。
- **ライブダッシュボード:** 使用済み・空き容量・パージ可能・利用可能を表示し、「利用可能」は Finder と一致します。スキャン中はプログレッシブリングでカテゴリ進捗とリアルタイムのバイト数を表示し、刷新された最近の操作履歴カード（相対日付、比例解放容量バー、`ゴミ箱` / `完全削除` / `混在` モードチップ）を備えています。

### 🧠 ネイティブ macOS と Apple Intelligence
- オンデバイスの `FoundationModels` が項目を安全・注意・危険に分類してストリーミングで説明し、設定では Apple Intelligence のストレージ概要を確認できます。
- **6 つの App Intents** による Siri とショートカットの自動化に対応。破壊的な操作には認証が必要です。
- `48pt` ナビゲーションレール、キーボードショートカット（`⌘1`–`⌘9`、`⌘Y`、`⌘,`、`⌘F`）、**14 言語**（RTL のアラビア語を含む）を備えたネイティブ Swift 6 / SwiftUI Liquid Glass インターフェース。

<details>
<summary>技術詳細</summary>

- **パフォーマンスとシェル:** `ScanResourcePolicy`（`Economy` / `Power`。両モードで同一カテゴリを対象。タイムアウトしたカテゴリとディレクトリサイズ計算は `2×` タイムアウトで 1 回リトライし、失敗時は `サイズ不明` にフォールバック）、`CancellationFlag` 付きプール外 `BlockingIO` エグゼキュータ、`CleanupEventBatcher`、シングル・フライトの `UserShellEnvironment` `PATH` キャッシュ（`fish` / `nushell` クォート対応）、`DarwinUserDirectories` 安全ガード、`loginwindow` 経由のシステム再起動。
- **アンインストーラーとサイズ計算:** シングルパス `ResidualScanIndex`（`URLResourceValues` 一括スナップショット）、インプロセス `SecStaticCode` 署名検証、反復 POSIX ディレクトリサイズ計算（`SF_DATALESS` および inode 循環ガード付き `fstatat`）、バージョン付き plist 名の保持（例: `python3.8.plist`）、アクティブな `homebrew.mxcl.*` / `homebrew.cask.*` / MacPorts / Nix サービスチェック。
- **システム・プライバシー API:** `TCC.db` 用読み取り専用 SQLite URI（`?mode=ro&immutable=1`）、`libproc`（`proc_pidfdinfo`）ソケットスナップショット、Apple Events 経由の Chromium 拡張機能タブ遷移（クリップボードフォールバック付き）。
- **App Intents:** `GetStorageStatusIntent`（読み取り専用）、および `.requiresAuthentication` で保護された `CleanCategoryIntent`、`CleanDeveloperCachesIntent`、`EmptyTrashIntent`、`RunScheduledCleanupIntent`、`CleanOrphanedAIAgentsIntent`。
- **UI コンテナ:** `GlassEffectContainer`、`HSplitView`、`LazyVStack`。
- **ローカライズ（14 言語）:** 英語、ロシア語、ウクライナ語、ドイツ語、フランス語、スペイン語、イタリア語、日本語、簡体字中国語、繁体字中国語、韓国語、ポーランド語、ブラジルポルトガル語、アラビア語。

</details>

完全な機能解説は [MacOSCleaner Wiki](https://github.com/AlexTkDev/MacOSCleaner/wiki) にあります。実践的なクリーンアップ手順は [Developer Cleanup Guides](https://alextkdev.github.io/MacOSCleaner/guides/) をご覧ください。

---

<a id="build-from-source"></a>
## 🛠️ ソースからビルド

**必要条件:** macOS 26.0+、Xcode 26+、[XcodeGen](https://github.com/yonaskolb/XcodeGen)。

```bash
git clone https://github.com/AlexTkDev/MacOSCleaner.git
cd MacOSCleaner/MacOSCleaner
xcodegen
open MacOSCleaner.xcodeproj
```

**⌘R** でビルド・実行、**⌘U** でテストを実行します。

### リリースチェックサムと署名の検証

ダウンロードした `.dmg` のチェックサムを [GitHub Releases](https://github.com/AlexTkDev/MacOSCleaner/releases) で公開されている SHA-256 値と比較します。

```bash
shasum -a 256 MacOSCleaner.dmg
codesign -dv --verbose=4 /Applications/MacOSCleaner.app
```

## ⚠️ 既知の制限事項

- **アンチウイルスではありません:** スタートアップチェックは署名・バイナリ・起動パスを検査するもので、マルウェアデータベースではありません。
- **TCC アクセス:** ユーザー `TCC.db` の読み取りにはフルディスクアクセスが必要です。システム `TCC.db` は SIP で保護されています。`tccutil reset` は過去の決定をリセットするだけで、今後の確認ダイアログをブロックするものではありません。
- **アップデート後のフルディスクアクセス:** ad-hoc ビルドは更新のたびに `CDHash` が変わるため、macOS が古い項目を無視し続けることがあります。**システム設定 → プライバシーとセキュリティ → フルディスクアクセス** で `MacOSCleaner` を選択し、`−` をクリックして削除したうえで再度追加してください。macOS 27.3+ では Partial FDA マトリクスが各許可を個別に確認します。
- **Spotlight 無効時:** `mdutil -a -i off` が設定されていてもアプリ一覧は動作します。`mdfind` 検索はスキップされ、Spotlight 由来の項目情報は少なくなります。
- **外付けボリューム:** 自動クリーンアップが `/Volumes` のルートを対象にすることはありません。Time Machine バックアップと OS フォルダ（`.Spotlight-V100`、`.Trashes`）はブロックされ、読み取り専用や取り出し済みボリュームのエラーは直接報告されます。
- **ソケット監査（`EPERM`）:** 非 root での `proc_pidfdinfo` は現在のユーザーが所有するソケットのみを読み取り、root デーモンは `EPERM` を表示します。
- **ブラウザ拡張機能:** 検査は読み取り専用です。クリックするとブラウザの管理ページが開きます（オートメーションが拒否されている場合は URL をコピーします）。
- **オンデマンド動作のみ:** 起動していない間にバックグラウンドで動作する処理はありません。

---

<a id="community"></a>
## ⭐️ サポートとコミュニティ

MacOSCleaner が役立ったら、ぜひ GitHub で ⭐️ を付けてください。より多くのユーザーにプロジェクトを知ってもらえるほか、継続的な開発の励みになります。

- <a href="https://github.com/AlexTkDev/MacOSCleaner/stargazers"><img src="https://img.shields.io/badge/GitHub-⭐️_Star_Repository-gold?style=flat&logo=github&logoColor=black" alt="リポジトリにスターを付ける" align="absmiddle"></a> — [リポジトリにスターを付ける](https://github.com/AlexTkDev/MacOSCleaner/stargazers) とリリースをウォッチして更新通知を受け取れます。
- <a href="https://github.com/AlexTkDev/MacOSCleaner/discussions"><img src="https://img.shields.io/badge/Discussions-Forum-181717?style=flat&logo=discourse&logoColor=white" alt="ディスカッション" align="absmiddle"></a> — [質問、機能提案、フィードバックの共有はこちら。](https://github.com/AlexTkDev/MacOSCleaner/discussions)
- <a href="https://github.com/AlexTkDev/MacOSCleaner/issues"><img src="https://img.shields.io/badge/Issues-Tracker-E5534B?style=flat&logo=instabug&logoColor=white" alt="イシュートラッカー" align="absmiddle"></a> — [バグ報告やルール改善の提案。](https://github.com/AlexTkDev/MacOSCleaner/issues)
- <a href="https://github.com/AlexTkDev/MacOSCleaner/wiki"><img src="https://img.shields.io/badge/Wiki-Documentation-238636?style=flat&logo=gitbook&logoColor=white" alt="ドキュメント" align="absmiddle"></a> — [アーキテクチャ概要と開発者ガイド。](https://github.com/AlexTkDev/MacOSCleaner/wiki)
- <a href="https://github.com/AlexTkDev/MacOSCleaner/discussions/66"><img src="https://img.shields.io/badge/Roadmap-3.3.0_in_development-8957E5?style=flat&logo=github&logoColor=white" alt="MacOSCleaner 3.3.0 開発中" align="absmiddle"></a> — [MacOSCleaner 3.3.0 開発中](https://github.com/AlexTkDev/MacOSCleaner/discussions/66)

<details>
<summary><b>🏅 掲載・紹介実績</b> - 40 以上の Mac アプリディレクトリ</summary>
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
  <a href="https://alextkdev.github.io/MacOSCleaner/#footer-partners-heading" title="All MacOS Cleaner partners"><img src="assets/badges/all-partners-dark.svg" alt="すべてのパートナーを見る" height="38"></a>
</p>

</details>
<br>

> *注: Pull Request を開く前に [`CONTRIBUTING.md`](CONTRIBUTING.md) をご覧ください。コントリビューションにはプロジェクトの [Contributor License Agreement (CLA)](CLA.md) が適用されます。*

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
      <a href="https://github.com/AlexTkDev"><img src="https://img.shields.io/badge/GitHub-Follow_%40AlexTkDev-181717?style=flat&logo=github" alt="GitHub でフォロー"></a>
      <a href="https://orcid.org/0009-0002-8907-5406"><img src="https://img.shields.io/badge/ORCID-0009--0002--8907--5406-A6CE39?style=flat&logo=orcid&logoColor=white" alt="ORCID"></a>
      <a href="https://ko-fi.com/alextkdev"><img src="https://img.shields.io/badge/Ko--fi-Support-F16061?style=flat&logo=ko-fi&logoColor=white" alt="Ko-fi"></a>
      <a href="DONATE.md"><img src="https://img.shields.io/badge/Donate-Crypto-F7931A?style=flat&logo=bitcoin&logoColor=white" alt="寄付"></a>
    </td>
  </tr>
</table>

> 引用情報: [`CITATION.cff`](CITATION.cff)

---

## 📄 ライセンス

デュアルライセンス:
- **[GNU GPLv3 + Commons Clause v1.0（非商用）](LICENSE)** — 個人の非商用利用、学術・教育プロジェクト、テスト、アップストリームへのコントリビューションに限り無料です。商用再販、有料サービス、商用再ライセンスは禁止されています。
- **商用ライセンス / 許諾** — 法人または個人による商用利用（社内業務利用、エンタープライズ導入、クライアントワーク、有料サービス、プロプライエタリ配布を含む）には事前の許諾が必要です。ライセンスに関するお問い合わせは [GitHub (@AlexTkDev)](https://github.com/AlexTkDev) または [LinkedIn](https://www.linkedin.com/in/aleksandrtk/) までご連絡ください。
- **AI・TDM・自動エージェントの制限** — AI/ML 学習、テキストおよびデータマイニング（TDM）、RAG/クラウドコードベース索引化、自律エージェントによるコード複製は厳格に禁止されています（`Directive (EU) 2019/790 Art. 4(3)` および `EU AI Act Art. 53(1)(c)` に基づくオプトアウト。詳細は [`LICENSE`](LICENSE)、[`.well-known/tdmrep.json`](.well-known/tdmrep.json)、[`ai.txt`](ai.txt) を参照）。

> **商標に関する通知**: 本ライセンスは、改変版または第三者による再配布においてプロジェクト名（"MacOSCleaner"、"MacOS Cleaner"）、ロゴ、アイコン、ブランドを使用する許可を付与しません。
