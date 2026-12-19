<div align="center">

<a href="https://github.com/LunvexAI/Torus">
  <img src="docs/assets/torus-icon.png" alt="Torus App Icon" width="136" height="136" />
</a>

<h1>Torus</h1>

<p><strong>macOS 네이티브 메뉴 막대 통합 상태 및 하드웨어 제어 센터</strong><br />하나의 통합 아이콘과 Liquid Glass Bento 콕핏으로 잠자기 방지, AppleSMC 전력 흐름 및 충전 제한, 64비트 네트워크 속도, 오디오/블루투스, 데스크톱·브라우저 재생 중 제어, 외장 모니터 DDC/CI, SQLite 클립보드 &amp; OCR, 엣지 자동화, 온디바이스 Apple Intelligence를 하나로 통합합니다.</p>

<p>
  <a href="README.md">English</a> &nbsp;·&nbsp;
  <a href="README_ZH.md">简体中文</a> &nbsp;·&nbsp;
  <a href="README_ZH_TW.md">繁體中文</a> &nbsp;·&nbsp;
  <a href="README_JA.md">日本語</a> &nbsp;·&nbsp;
  <strong>한국어</strong>
</p>

<p>
  <a href="https://torus.lunvexai.com"><img src="https://img.shields.io/badge/Website-torus.lunvexai.com-0A84FF?style=flat-square" alt="공식 웹사이트" /></a>
  <a href="https://github.com/LunvexAI/Torus/releases/latest"><img src="https://img.shields.io/github/v/release/LunvexAI/Torus?style=flat-square&label=Release&color=0284C7" alt="Latest Release" /></a>
  <a href="https://github.com/LunvexAI/Torus/actions/workflows/release.yml"><img src="https://img.shields.io/github/actions/workflow/status/LunvexAI/Torus/release.yml?branch=main&style=flat-square&label=CI%20Build" alt="CI Build" /></a>
  <img src="https://img.shields.io/badge/macOS-14.0%2B%20Sonoma-111827?style=flat-square" alt="macOS 14.0+" />
  <img src="https://img.shields.io/badge/Swift-6.0%20Strict-0284C7?style=flat-square" alt="Swift 6.0" />
  <img src="https://img.shields.io/badge/Arch-Universal%202-1F2937?style=flat-square" alt="Universal 2" />
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-Apache%202.0-059669?style=flat-square" alt="Apache-2.0 License" /></a>
</p>

<p>
  <strong><a href="https://torus.lunvexai.com">공식 웹사이트 (라이브 랩)</a></strong> &nbsp;·&nbsp;
  <strong><a href="https://github.com/LunvexAI/Torus/releases/latest">v1.1.0 DMG 다운로드</a></strong> &nbsp;·&nbsp;
  <a href="docs/ko/INSTALL_GUIDE.md">설치 가이드</a> &nbsp;·&nbsp;
  <a href="#스크린샷">스크린샷</a> &nbsp;·&nbsp;
  <a href="#11개-핵심-모듈--13개-선택형-캡슐">기능 매트릭스</a> &nbsp;·&nbsp;
  <a href="#권한-및-개인정보-보호">권한</a> &nbsp;·&nbsp;
  <a href="docs/ko/PRIVACY.md">개인정보 처리방침</a> &nbsp;·&nbsp;
  <a href="docs/ko/TERMS.md">이용 약관</a> &nbsp;·&nbsp;
  <a href="LICENSE">Apache 2.0</a>
</p>

</div>

---

**Torus**는 Apple Silicon 및 Intel Mac을 위해 **Swift 6, AppKit/SwiftUI, C/IOKit**으로 제작된 순수 네이티브 제어 센터입니다. 단일 `NSStatusItem`과 적응형 **Liquid Glass Bento 콕핏** 안에 **11개의 통합 모듈**과 **13개의 선택형 메뉴 막대 캡슐**을 담았습니다.

---

## 스크린샷

### 라이브 Bento 콕핏 · 빠른 사용자화 · 재생 중 상세 화면

<table>
  <tr>
    <td width="31%" align="center" valign="bottom">
      <strong>라이브 콕핏</strong><br />
      <sub>11개 모듈 &amp; <code>⌘K</code></sub><br /><br />
      <img src="docs/assets/screenshots/en/console-cockpit.webp" alt="Torus Bento Cockpit" height="380" />
    </td>
    <td width="31%" align="center" valign="bottom">
      <strong>빠른 사용자화</strong><br />
      <sub>아이콘·테마·글래스</sub><br /><br />
      <img src="docs/assets/screenshots/en/console-quick-customize.webp" alt="Slots and Quick Customize" height="380" />
    </td>
    <td width="38%" align="center" valign="bottom">
      <strong>재생 중 상세 뷰</strong><br />
      <sub>아트워크·탐색·제어</sub><br /><br />
      <img src="docs/assets/screenshots/en/console-now-playing.webp" alt="Now Playing Drilldown" height="380" />
    </td>
  </tr>
</table>

### 8-채널 설정 센터 하이라이트

<table>
  <tr>
    <td width="50%" align="center">
      <strong>기본 아이콘 &amp; 메뉴 막대/Dock 통합 미리보기</strong><br />
      <sub>Open Squircle (1:1) / Split Torus / Classic Ring 및 4종 Dock 배경</sub><br /><br />
      <img src="docs/assets/screenshots/en/settings-01-primary-icon.webp" alt="Primary Icon Settings" width="440" />
    </td>
    <td width="50%" align="center">
      <strong>14개 슬롯 캡슐 관리 및 노치 오버플로 보호</strong><br />
      <sub>세로 드래그 정렬, 노치 맥북 자동 접기 및 개별 호버 미리보기 제어</sub><br /><br />
      <img src="docs/assets/screenshots/en/settings-02-multi-capsules.webp" alt="Multi-Capsule Settings" width="440" />
    </td>
  </tr>
  <tr>
    <td width="50%" align="center">
      <strong>8종 비주얼 테마 &amp; 연속 Liquid Glass 투명도</strong><br />
      <sub>Avionics Cobalt 기본 강조색, 0%–70% 투명도 및 유휴 GPU 소모 제로</sub><br /><br />
      <img src="docs/assets/screenshots/en/settings-04-themes-glass.webp" alt="Themes and Liquid Glass" width="440" />
    </td>
    <td width="50%" align="center">
      <strong>스마트 씬 · 자동화 규칙 &amp; 온디바이스 Apple Intelligence</strong><br />
      <sub>데스크 스냅샷, 제로 폴링 규칙, FoundationModels 및 JSON 플러그인</sub><br /><br />
      <img src="docs/assets/screenshots/en/settings-10-scenes-automation.webp" alt="Scenes, Rules and AI" width="440" />
    </td>
  </tr>
</table>

<details>
<summary>나머지 스크린샷 모두 보기 (설정 7화면, 상세 3화면, 클립보드, 아이콘 가이드 4종)</summary>
<br />
<table>
  <tr>
    <td width="50%" align="center">
      <strong>실시간 스테이지 시뮬레이터 &amp; 3종 스타일 가이드</strong><br /><br />
      <img src="docs/assets/screenshots/en/settings-03-palette-guide.webp" alt="Palette and Guide" width="440" />
    </td>
    <td width="50%" align="center">
      <strong>모듈 순서, 패널 레이아웃 &amp; 스크롤 방지</strong><br /><br />
      <img src="docs/assets/screenshots/en/settings-05-panel-layout.webp" alt="Panel Layout" width="440" />
    </td>
  </tr>
  <tr>
    <td width="50%" align="center">
      <strong>전력 흐름 &amp; 충전 제한 (TorusPowerHelper XPC v4)</strong><br /><br />
      <img src="docs/assets/screenshots/en/settings-06-power-awake.webp" alt="Power and Awake" width="440" />
    </td>
    <td width="50%" align="center">
      <strong>블루투스 전환, 재생 중 동기화 &amp; 외장 모니터 DDC/CI</strong><br /><br />
      <img src="docs/assets/screenshots/en/settings-07-peripherals-audio.webp" alt="Peripherals and Display" width="440" />
    </td>
  </tr>
  <tr>
    <td width="50%" align="center">
      <strong>시스템 센서 주기 &amp; 네트워크 속도 단위</strong><br /><br />
      <img src="docs/assets/screenshots/en/settings-08-vitals-sensors.webp" alt="Vitals and Sensors" width="440" />
    </td>
    <td width="50%" align="center">
      <strong>SQLite WAL 클립보드 &amp; 개인정보 필터</strong><br /><br />
      <img src="docs/assets/screenshots/en/settings-09-clipboard.webp" alt="Clipboard Settings" width="440" />
    </td>
  </tr>
  <tr>
    <td width="50%" align="center" valign="bottom">
      <strong>일반 설정, 전역 단축키, 5개 언어 및 백업</strong><br /><br />
      <img src="docs/assets/screenshots/en/settings-12-general-system.webp" alt="General Preferences" width="440" />
    </td>
    <td width="50%" align="center" valign="bottom">
      <strong>13종 선택형 캡슐 가이드</strong><br /><br />
      <img src="docs/assets/screenshots/en/guide-capsules.webp" alt="Capsules Guide" height="392" />
    </td>
  </tr>
</table>
<br />
<table>
  <tr>
    <td width="50%" align="center">
      <strong>상세 · CPU &amp; 메모리</strong><br /><br />
      <img src="docs/assets/screenshots/en/drill-vitals-cpu-memory.webp" alt="CPU and Memory Drilldown" height="380" />
    </td>
    <td width="50%" align="center">
      <strong>상세 · GPU &amp; 온도·팬</strong><br /><br />
      <img src="docs/assets/screenshots/en/drill-vitals-gpu-thermal.webp" alt="GPU and Thermal Drilldown" height="380" />
    </td>
  </tr>
  <tr>
    <td width="50%" align="center">
      <strong>상세 · 메모리 &amp; Swap</strong><br /><br />
      <img src="docs/assets/screenshots/en/drill-vitals-memory-gpu.webp" alt="Memory and Swap Drilldown" height="380" />
    </td>
    <td width="50%" align="center">
      <strong>독립 클립보드 패널</strong><br /><br />
      <img src="docs/assets/screenshots/en/console-clipboard-panel.webp" alt="Clipboard Panel" height="380" />
    </td>
  </tr>
</table>
<br />
<table>
  <tr>
    <td width="33%" align="center" valign="bottom">
      <strong>Open Squircle (1:1)</strong><br /><br />
      <img src="docs/assets/screenshots/en/guide-squircle.webp" alt="Open Squircle Guide" height="300" />
    </td>
    <td width="33%" align="center" valign="bottom">
      <strong>Split Torus</strong><br /><br />
      <img src="docs/assets/screenshots/en/guide-split-torus.webp" alt="Split Torus Guide" height="300" />
    </td>
    <td width="33%" align="center" valign="bottom">
      <strong>Classic 3-in-1 Ring</strong><br /><br />
      <img src="docs/assets/screenshots/en/guide-classic-ring.webp" alt="Classic 3-in-1 Ring Guide" height="300" />
    </td>
  </tr>
</table>
</details>

---

## 핵심 강점

| 네이티브 완성도 &amp; 아이콘 통일 | 3종 기본 스타일 &amp; 13개 캡슐 | 8-채널 설정 &amp; Liquid Glass | 하드웨어 실측 &amp; 유휴 폴링 제로 |
| :--- | :--- | :--- | :--- |
| Electron/WebView 없는 Swift 6 + C/IOKit/Mach 구현. Finder 정적 아트워크와 Dock 타일 모두 조각 유리 브랜드 블루 배경과 **Avionics Cobalt**를 기본 적용. | 4방향 대칭 **Open Squircle (1:1)**, **Split Torus**, **Classic 3-in-1 Ring** 지원. 14개 슬롯 드래그 정렬 및 노치 보호 제공. | `⌘F` 검색 가능한 4그룹 8채널 사이드바, 실시간 무대 미리보기, `0%–70%` 투명도 슬라이더, 대기 GPU 점유 0의 슬라이딩 렌즈. | 쓰기 후 리드백 검증으로 허위 성공 표시 배제. 디스플레이 잠자기 시 폴링 중단, `FoundationModels` 완전 온디바이스 실행. |

---

## 11개 핵심 모듈 &amp; 13개 선택형 캡슐

- **11개 핵심 모듈**: `awake`(잠자기 방지·저전력 자동 해제), `battery`(AppleSMC 전력·XPC v4 충전 제한), `network`(64비트 카운터·Wi-Fi·네트워크 진단), `vpn`(VPN / `utun` / 프록시 감지), `volume`(CoreAudio·데스크톱 및 브라우저 재생 중), `audioInput`(마이크 게인 및 음소거), `bluetooth`(AirPods 유닛별 배터리·ANC 전환), `inputSource`(입력 소스·Caps Lock), `systemControls`(DDC/CI 리드백 및 소프트웨어 Gamma), `clipboard`(SQLite WAL·Vision OCR·화면 고정·스크린샷 감시), `systemVitals`(CPU·메모리 압박도·GPU·온도/팬·DCP FPS·시작 프로그램 감사).
- **13개 선택형 캡슐**(기본 비활성화): `nowPlaying` · `clipboard` · `cpu` · `gpu` · `memory` · `network` · `temperature` · `fps` · `disk` · `power` · `focusMic` · `vitals` · `plugin`.

---

## 로컬 JSON 아이콘 플러그인

코드를 컴파일하거나 백그라운드 데몬을 띄우지 않고도 읽기 전용 배지를 표시할 수 있습니다. `git-branch`, `docker-containers`, `pomodoro-focus`, `ci-build-status`, `ai-token-quota` **5종 원클릭 템플릿**을 제공하며 `~/Library/Application Support/Torus/IconPlugins/<plugin-id>/`에서 `64 KB` 제한으로 안전하게 읽습니다.

---

## 빠른 시작

1. [GitHub Releases](https://github.com/LunvexAI/Torus/releases/latest)에서 `Torus-1.1.0.dmg`를 다운로드하고 **Torus.app**을 **Applications**로 드래그합니다.
2. 커뮤니티 빌드는 Ad-hoc 서명을 사용하므로 최초 실행 시 터미널에서 아래 명령을 실행하세요:
   ```bash
   xattr -cr /Applications/Torus.app && open /Applications/Torus.app
   ```
3. 덮어쓰기 업데이트 후에도 위치·블루투스·손쉬운 사용 권한을 유지하려면 DMG 마운트 상태에서 `bash /Volumes/Torus*/Local-Sign-Torus.command`를 한 번 실행할 수 있습니다([docs/ko/INSTALL_GUIDE.md](docs/ko/INSTALL_GUIDE.md)).
4. **소스 빌드 및 테스트**:
   ```bash
   git clone https://github.com/LunvexAI/Torus.git && cd Torus
   bash scripts/verify-local.sh
   bash scripts/release-preflight.sh
   VERSION=1.1.0 REQUIRE_SIGNING=0 bash scripts/release.sh
   ```

---

## 권한 및 개인정보 보호

분석 데이터 수집 및 외부 전송은 전혀 없습니다. **블루투스**, **위치 서비스(macOS 14+ Wi-Fi 이름 표시용·좌표 저장 없음)**, **로컬 네트워크**, **손쉬운 사용(클립보드 자동 붙여넣기)**, **자동화(실행 중인 미디어 앱/브라우저 전용)**, **화면 기록(영역 캡처 실행 시에만)**, **권한 도우미(`SecCode` 검증·120초 유휴 종료)** 모두 선택 사항이며 로컬에서만 동작합니다.

---

## 문서, 라이선스 및 법적 고지

| 문서 / 정책 | 설명 | 링크 |
| :--- | :--- | :--- |
| **개발 가드레일** | 단방향 의존성 규칙, 정직성 원칙, 5개 언어 검증, 릴리스 게이트 | [docs/ko/AGENTS.md](docs/ko/AGENTS.md) |
| **설치 가이드** | 최초 실행 Gatekeeper 허용 및 로컬 자체 서명 안내 | [docs/ko/INSTALL_GUIDE.md](docs/ko/INSTALL_GUIDE.md) |
| **아키텍처 설계** | 계층 경계, 제로 폴링, DDC/CI 및 Liquid Glass 구조 | [docs/ko/ARCHITECTURE.md](docs/ko/ARCHITECTURE.md) |
| **도메인 용어 & ADR** | 핵심 도메인 모델 및 ADR-001 ~ ADR-006 | [docs/ko/CONTEXT.md](docs/ko/CONTEXT.md) |
| **아이콘 설계 명세** | `120×120` 좌표계, 2레이어 파이프라인, 3종 기본 아이콘 | [docs/ko/DATA_DRIVEN_ICON_SPEC.md](docs/ko/DATA_DRIVEN_ICON_SPEC.md) |
| **배포 & Sparkle 규격** | Universal 2 패키징, Sparkle 2.x 게이트 및 Homebrew Cask | [docs/ko/SPARKLE_AND_DISTRIBUTION.md](docs/ko/SPARKLE_AND_DISTRIBUTION.md) |
| **기여 가이드** | 개발 환경, 코드 규칙 및 로컬 검증 명령어 | [docs/ko/CONTRIBUTING.md](docs/ko/CONTRIBUTING.md) |
| **개인정보 처리방침** | 텔레메트리 제로 보장, 로컬 저장 구조 및 데이터 삭제 방법 | [docs/ko/PRIVACY.md](docs/ko/PRIVACY.md) |
| **이용 약관 & 면책 조항** | Apache 2.0 무보증 면책 및 AppleSMC·DDC/CI·클램셸 안전 안내 | [docs/ko/TERMS.md](docs/ko/TERMS.md) |
| **보안 정책** | 비-샌드박스 보안 경계 및 비공개 취약점 제보 절차 | [docs/ko/SECURITY.md](docs/ko/SECURITY.md) |
| **Apache 2.0 / NOTICE / 행동 강령 / 변경 이력** | 라이선스 전문, 저작권 고지, Contributor Covenant v2.1, 이중 언어 릴리스 노트 | [LICENSE](LICENSE) · [NOTICE](NOTICE) · [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md) · [CHANGELOG.md](CHANGELOG.md) |

- **상표권 고지**: Torus는 독립적인 오픈소스 프로젝트이며 Apple Inc.와 제휴·후원 관계가 없습니다. 문의: `torus@lunvexai.com` · 웹사이트: [https://torus.lunvexai.com](https://torus.lunvexai.com)

---

## 감사 인사

[LINUX DO](https://linux.do/) 커뮤니티의 지원과 오픈소스 정신에 감사드립니다.

---

<div align="center">
  <a href="LICENSE">Apache License 2.0</a> &nbsp;·&nbsp; Copyright &copy; 2026 LunvexAI / Torus contributors
</div>
