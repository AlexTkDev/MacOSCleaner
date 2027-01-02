<div align="center">
  <h1 align="center">
    <img src=".github/logo.png?v=3" alt="MacOS Cleaner Logo" width="130"><br>
    <b>MacOS Cleaner</b>
  </h1>
  <p>
    무료, 네이티브, 개인정보 보호 중심의 macOS 정리 및 앱 제거 도구.<br>
    Swift 6 및 SwiftUI로 제작. 정리 전에 모든 항목을 검토할 수 있습니다. 삭제된 파일은 기본적으로 휴지통으로 이동합니다.
  </p>

  <p>
    <strong>요구 사항: macOS 26.0 이상. Apple Silicon 전용(Intel Mac 미지원).</strong>
  </p>

  <p>
    <a href="README.md"><img src="https://img.shields.io/badge/English-333333?style=flat" alt="English"></a>
    <a href="README.zh-CN.md"><img src="https://img.shields.io/badge/%E7%AE%80%E4%BD%93%E4%B8%AD%E6%96%87-333333?style=flat" alt="简体中文"></a>
    <a href="README.zh-TW.md"><img src="https://img.shields.io/badge/%E7%B9%81%E9%AB%94%E4%B8%AD%E6%96%87-333333?style=flat" alt="繁體中文"></a>
    <a href="README.ja.md"><img src="https://img.shields.io/badge/%E6%97%A5%E6%9C%AC%E8%AA%9E-333333?style=flat" alt="日本語"></a>
    <a href="README.ko.md"><img src="https://img.shields.io/badge/%ED%95%9C%EA%B5%AD%EC%96%B4-007AFF?style=flat" alt="한국어"></a>
    <a href="README.es.md"><img src="https://img.shields.io/badge/Espa%C3%B1ol-333333?style=flat" alt="Español"></a>
    <a href="README.pt-BR.md"><img src="https://img.shields.io/badge/Portugu%C3%AAs%20%28BR%29-333333?style=flat" alt="Português (BR)"></a>
  </p>

  <p>
    <a href="https://github.com/AlexTkDev/MacOSCleaner/releases/latest/download/MacOSCleaner.dmg"><img src="https://img.shields.io/badge/Direct_Download-.dmg-007AFF?style=for-the-badge&logo=apple&logoColor=white" alt="DMG 다운로드"></a>
    &nbsp;
    <a href="https://alextkdev.github.io/MacOSCleaner/"><img src="https://img.shields.io/badge/Official_Website-Visit_Site-238636?style=for-the-badge&logo=safari&logoColor=white" alt="공식 웹사이트"></a> &nbsp; <a href="https://github.com/AlexTkDev/MacOSCleaner"><img src="https://img.shields.io/github/stars/AlexTkDev/MacOSCleaner?style=for-the-badge&logo=github&label=Star%20on%20GitHub&color=f5c518" alt="GitHub에서 MacOSCleaner에 별표 표시"></a>
  </p>

  <p>
    <a href="https://github.com/AlexTkDev/MacOSCleaner/releases/latest"><img src="https://img.shields.io/github/v/release/AlexTkDev/MacOSCleaner?style=flat&logo=apple&logoColor=white&color=007AFF" alt="Release"></a>
    <a href="https://github.com/AlexTkDev/MacOSCleaner/actions/workflows/build.yml"><img src="https://img.shields.io/github/actions/workflow/status/AlexTkDev/MacOSCleaner/build.yml?branch=release&style=flat&label=CI" alt="CI"></a>
    <a href="https://github.com/AlexTkDev/MacOSCleaner/releases"><img src="https://img.shields.io/github/downloads/AlexTkDev/MacOSCleaner/total?style=flat" alt="Downloads"></a>
    <a href="https://github.com/AlexTkDev/MacOSCleaner/commits/release"><img src="https://img.shields.io/github/last-commit/AlexTkDev/MacOSCleaner/release?style=flat" alt="Last commit"></a>
    <a href="https://apple.com"><img src="https://img.shields.io/badge/macOS-26%2B-black?style=flat&logo=apple&logoColor=white" alt="macOS 26+"></a>
    <a href="https://swift.org"><img src="https://img.shields.io/badge/Swift-6.0-FA7343?style=flat&logo=swift&logoColor=white" alt="Swift 6"></a>
    <a href="https://developer.apple.com/xcode/swiftui/"><img src="https://img.shields.io/badge/SwiftUI-Native-0071E3?style=flat&logo=swift&logoColor=white" alt="SwiftUI"></a>
    <img src="https://img.shields.io/badge/Languages-14-success?style=flat" alt="지원 언어: 14">
    <a href="LICENSE"><img src="https://img.shields.io/badge/License-GPLv3%2BCommons-blue?style=flat" alt="라이선스"></a>
    <a href="SECURITY.md"><img src="https://img.shields.io/badge/Security-Policy-blue?style=flat" alt="보안 정책"></a>
  </p>

  <p>
    <a href="https://trendshift.io/repositories/105013" target="_blank" rel="noopener">
      <img src="https://trendshift.io/api/badge/trendshift/repositories/105013/daily?language=Swift" alt="#10 Swift Repository Of The Day on Trendshift" width="250" height="55">
    </a>
    <a href="https://theusefulmedia.com/apps/usefuls/2026/macoscleaner/?utm_source=badge"><img src="https://theusefulmedia.com/apps/api/usefuls/badge/macoscleaner--mac.svg?t=dark" alt="The Usefuls 2026: Mac App of the Year" height="55">
</a>
  </p>

  <p>
    <a href="#features">✨ 기능</a> &nbsp;•&nbsp;
    <a href="#demo">🎬 데모</a> &nbsp;•&nbsp;
    <a href="#build-from-source">🛠️ 소스에서 빌드</a> &nbsp;•&nbsp;
    <a href="https://github.com/AlexTkDev/MacOSCleaner/discussions/66">🗺️ 로드맵</a> &nbsp;•&nbsp;
    <a href="https://github.com/AlexTkDev/MacOSCleaner/wiki">📖 문서</a>
  </p>
</div>

---

<a id="safety"></a>
## 🛡️ 안전 및 아키텍처

| 원칙 | 기술 구현 |
| :--- | :--- |
| **원격 분석 없음** | 백그라운드 데몬, 분석, 원격 로깅이 없습니다. 선택적인 GitHub Releases 업데이트 확인만 네트워크를 사용합니다(설정에서 구성 가능). |
| **안전한 삭제** | 정리, 제거 도구, 디스크 공간 분석, 중복 파일 찾기 및 시동 서비스는 기본적으로 파일을 휴지통(`trashItem(at:)`)으로 이동합니다. 휴지통 건너뛰기는 설정 스위치이며 기본적으로 꺼져 있습니다. 패키지 관리자, Docker, 시뮬레이터 런타임, DNS 플러시 및 Time Machine 스냅샷 축소는 해당 도구 자체 명령을 실행하며 휴지통을 거치지 않습니다. |
| **보호된 경로** | **시스템 및 SIP:** SIP 경로, `/System`, `/bin`, `/sbin`, `/private`, 폰트/아이콘 캐시(`com.apple.fontd`, `com.apple.iconservices`, `/Library/Fonts`, `~/Library/Fonts`) 및 사용자별 Darwin 디렉터리(`/var/folders/…/C`, `…/X`)를 거부합니다. `/Library`와 `/usr`는 알려진 캐시 및 도구 위치를 제외하고 거부됩니다.<br>**사용자 폴더:** 문서, 데스크탑, 다운로드, 동영상, 음악 및 사진을 보호합니다. 내부 파일은 사용자가 직접 선택한 경우(예: 대용량 파일 또는 중복 파일 찾기)에만 제거할 수 있습니다.<br>**비밀 정보 및 IDE:** `~/.ssh`, `~/.gnupg`, `.env`, `.npmrc`, `.yarnrc`, `.pypirc`, IDE 폴더(`.vscode`, `.idea`, `.zed`) 및 Finder 즐겨찾기(`FavoriteItems.sfl3` / `.sfl4`)를 차단합니다. |
| **비파괴적 스캔** | 스캔 중에는 앱을 종료하거나 파일을 변경하지 않습니다. 정리할 때 열려 있는 앱에 종료를 요청하며 절대 강제 종료하지 않습니다. |
| **데이터 소유권 보장** | 라이선스, 게임 저장 데이터, 키, 문서, 데이터베이스 또는 가상 머신 디스크로 보이는 잔여 파일은 사유와 함께 나열되지만 사전 선택되지 않습니다. 동일한 개발사의 다른 설치된 앱과 공유되는 파일도 마찬가지입니다. |
| **소스 공개** | actor와 구조적 동시성을 사용하는 네이티브 Swift 6. 핵심 정리 및 스캔 규칙이 읽기 쉬운 소스에 포함되어 있습니다. |
| **온디바이스 AI** | 파일 해시와 `FoundationModels` 설명은 클라우드 호출 없이 Mac에서 로컬로 실행됩니다. |
| **네이티브 UI** | SwiftUI 및 macOS 26 Liquid Glass 머티리얼로 구축되었습니다. Electron이나 웹 래퍼를 사용하지 않습니다. |

---

<a id="demo"></a>
## 🎬 데모 및 스크린샷

<p align="center">
  <a href="https://youtu.be/WRcOeyLliuE">
    <img src="https://img.shields.io/badge/▶️_Watch_on_YouTube-Demo_Video-FF0000?style=for-the-badge&logo=youtube&logoColor=white" alt="YouTube에서 데모 영상 보기">
  </a>
  <a href="https://youtu.be/WRcOeyLliuE">
    <img src="assets/screenshots/Dashboard_v3-2.png" alt="YouTube에서 MacOSCleaner 데모 보기" width="90%">
  </a>
</p>

<p align="center">
  <img src="assets/screenshots/Cleanup_Scan_v3-2.png" width="48%" alt="스마트 정리">
  <img src="assets/screenshots/Uninstaller_2_versions_v3-2.png" width="48%" alt="제거 도구">
</p>
<p align="center">
  <img src="assets/screenshots/Privacy_v3-2.png" width="48%" alt="개인정보 보호">
  <img src="assets/screenshots/Disk_analyzer_v3-2.png" width="48%" alt="디스크 공간 분석">
</p>

<p align="center">
  <a href="assets/screenshots">고해상도 스크린샷 보기</a>
</p>

---

## 🚀 빠른 다운로드 및 설치

1. **직접 다운로드:** [`MacOSCleaner.dmg`](https://github.com/AlexTkDev/MacOSCleaner/releases/latest/download/MacOSCleaner.dmg)를 받습니다(릴리스 노트 및 SHA-256은 [GitHub Releases](https://github.com/AlexTkDev/MacOSCleaner/releases/latest)에 있습니다).
2. **마운트 및 드래그:** `.dmg`를 열고 `MacOSCleaner.app`을 `/Applications`로 드래그합니다.
3. **macOS에서 MacOSCleaner를 확인할 수 없다고 표시되는 경우:** macOS 26에서는 앱이 ad-hoc 서명되어 있어 Gatekeeper가 첫 실행을 차단할 수 있습니다(“Apple은 ‘MacOSCleaner’에 악성 소프트웨어가 없는지 확인할 수 없습니다”). 이 작업은 공식 [GitHub Releases](https://github.com/AlexTkDev/MacOSCleaner/releases/latest) 페이지에서 받은 DMG에만 수행하세요.
   1. `MacOSCleaner.app`을 `/Applications`로 이동합니다(2단계).
   2. 한 번 열어 봅니다. 그런 다음 **시스템 설정 → 개인정보 보호 및 보안**으로 이동해 아래로 스크롤하고 **그래도 열기**를 클릭한 뒤 확인합니다.
   3. 또는 터미널에서 다음을 실행합니다:

      ```bash
      xattr -dr com.apple.quarantine /Applications/MacOSCleaner.app
      ```

      > *이 명령은 macOS가 해당 다운로드에 설정한 격리 플래그를 제거합니다. 앱이나 시스템 보안은 변경하지 않습니다.*

---

<a id="features"></a>
## ✨ 기능

### 🧹 스마트 정리
- **41개 정리 카테고리:** 시스템 캐시, 사용자 로그, 브라우저 캐시, **311**개 앱 및 **117**개 개발자 툴체인(Xcode, Docker, `uv`, `mise`, Rust, Go `modcache`, Python, Node, CocoaPods)을 지원합니다.
- **프로젝트 및 AI 캐시:** 오래된 프로젝트 빌드 폴더(프로젝트 마커로 확인), 방치된 설치 파일(마운트하지 않고 `.dmg`, `.pkg`, `.iso`, `.zip` 검사), 로컬 AI 모델(Ollama, Hugging Face, LM Studio, MLX, Whisper), Claude Code 및 WhisperKit 캐시, 안전한 Time Machine 스냅샷 축소(`thinlocalsnapshots`)를 감지합니다.
- **브라우저 안전:** 번들 ID별 정확한 캐시 템플릿만 대상으로 하며, 프로필과 확장 프로그램은 그대로 유지됩니다. 검토 전용 항목은 기본적으로 선택 해제됩니다.
- **스캔 모드:** 설정 → 정리에서 **Economy**(유틸리티 우선순위) 또는 **Power**(성능 코어, 높은 우선순위)를 선택할 수 있으며 모든 스캔 섹션에 적용됩니다. 첫 실행 시 하드웨어에 따라 모드가 선택되며(성능 코어 4개 이하 또는 RAM 8GB 이하는 Economy, 그 이상의 Apple Silicon은 Power), 저전력 모드나 발열 압박 시 Power는 Economy로 낮아집니다.
- **대용량 파일, 백업 및 Homebrew:** 대용량 및 오래된 파일은 50, 100 또는 500MB 초과 항목을 마지막으로 연 날짜와 함께 표시합니다. iOS 백업은 기기별로 그룹화됩니다. `brew autoremove`는 별도 항목입니다. **모두 선택**은 사용자 데이터를 절대 선택하지 않습니다.
- **제외 항목 및 기록:** 설정 → 정리에서 모든 스캔의 제외 폴더와 볼륨을 지정할 수 있습니다. 영구 정리 시 APFS 여유 공간 변화를 보고하며, 기록은 `⌘Y`로 열고 디버그 로그는 디버그 모드가 켜져 있을 때만 표시됩니다.

### 🗑️ 제거 도구 및 잔여 파일
- **폭넓은 검색:** Spotlight 인덱싱이 꺼져 있어도 `/Applications`, `~/Applications` 및 쓰기 가능한 `/Volumes/.../Applications`(심볼릭 링크 `.app` 대상 포함)에서 앱을 찾습니다.
- **정밀 잔여 파일 스캔:** 제한된 동시성과 낮은 메모리로 **30**개 근거 신호와 **2,640**개 알려진 잔여 경로를 인덱싱합니다.
- **3단계 제거:** 종료 요청을 보내고 `launchd` bootout을 실행한 뒤 파일을 휴지통으로 이동합니다. 저장하지 않은 문서 등으로 인해 앱이 종료되지 않으면 제거가 중단되며 아무것도 삭제되지 않습니다. Dock 정리, 인라인 TCC 칩, Intel 전용 배지 및 오탐을 줄이기 위한 단어 경계 일치를 포함합니다.
- **필터 및 데이터 재설정:** 크기, 마지막 사용 또는 이름순으로 정렬하고 미사용(3/6/12개월) 및 Intel 앱을 필터링할 수 있습니다. **데이터 재설정**은 앱을 설치된 상태로 유지하면서 선택한 파일만 지웁니다.
- **다중 버전 및 권한:** 여러 버전이 설치된 경우 하나를 제거하면 해당 `.app`만 삭제되고 공유 데이터는 유지됩니다. root 소유 앱은 관리자 비밀번호를 요청하며, 권한 오류는 앱 관리 및 전체 디스크 접근 권한 설정으로 연결됩니다.
- **독립형 잔여 파일 스캐너:** 잔여 파일을 앱별로 그룹화하고, 고립된 Homebrew Caskroom 항목을 찾으며, 관리자 권한 상승을 지원하고, `LaunchAgents`/`LaunchDaemons`를 `Launch Agents` 아래에 정리하며, CLI 도구가 표시되지 않도록 활성 Homebrew, MacPorts 및 Nix 서비스를 건너뜁니다.
- **재시동 안내:** 시스템 데몬, `.kext`/`.systemextension` 번들, 권한 있는 헬퍼 또는 하드웨어 플러그인을 제거할 때 재시동 배너를 표시합니다.

### 🗂️ 중복 파일 찾기 및 디스크 공간 분석
- **중복 파일 찾기:** 3단계 확인(크기 → 4KB 헤더 SHA-256 → 전체 SHA-256)을 갖춘 마스터-디테일 분할 보기, 훑어보기(`Space`), 고해상도 사진 미리보기, 가운데가 생략된 경로 및 `중복 항목 모두 선택` / `모두 선택 해제`. 제거 전에 파일을 다시 해싱해 변경된 파일은 건너뛰며, 손상되지 않은 사본 하나를 항상 유지합니다. APFS 클론과 하드링크를 표시하고 회수 가능 크기에 반영합니다.
- **디스크 공간 분석:** 이동 경로(브레드크럼)가 있는 주문형 폴더 드릴다운, APFS 할당 블록 크기 측정(`totalFileAllocatedSizeKey`), 하드링크 중복 제거, 훑어보기(`Space`) 및 카테고리 필터(비디오, 오디오, 사진, 앱, 문서, 아카이브).
- 두 도구 모두 폴더 드래그 앤 드롭을 지원하며, 오프로드된 iCloud 파일을 다운로드하지 않고 건너뛰고, 사용자가 직접 선택한 외장 볼륨만 스캔합니다.

### ⚙️ 프로세스, 시동 서비스 및 개인정보 보호
- **프로세스 및 시동 서비스:** 실시간 CPU/RAM 모니터(`kernel_task` 및 `launchd` 보호)와 함께 LaunchAgents, LaunchDaemons 및 로그인 항목(`sfltool dumpbtm`)을 그룹화하는 시동 서비스를 제공합니다. 코드 서명 확인(`주의 필요` 필터), 비활성화/bootout 및 제거를 지원합니다. 시동 항목을 비활성화해도 열려 있는 앱은 종료되지 않습니다.
- **AI 및 MCP 고아 프로세스:** 부모 프로세스 없이 실행 중이거나 지정된 제한 시간(2, 4 또는 8시간) 이상 유휴 상태인 AI 에이전트 및 MCP 서버를 찾습니다. `KERN_PROCARGS2`를 통해 `argc/argv`만 읽고 `envp`는 절대 읽지 않으므로 환경 변수와 API 키에 접근하지 않습니다. `launchd`가 관리하는 프로세스와 화이트리스트 항목은 건드리지 않습니다.
- **개인정보 보호:** 읽기 전용 TCC 권한 감사(사용자 허용 항목에 대한 `tccutil reset`), 현재 UID 프로세스의 주문형 활성 소켓 스냅샷, Safari, Chrome, Edge, Brave, Arc 및 Firefox 대상 읽기 전용 브라우저 확장 프로그램 감사 및 위험도 등급 제공.
- **실시간 대시보드:** 사용됨, 여유, 제거 가능 및 사용 가능 공간을 표시하며 사용 가능 공간은 Finder와 일치합니다. 스캔 중 진행형 디스크 사용 링이 카테고리 진행률과 실시간 바이트 수를 애니메이션으로 표시하며, 새롭게 디자인된 최근 작업 카드(상대 날짜, 비례 확보 공간 막대 및 `휴지통` / `영구` / `혼합` 모드 칩)와 함께 제공됩니다.

### 🧠 네이티브 macOS 및 Apple Intelligence
- 온디바이스 `FoundationModels`가 항목을 안전, 주의 또는 위험으로 분류해 스트리밍 설명을 제공하며 설정에서 Apple Intelligence 저장 공간 개요를 보여줍니다.
- **6개 App Intents**를 통한 Siri 및 단축어 자동화를 지원하며 파괴적인 작업에는 인증이 필요합니다.
- `48pt` 내비게이션 레일, 키보드 단축키(`⌘1`–`⌘9`, `⌘Y`, `⌘,`, `⌘F`) 및 **14개 언어**(RTL 아랍어 포함)를 지원하는 네이티브 Swift 6 / SwiftUI Liquid Glass 인터페이스.

<details>
<summary>기술 세부 정보</summary>

- **성능 및 셸:** `ScanResourcePolicy`(`Economy` / `Power`, 두 모드 모두 동일한 카테고리; 시간 초과된 카테고리와 디렉터리 크기 계산은 `2×` 시간 초과로 1회 재시도 후 `크기 알 수 없음`으로 대체), `CancellationFlag`가 적용된 풀 외부 `BlockingIO` 실행기, `CleanupEventBatcher`, 단일 실행 `UserShellEnvironment` `PATH` 캐시(`fish` / `nushell` 따옴표 처리), `DarwinUserDirectories` 안전 보호 및 `loginwindow`를 통한 시스템 재시동.
- **제거 도구 및 크기 측정:** 단일 패스 `ResidualScanIndex`(`URLResourceValues` 일괄 스냅샷), 인프로세스 `SecStaticCode` 서명 검증, 반복형 POSIX 디렉터리 크기 계산(`SF_DATALESS` 및 inode 순환 방지 포함 `fstatat`), 버전이 포함된 plist 이름 유지(예: `python3.8.plist`) 및 활성 `homebrew.mxcl.*` / `homebrew.cask.*` / MacPorts / Nix 서비스 확인.
- **시스템 및 개인정보 보호 API:** `TCC.db`용 읽기 전용 SQLite URI(`?mode=ro&immutable=1`), `libproc`(`proc_pidfdinfo`) 소켓 스냅샷, Apple Events를 통한 Chromium 확장 프로그램 탭 탐색(클립보드 대체 포함).
- **App Intents:** `GetStorageStatusIntent`(읽기 전용) 및 `.requiresAuthentication`으로 보호되는 `CleanCategoryIntent`, `CleanDeveloperCachesIntent`, `EmptyTrashIntent`, `RunScheduledCleanupIntent`, `CleanOrphanedAIAgentsIntent`.
- **UI 컨테이너:** `GlassEffectContainer`, `HSplitView`, `LazyVStack`.
- **현지화(14개):** 영어, 러시아어, 우크라이나어, 독일어, 프랑스어, 스페인어, 이탈리아어, 일본어, 중국어(간체/번체), 한국어, 폴란드어, 브라질 포르투갈어, 아랍어.

</details>

전체 기능 설명은 [MacOSCleaner Wiki](https://github.com/AlexTkDev/MacOSCleaner/wiki)에 있습니다. 실용적인 정리 가이드는 [Developer Cleanup Guides](https://alextkdev.github.io/MacOSCleaner/guides/)에서 확인할 수 있습니다.

---

<a id="build-from-source"></a>
## 🛠️ 소스에서 빌드

**사전 요구 사항:** macOS 26.0+, Xcode 26+, [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```bash
git clone https://github.com/AlexTkDev/MacOSCleaner.git
cd MacOSCleaner/MacOSCleaner
xcodegen
open MacOSCleaner.xcodeproj
```

**⌘R**로 빌드 및 실행하거나 **⌘U**로 테스트를 실행하세요.

### 릴리스 체크섬 및 서명 확인

다운로드한 `.dmg` 체크섬을 [GitHub Releases](https://github.com/AlexTkDev/MacOSCleaner/releases)에 게시된 SHA-256 값과 비교하세요:

```bash
shasum -a 256 MacOSCleaner.dmg
codesign -dv --verbose=4 /Applications/MacOSCleaner.app
```

## ⚠️ 알려진 제한 사항

- **안티바이러스가 아닙니다:** 시동 항목 검사는 악성코드 데이터베이스가 아니라 서명, 바이너리 및 실행 경로를 검사합니다.
- **TCC 접근 권한:** 사용자 `TCC.db` 읽기에는 전체 디스크 접근 권한이 필요하며, 시스템 `TCC.db`는 SIP로 보호됩니다. `tccutil reset`은 향후 프롬프트를 차단하는 것이 아니라 이전 결정을 재설정합니다.
- **업데이트 후 전체 디스크 접근 권한:** ad-hoc 빌드는 업데이트마다 `CDHash`가 변경되므로 macOS가 이전 항목을 계속 무시할 수 있습니다. **시스템 설정 → 개인정보 보호 및 보안 → 전체 디스크 접근 권한**에서 `MacOSCleaner`를 선택하고 `−`를 클릭한 다음 다시 추가하세요. macOS 27.3+에서는 Partial FDA 매트릭스가 개별 권한을 별도로 확인합니다.
- **Spotlight 비활성화:** `mdutil -a -i off`가 설정되어 있어도 앱 목록은 작동합니다. `mdfind` 조회는 건너뛰며 Spotlight 필드가 줄어듭니다.
- **외장 볼륨:** 자동 정리는 `/Volumes` 루트를 절대 대상으로 하지 않습니다. Time Machine 백업과 OS 폴더(`.Spotlight-V100`, `.Trashes`)는 계속 차단되며, 읽기 전용/추출된 볼륨 오류는 직접 보고됩니다.
- **소켓 감사(`EPERM`):** 비 root 권한의 `proc_pidfdinfo`는 현재 사용자가 소유한 소켓만 읽으며 root 데몬은 `EPERM`으로 표시됩니다.
- **브라우저 확장 프로그램:** 검사는 읽기 전용이며, 클릭하면 브라우저의 관리 페이지를 엽니다(자동화가 거부된 경우 URL을 복사합니다).
- **요청 시에만 실행:** 실행 사이에는 백그라운드에서 아무것도 실행되지 않습니다.

---

<a id="community"></a>
## ⭐️ 지원 및 커뮤니티

MacOSCleaner가 유용하다면 GitHub에서 ⭐️를 눌러 주세요. 더 많은 사용자가 프로젝트를 발견하는 데 도움이 되며 지속적인 개발을 직접 지원합니다.

- <a href="https://github.com/AlexTkDev/MacOSCleaner/stargazers"><img src="https://img.shields.io/badge/GitHub-⭐️_Star_Repository-gold?style=flat&logo=github&logoColor=black" alt="저장소에 별표 표시" align="absmiddle"></a> — [저장소에 별표 표시](https://github.com/AlexTkDev/MacOSCleaner/stargazers) 및 릴리스 알림 구독.
- <a href="https://github.com/AlexTkDev/MacOSCleaner/discussions"><img src="https://img.shields.io/badge/Discussions-Forum-181717?style=flat&logo=discourse&logoColor=white" alt="토론" align="absmiddle"></a> — [질문하고 기능을 제안하며 피드백을 공유하세요.](https://github.com/AlexTkDev/MacOSCleaner/discussions)
- <a href="https://github.com/AlexTkDev/MacOSCleaner/issues"><img src="https://img.shields.io/badge/Issues-Tracker-E5534B?style=flat&logo=instabug&logoColor=white" alt="이슈 트래커" align="absmiddle"></a> — [버그를 신고하거나 규칙 개선을 제안하세요.](https://github.com/AlexTkDev/MacOSCleaner/issues)
- <a href="https://github.com/AlexTkDev/MacOSCleaner/wiki"><img src="https://img.shields.io/badge/Wiki-Documentation-238636?style=flat&logo=gitbook&logoColor=white" alt="문서" align="absmiddle"></a> — [아키텍처 개요 및 개발자 가이드.](https://github.com/AlexTkDev/MacOSCleaner/wiki)
- <a href="https://github.com/AlexTkDev/MacOSCleaner/discussions/66"><img src="https://img.shields.io/badge/Roadmap-3.3.0_in_development-8957E5?style=flat&logo=github&logoColor=white" alt="MacOSCleaner 3.3.0 개발 중" align="absmiddle"></a> — [MacOSCleaner 3.3.0 개발 중](https://github.com/AlexTkDev/MacOSCleaner/discussions/66)

<details>
<summary><b>🏅 소개 및 등록</b> - 40개 이상의 Mac 앱 디렉터리</summary>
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
  <a href="https://alextkdev.github.io/MacOSCleaner/#footer-partners-heading" title="All MacOS Cleaner partners"><img src="assets/badges/all-partners-dark.svg" alt="모든 파트너 보기" height="38"></a>
</p>

</details>
<br>

> *참고: Pull Request를 열기 전에 [`CONTRIBUTING.md`](CONTRIBUTING.md)를 확인하세요. 모든 기여는 프로젝트의 [기여자 라이선스 계약(CLA)](CLA.md)을 따릅니다.*

---

## 👨‍💻 작성자

<table>
  <tr>
    <td width="72" align="center" valign="middle">
      <a href="https://github.com/AlexTkDev">
        <img src="https://github.com/AlexTkDev.png" width="64" height="64" alt="AlexTkDev">
      </a>
    </td>
    <td>
      <strong>Aleksandr (AlexTkDev)</strong><br>
      <a href="https://github.com/AlexTkDev"><img src="https://img.shields.io/badge/GitHub-Follow_%40AlexTkDev-181717?style=flat&logo=github" alt="GitHub 팔로우"></a>
      <a href="https://orcid.org/0009-0002-8907-5406"><img src="https://img.shields.io/badge/ORCID-0009--0002--8907--5406-A6CE39?style=flat&logo=orcid&logoColor=white" alt="ORCID"></a>
      <a href="https://ko-fi.com/alextkdev"><img src="https://img.shields.io/badge/Ko--fi-Support-F16061?style=flat&logo=ko-fi&logoColor=white" alt="Ko-fi"></a>
      <a href="DONATE.md"><img src="https://img.shields.io/badge/Donate-Crypto-F7931A?style=flat&logo=bitcoin&logoColor=white" alt="후원"></a>
    </td>
  </tr>
</table>

> 인용 정보: [`CITATION.cff`](CITATION.cff)

---

## 📄 라이선스

이중 라이선스:
- **[GNU GPLv3 + Commons Clause v1.0(비상업적)](LICENSE)** — 개인 비상업적 사용, 학술/교육 프로젝트, 테스트 및 업스트림 기여에만 무료로 허용됩니다. 상업적 재판매, 유료 서비스 및 상업적 재라이선싱은 금지됩니다.
- **상업용 라이선스 / 허가** — 법인 또는 개인의 상업적 사용(내부 업무 사용, 기업 배포, 클라이언트 작업, 유료 서비스 또는 독점 배포 포함) 전에 반드시 필요합니다. 라이선스 문의는 [GitHub (@AlexTkDev)](https://github.com/AlexTkDev) 또는 [LinkedIn](https://www.linkedin.com/in/aleksandrtk/)으로 작성자에게 연락하세요.
- **AI, TDM 및 자동화 에이전트 제한** — AI/ML 학습, 텍스트 및 데이터 마이닝(TDM), RAG/클라우드 코드베이스 인덱싱 및 자율 에이전트 코드 복제는 엄격히 금지됩니다(`Directive (EU) 2019/790 Art. 4(3)` 및 `EU AI Act Art. 53(1)(c)` 옵트아웃; [`LICENSE`](LICENSE), [`.well-known/tdmrep.json`](.well-known/tdmrep.json) 및 [`ai.txt`](ai.txt) 참조).

> **상표 고지**: 본 라이선스는 수정 버전 또는 제3자 재배포에서 프로젝트 이름("MacOSCleaner", "MacOS Cleaner"), 로고, 아이콘 또는 브랜딩을 사용할 권한을 부여하지 않습니다.
