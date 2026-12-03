<div align="center">

<img src="docs/assets/torus-icon.png" alt="Torus App Icon" width="120" height="120" />

<h1>Torus</h1>

<p><strong>Native macOS Menu Bar Status &amp; Hardware Control Center</strong><br />Unifying sleep prevention, AppleSMC power flow, network throughput, audio/Bluetooth, external display DDC/CI, SQLite clipboard, and system vitals</p>

<p>
  <strong>English</strong> &nbsp;·&nbsp; <a href="README_ZH.md">简体中文</a>
</p>

<p>
  <a href="https://github.com/LunvexAI/Torus/releases/latest"><img src="https://img.shields.io/github/v/release/LunvexAI/Torus?style=flat-square&label=Release&color=059669" alt="Latest Release" /></a>
  <a href="https://github.com/LunvexAI/Torus/actions/workflows/release.yml"><img src="https://img.shields.io/github/actions/workflow/status/LunvexAI/Torus/release.yml?branch=main&style=flat-square&label=CI%20Build" alt="CI Build" /></a>
  <img src="https://img.shields.io/badge/macOS-14.0%2B%20Sonoma-111827?style=flat-square" alt="macOS 14.0+" />
  <img src="https://img.shields.io/badge/Swift-6.0%20Strict-059669?style=flat-square" alt="Swift 6.0" />
  <img src="https://img.shields.io/badge/Arch-Universal%202-1F2937?style=flat-square" alt="Universal 2" />
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-0284C7?style=flat-square" alt="MIT License" /></a>
</p>

<p>
  <a href="#why-torus">Why Torus</a> &nbsp;·&nbsp;
  <a href="#screenshots">Screenshots</a> &nbsp;·&nbsp;
  <a href="#11-core-modules--12-optional-capsules">Capabilities</a> &nbsp;·&nbsp;
  <a href="#local-json-icon-plugins">JSON Plugins</a> &nbsp;·&nbsp;
  <a href="#quick-start">Quick Start</a> &nbsp;·&nbsp;
  <a href="#installation--troubleshooting">Troubleshooting</a> &nbsp;·&nbsp;
  <a href="#permissions--privacy">Permissions</a> &nbsp;·&nbsp;
  <a href="#architecture">Architecture</a>
</p>

</div>

---

**Torus** is a native macOS menu bar command center built for both Apple Silicon and Intel Macs. Written in **Swift 6, AppKit/SwiftUI, and C/IOKit**, it brings **11 integrated hardware/system modules** and **12 optional menu bar capsules** into a single unified `NSStatusItem` and a **Liquid Glass Bento cockpit**.

---

## Why Torus

| Pure Native Performance | Unified Single-Slot Strip | Real Hardware Truth & Zero Idle Polling | Privacy-First & Auditable |
| :--- | :--- | :--- | :--- |
| Built with Swift 6 + C/IOKit/Mach with zero Electron or WebView overhead. Supports `NSGlassEffectView` on macOS 26 with clean fallbacks back to macOS 14+. | Renders a minimal `OmniRing` icon by default to preserve notch space, and packs optional capsules inside one status item to eliminate 16–24pt macOS spacing gaps. | Hardware writes are read-back verified without optimistic UI fakes. Follows ADR-004: zero polling when displays sleep, sampling heavy sensors only on demand. | Zero analytics or telemetry. Read-only local JSON icon plugins (64 KB cap, symlink-blocked). Full 5-language localization and open engineering docs. |

---

## Screenshots

<table>
  <tr>
    <td width="50%" align="center">
      <strong>Liquid Glass Bento Cockpit</strong><br />
      <sub>Compact / Panorama (500×840) / Wide 2-column presets with drag-and-drop ordering</sub><br /><br />
      <img src="docs/assets/screenshots/en/console-cockpit.png" alt="Torus Bento Cockpit" width="380" />
    </td>
    <td width="50%" align="center">
      <strong>OmniRing Anatomy &amp; 12-Capsule Visual Guide</strong><br />
      <sub>Outer ring, center slot, and bottom arc encode battery, network, volume, and states</sub><br /><br />
      <img src="docs/assets/screenshots/en/settings-icon-guide.png" alt="OmniRing Visual Guide" width="460" />
    </td>
  </tr>
</table>

<table>
  <tr>
    <td width="50%" align="center">
      <strong>Capsule Presets &amp; Notch Width Risk Guard</strong><br />
      <img src="docs/assets/screenshots/en/settings-icons-capsules.png" alt="Icons and Capsules Settings" width="460" />
    </td>
    <td width="50%" align="center">
      <strong>Audio Devices, Bluetooth Takeover &amp; DDC/CI Control</strong><br />
      <img src="docs/assets/screenshots/en/settings-hardware-display.png" alt="Hardware and Display Settings" width="460" />
    </td>
  </tr>
  <tr>
    <td width="50%" align="center">
      <strong>Drag-and-Drop 11-Module Layout &amp; Glass/Solid Surface</strong><br />
      <img src="docs/assets/screenshots/en/settings-panels-layout.png" alt="Panel Layout Settings" width="460" />
    </td>
    <td width="50%" align="center">
      <strong>SQLite Clipboard Workbench &amp; Paste Stack Rules</strong><br />
      <img src="docs/assets/screenshots/en/settings-clipboard.png" alt="Clipboard Workbench Settings" width="460" />
    </td>
  </tr>
</table>

<details>
<summary>More screenshots (In-console quick customization &amp; battery/power helper settings)</summary>
<br />
<table>
  <tr>
    <td width="42%" align="center">
      <strong>In-Console Quick Customization</strong><br />
      <sub>Switch between 5 accent themes, panel presets, and Dock icon styles</sub><br /><br />
      <img src="docs/assets/screenshots/en/console-quick-customize.png" alt="In-console quick customization" width="340" />
    </td>
    <td width="58%" align="center">
      <strong>Battery Alerts, Power Flow &amp; Privileged Helper</strong><br />
      <sub>Honest charge-limit readout and SMAppService helper status</sub><br /><br />
      <img src="docs/assets/screenshots/en/settings-battery-power.png" alt="Battery and Power Settings" width="460" />
    </td>
  </tr>
</table>
</details>

---

## 11 Core Modules & 12 Optional Capsules

### 11 Cockpit Modules

| Module | Underlying Stack | Key Capabilities |
| :--- | :--- | :--- |
| **Keep Awake (`awake`)** | `IOPMAssertion` | Display-on or background-only sleep assertions, countdown presets, and configurable low-battery auto-release (5%–50%) |
| **Battery & Power Flow (`battery`)** | `IOKit` + `AppleSMC` + `SMAppService` | Adapter input, battery charge/discharge, total system (`PSTR`), backlight, and USB-C power flow; 1-min CPU+GPU energy top apps; optional `TorusPowerHelper` daemon |
| **Network & Live Speed (`network`)** | 64-bit `sysctl` + `CoreWLAN` + `NWPathMonitor` | 64-bit byte counters avoiding 4 GiB wrap, live throughput sparkline, 3-section Wi-Fi list, transparent Location guidance, and LAN IPv4 copy |
| **VPN & Proxy (`vpn`)** | `SystemConfiguration` + Darwin `proc_name` | Detects system VPN tunnels, active `utun` interfaces, HTTP/HTTPS/SOCKS5/PAC proxies, and running TUN clients |
| **Volume & Audio Output (`volume`)** | `CoreAudio` + `AudioToolbox` | Scroll-wheel volume adjustment on menu bar hover (reversible), device hiding/reordering, and 3-state Bluetooth volume tinting |
| **Audio Input (`audioInput`)** | `CoreAudio` | Input gain slider, one-click mute, live "in use" microphone badge, and input device management |
| **Bluetooth Peripherals (`bluetooth`)** | `IOBluetooth` + `pmset` | Per-component battery levels & charging badges (AirPods L/R/Case), ANC mode switching, and debounced low-battery alerts |
| **Keyboard & Input Source (`inputSource`)** | `Carbon` TIS | Real-time input source switching, Caps Lock indicator, and optional Pinyin center badge |
| **System & Displays (`systemControls`)** | `AVService` DDC/CI + `DisplayServices` + `ColorSync` | Built-in brightness slider, targeted external monitor `VCP 0x10` / `0x62` read-back control, software Gamma dimming fallback, BetterDisplay coexistence, and global hotkeys |
| **Clipboard Workbench (`clipboard`)** | `SQLite3` (WAL) + `Vision` OCR | Persistent 1–999 multi-UTI history, background image OCR, sequential Paste Stack (`⌘V` pop), mixed/exact/fuzzy/regex search, and 3D privacy ignore rules |
| **System Vitals & Sensors (`systemVitals`)** | `Mach` + `IOAccelerator` + `IOHID` + `IOReport` | CPU/load, 4-segment memory + `kern.memorystatus_level` pressure, GPU load, SMC/IOHID thermals & fans, disk I/O, Apple Silicon DCP FPS, and Top process inspection |

### 12 Optional Menu Bar Capsules

Disabled by default to keep your menu bar clean. Enable any subset in Onboarding or **Settings → Icons & Capsules** (with **Minimal / Developer / Full Telemetry** presets and 14"/16" notch width risk warnings):

- `clipboard` · `cpu` · `gpu` · `memory` · `network` · `temperature` · `fps` · `disk` · `power` · `focusMic` · `vitals` · `plugin`

### Interaction, Customization & Power Tools

- **Menu Bar & Dock Control**: Adjustable icon size (`16–26pt`) and 3 ring stroke weights, optional hover-to-preview (`0.2s` delay), reversible scroll-wheel volume adjustment on hover, 7-action context menu, and Dock tile mode with 4 background styles (System / Dark / Light / Transparent) synced to the active accent theme.
- **Cockpit & Theme Designer**: 3 panel size presets (Compact `472×640`, Panoramic `500×840`, Wide 2-Column `660×780`), Translucent Glass vs. High-Contrast Solid surfaces, 5 built-in accent themes, 10 zero-I/O icon state simulators, and an 11-slot color palette designer (including standby AC & separate AirPods L/R colors).
- **Global Hotkeys, Portability & Quiet Updates**: Carbon `RegisterEventHotKey` global shortcuts (toggle console, toggle clipboard popover, keep-awake, mic mute) with honest conflict detection, JSON preferences export/import (`Torus-Settings.json`), and full-screen-aware update deferral.

---

## Local JSON Icon Plugins

The 12th capsule renders custom read-only status badges from local JSON files without executing scripts:

- **Directory**: `~/Library/Application Support/Torus/IconPlugins/<plugin-id>/`
- **Security**: Strictly read-only, `64 KB` per-file cap, symlink & `..` traversal blocked, zero subprocess spawning.

<details>
<summary>Minimal plugin example (<code>manifest.json</code> + <code>data.json</code>)</summary>

`manifest.json`:

```json
{
  "id": "ping-monitor",
  "name": "Gateway Latency",
  "version": "1.0.0",
  "label": "PING",
  "unit": "ms",
  "maxLength": 16
}
```

`data.json`:

```json
{
  "value": "12ms",
  "tone": "good",
  "tooltip": "Gateway RTT 12ms"
}
```

</details>

---

## Quick Start

### Requirements

- **OS**: macOS 14.0 (Sonoma) or later (Apple Silicon or Intel)
- **For Building from Source**: Xcode 16+ / Swift 6 toolchain, `cc`, and `python3`

### 1. Download Prebuilt DMG

1. Download `Torus-1.0.0.dmg` (and optionally `Torus-1.0.0.dmg.sha256`) from [GitHub Releases](https://github.com/LunvexAI/Torus/releases/latest).
2. Verify integrity in Terminal (optional):

   ```bash
   shasum -a 256 -c Torus-1.0.0.dmg.sha256
   ```

3. Open the `.dmg` and drag **Torus.app** into the **Applications** folder.
4. Launch **Torus** from `/Applications`.

> [!IMPORTANT]
> **Signing & Notarization Notice**
> - Current community release `.dmg` builds are **Universal 2** (`arm64` + `x86_64`) and **ad-hoc signed** (not yet signed with an Apple Developer ID certificate or notarized by Apple).
> - On first launch, macOS Gatekeeper will require manual approval or clearing the quarantine attribute — see [Installation & Troubleshooting](#installation--troubleshooting) below.

### 2. Build & Run Full Verification Suite from Source

```bash
git clone https://github.com/LunvexAI/Torus.git
cd Torus

# Run C hardware bridge tests + Swift XCTest suite (9 suites, 182 tests)
bash scripts/verify-local.sh

# Run full release preflight (5-language parity, AppIcon, Sparkle/Cask checks, unit tests, TorusPowerHelper self-test)
bash scripts/release-preflight.sh
```

> `--disable-sandbox` is included in local scripts for sandboxed environments; GitHub Actions runners do not require it.

### 3. Local Packaging & Signed/Notarized Release Pipeline

```bash
# Build a local ad-hoc Universal 2 .app & .dmg for testing (does not emit .release-ready; do not distribute)
VERSION=1.0.0 REQUIRE_SIGNING=0 bash scripts/release.sh
open -n dist/Torus.app

# Full Developer ID signed + Apple notarized Universal 2 release build
DEVELOPER_ID_APPLICATION="Developer ID Application: <Your Name> (<TEAMID>)" \
NOTARY_KEYCHAIN_PROFILE="<keychain-profile>" \
bash scripts/release.sh
```

> [!NOTE]
> **Distribution Model & Sparkle Status**
> - Torus accesses hardware interfaces (`IOAVService`, `AppleSMC`, `sysctl`) directly and ships as a **non-sandboxed Developer ID notarized macOS app** ([Config/Torus.entitlements](Config/Torus.entitlements) sets `com.apple.security.app-sandbox = false`), outside the Mac App Store sandbox.
> - [Cask/torus.rb](Cask/torus.rb) is a template; `scripts/release.sh` outputs the publish-ready `dist/torus.rb` with verified SHA-256 checksums.
> - Sparkle `>= 2.6.0` is linked in `Package.swift`; placeholder keys are never committed. In-app auto-updates activate only when `SPARKLE_PUBLIC_ED_KEY` and `SPARKLE_FEED_URL` are injected at release time; otherwise Torus safely falls back to manual GitHub Releases API checks. See [docs/SPARKLE_AND_DISTRIBUTION.md](docs/SPARKLE_AND_DISTRIBUTION.md).

---

## Installation & Troubleshooting

If you encounter permission prompts, Gatekeeper warnings, or hardware behavior differences after installing, check the items below:

<details open>
<summary><strong>1. macOS says "Torus cannot be opened" or "is damaged" (Gatekeeper)</strong></summary>

Because the current community `v1.0.0` DMG uses ad-hoc signing rather than Apple Notarization, macOS flags downloaded apps with `com.apple.quarantine`:

- **Method A (Terminal, recommended)**: Move `Torus.app` to `/Applications`, then run:

  ```bash
  xattr -cr /Applications/Torus.app
  open /Applications/Torus.app
  ```

- **Method B (System Settings)**: Try opening `Torus.app` once, click **Done/Cancel**, then open **System Settings → Privacy & Security**, scroll down to the **Security** section, and click **Open Anyway**.

</details>

<details>
<summary><strong>2. Wi-Fi name (SSID) shows as hidden or redacted</strong></summary>

Starting in macOS 14 (Sonoma), Apple classifies current Wi-Fi SSID and nearby network scan details as Location Services data:

- Open **System Settings → Privacy & Security → Location Services** and enable **Torus**.
- Torus uses Location Services strictly for displaying Wi-Fi names and never records or uploads coordinates.

</details>

<details>
<summary><strong>3. Bluetooth peripherals or battery levels are empty</strong></summary>

- Open **System Settings → Privacy & Security → Bluetooth** and ensure **Torus** is enabled.
- Note that some third-party Bluetooth accessories do not expose standard battery profiles over HID/IOBluetooth; Torus only reports real firmware-reported percentages.

</details>

<details>
<summary><strong>4. Clipboard Auto-Paste or Paste Stack (`⌘V`) does not paste</strong></summary>

- Auto-pasting to the frontmost app requires Accessibility permission: **System Settings → Privacy & Security → Accessibility → enable Torus**.
- **Important for ad-hoc builds**: When upgrading or rebuilding an ad-hoc `.app`, macOS caches the previous code signature hash in the Accessibility list. If Auto-Paste stops working after an update, select **Torus** in **Accessibility**, click **`-`** to remove it, then click **`+`** to re-add `/Applications/Torus.app`.

</details>

<details>
<summary><strong>5. External monitor DDC/CI brightness or volume is unavailable</strong></summary>

- Some MacBook HDMI ports, DisplayLink docks, and USB-C hubs block I2C DDC/CI commands.
- When hardware DDC/CI read-back fails, Torus automatically enables **Software Gamma Dimming** (clamped safely `>= 0.25`, automatically restoring ColorSync settings on quit or hot-plug).
- If you already run **BetterDisplay**, switch **Settings → Hardware & Control → Display Control Backend** to **Auto** or **BetterDisplay** so Torus coordinates via BetterDisplay CLI without fighting for the display bus.

</details>

<details>
<summary><strong>6. Optional Privileged Power Helper (`TorusPowerHelper`) shows "Not Bundled" or cannot register</strong></summary>

- `SMAppService` requires launching from an actual `.app` bundle (ideally inside `/Applications/Torus.app`), not bare `swift run` binaries.
- When `TorusPowerHelper` cannot be approved due to ad-hoc signing rules on newer macOS versions, Torus honestly disables privileged `pmset` switches and leaves direct shortcuts to **System Settings → Battery**.

</details>

---

## Permissions & Privacy

Torus collects zero analytics. All hardware telemetry stays strictly on your Mac:

| Permission / Capability | Purpose | Required? | Privacy Guarantee |
| :--- | :--- | :--- | :--- |
| **Bluetooth** | Read battery/charging states of connected peripherals and switch audio outputs | Optional | Local HID/IOBluetooth inspection only |
| **Location Services** | Required by macOS 14+ to reveal current & nearby Wi-Fi SSID names | Optional | Never logs, stores, or uploads location data |
| **Local Network** | Read active interface LAN IPv4 address and wireless link parameters | Optional | Displayed locally in the network card only |
| **Accessibility** | Used only to dispatch `⌘V` when Clipboard Auto-Paste or Paste Stack is enabled | Optional | No keylogging; ignores password-manager concealed pasteboard types |
| **Privileged Power Helper** | `SMAppService` LaunchDaemon for cross-Mac low/high power mode & sleep control | Optional | Requires explicit user approval in System Settings; `SecCode` verified, 120s idle exit |

---

## Architecture

Torus enforces strict **unidirectional dependencies** across deep modules:

```mermaid
flowchart TB
    App["Torus (AppKit / SwiftUI Cockpit / Settings / Sparkle 2 Updater)"]
    Core["TorusCore (Providers / Coordinator / Models / OmniWidgetRenderer)"]
    Proto["TorusPowerHelperProtocol (XPC v3 Contract / pmset Parser)"]
    Bridge["TorusHardwareBridge (C / Mach / IOKit / AppleSMC / IOHID / DDC-CI)"]
    Helper["TorusPowerHelper (Optional SMAppService Privileged Daemon)"]

    App --> Core
    App --> Proto
    App --> Bridge
    Core --> Bridge
    Core --> Proto
    Helper --> Proto
```

### Documentation Index

| Document | Purpose |
| :--- | :--- |
| [AGENTS.md](AGENTS.md) | Engineering guardrails, honesty policy, localization parity & release gates |
| [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) | Module boundaries, on-demand scheduling & dual-layer rendering design |
| [docs/CONTEXT.md](docs/CONTEXT.md) | Architecture Decision Records (ADR-001 through ADR-006) |
| [docs/DATA_DRIVEN_ICON_SPEC.md](docs/DATA_DRIVEN_ICON_SPEC.md) | `OmniRing` geometry and two-layer menu bar rendering spec |
| [docs/SPARKLE_AND_DISTRIBUTION.md](docs/SPARKLE_AND_DISTRIBUTION.md) | Universal 2 signing, notarization & Sparkle key injection guide |
| [CHANGELOG.md](CHANGELOG.md) | Release history |
| [CONTRIBUTING.md](CONTRIBUTING.md) | Contribution workflow, style rules & verification checklist |
| [SECURITY.md](SECURITY.md) | Vulnerability reporting & hardware/plugin security boundaries |

---

## Localization & Contributing

- **Built-in 5 Languages**: `zh-Hans`, `zh-Hant`, `en`, `ja`, and `ko` (both `Localizable.strings` and `InfoPlist.strings`), strictly verified for key parity by `PreferencesAndLocalizationTests.testLocalizationKeyParity`.
- Contributions are welcome! Please open an [Issue](https://github.com/LunvexAI/Torus/issues) or read [CONTRIBUTING.md](CONTRIBUTING.md) before submitting a Pull Request.

---

<div align="center">
  Released under the <a href="LICENSE">MIT License</a> &nbsp;·&nbsp; Copyright &copy; 2026 LunvexAI / Torus contributors
</div>
