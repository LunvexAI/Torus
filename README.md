<div align="center">

<a href="https://github.com/LunvexAI/Torus">
  <img src="docs/assets/torus-icon.png" alt="Torus App Icon" width="136" height="136" />
</a>

<h1>Torus</h1>

<p><strong>Native macOS Menu Bar Status &amp; Hardware Control Center</strong><br />One unified icon and Liquid Glass Bento cockpit for keep-awake assertions, AppleSMC power flow &amp; charge limits, 64-bit network telemetry, audio/Bluetooth, desktop &amp; browser Now Playing, DDC/CI displays, SQLite clipboard + OCR, edge automations, and on-device Apple Intelligence.</p>

<p>
  <strong>English</strong> &nbsp;·&nbsp;
  <a href="README_ZH.md">简体中文</a> &nbsp;·&nbsp;
  <a href="README_ZH_TW.md">繁體中文</a> &nbsp;·&nbsp;
  <a href="README_JA.md">日本語</a> &nbsp;·&nbsp;
  <a href="README_KO.md">한국어</a>
</p>

<p>
  <a href="https://torus.lunvexai.com"><img src="https://img.shields.io/badge/Website-torus.lunvexai.com-0A84FF?style=flat-square" alt="Official Website" /></a>
  <a href="https://github.com/LunvexAI/Torus/releases/latest"><img src="https://img.shields.io/github/v/release/LunvexAI/Torus?style=flat-square&label=Release&color=0284C7" alt="Latest Release" /></a>
  <a href="https://github.com/LunvexAI/Torus/actions/workflows/release.yml"><img src="https://img.shields.io/github/actions/workflow/status/LunvexAI/Torus/release.yml?branch=main&style=flat-square&label=CI%20Build" alt="CI Build" /></a>
  <img src="https://img.shields.io/badge/macOS-14.0%2B%20Sonoma-111827?style=flat-square" alt="macOS 14.0+" />
  <img src="https://img.shields.io/badge/Swift-6.0%20Strict-0284C7?style=flat-square" alt="Swift 6.0" />
  <img src="https://img.shields.io/badge/Arch-Universal%202-1F2937?style=flat-square" alt="Universal 2" />
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-Apache%202.0-059669?style=flat-square" alt="Apache-2.0 License" /></a>
</p>

<p>
  <strong><a href="https://torus.lunvexai.com">Official Website</a></strong> &nbsp;·&nbsp;
  <strong><a href="https://github.com/LunvexAI/Torus/releases/latest">Download v1.1.0 DMG</a></strong> &nbsp;·&nbsp;
  <a href="docs/INSTALL_GUIDE.md">Install Guide</a> &nbsp;·&nbsp;
  <a href="#screenshots">Screenshots</a> &nbsp;·&nbsp;
  <a href="#11-core-modules--13-optional-capsules">Capabilities</a> &nbsp;·&nbsp;
  <a href="#permissions--privacy">Permissions</a> &nbsp;·&nbsp;
  <a href="PRIVACY.md">Privacy Policy</a> &nbsp;·&nbsp;
  <a href="TERMS.md">Terms</a> &nbsp;·&nbsp;
  <a href="LICENSE">Apache-2.0</a>
</p>

</div>

---

**Torus** is a native macOS command center crafted in **Swift 6, AppKit/SwiftUI, and C/IOKit** for Apple Silicon and Intel Macs. Designed around zero idle overhead and verified hardware truth, it condenses **11 integrated hardware &amp; productivity modules** and **13 optional menu bar capsules** into a single minimal `NSStatusItem` and an adaptive **Liquid Glass Bento cockpit**.

---

## Screenshots

### Live Bento Cockpit, Quick Customize &amp; Now Playing

<table>
  <tr>
    <td width="31%" align="center" valign="bottom">
      <strong>Bento Cockpit</strong><br />
      <sub>11 modules &amp; <code>⌘K</code> drawer</sub><br /><br />
      <img src="docs/assets/screenshots/en/console-cockpit.webp" alt="Torus Live Bento Cockpit" height="380" />
    </td>
    <td width="31%" align="center" valign="bottom">
      <strong>Slots &amp; Quick Customize</strong><br />
      <sub>Styles, themes &amp; glass</sub><br /><br />
      <img src="docs/assets/screenshots/en/console-quick-customize.webp" alt="Slots and Quick Customize" height="380" />
    </td>
    <td width="38%" align="center" valign="bottom">
      <strong>Now Playing Drilldown</strong><br />
      <sub>Artwork, seek &amp; transport</sub><br /><br />
      <img src="docs/assets/screenshots/en/console-now-playing.webp" alt="Now Playing Compact Drilldown" height="380" />
    </td>
  </tr>
</table>

### 8-Channel Settings Center Highlights

<table>
  <tr>
    <td width="50%" align="center">
      <strong>Primary Icon &amp; Unified App/Dock Preview</strong><br />
      <sub>Open Squircle (1:1), Split Torus, Classic Ring, and 4 Dock tile backdrops</sub><br /><br />
      <img src="docs/assets/screenshots/en/settings-01-primary-icon.webp" alt="Primary Icon Settings" width="440" />
    </td>
    <td width="50%" align="center">
      <strong>14-Slot Capsule Manager &amp; Reordering</strong><br />
      <sub>Smooth vertical drag-reorder, notch overflow protection, and per-capsule hover toggles</sub><br /><br />
      <img src="docs/assets/screenshots/en/settings-02-multi-capsules.webp" alt="Multi-Capsule Manager Settings" width="440" />
    </td>
  </tr>
  <tr>
    <td width="50%" align="center">
      <strong>8 Visual Themes &amp; Continuous Liquid Glass</strong><br />
      <sub>Avionics Cobalt default accent, 0%–70% calibrated Liquid Glass, and zero-idle-GPU lenses</sub><br /><br />
      <img src="docs/assets/screenshots/en/settings-04-themes-glass.webp" alt="Themes and Liquid Glass Settings" width="440" />
    </td>
    <td width="50%" align="center">
      <strong>Smart Scenes, Automation &amp; Apple Intelligence</strong><br />
      <sub>Desk snapshots, zero-polling rules, local FoundationModels, and JSON plugins</sub><br /><br />
      <img src="docs/assets/screenshots/en/settings-10-scenes-automation.webp" alt="Scenes, Rules and AI Settings" width="440" />
    </td>
  </tr>
</table>

<details>
<summary>Explore all remaining screenshots (7 Settings channels, 3 Vitals drilldowns, Clipboard panel, and 4 Icon Guides)</summary>
<br />
<table>
  <tr>
    <td width="50%" align="center">
      <strong>Unified Stage Simulator, Palette &amp; Three-Style Guide</strong><br />
      <sub>Zero-side-effect live stage, semantic hex overrides, and 3 primary icon guides</sub><br /><br />
      <img src="docs/assets/screenshots/en/settings-03-palette-guide.webp" alt="Palette and Guide Settings" width="440" />
    </td>
    <td width="50%" align="center">
      <strong>Console Module Ordering, Sizing &amp; Scroll Guards</strong><br />
      <sub>Reorder all 11 modules, switch Compact/Panoramic/Wide layouts, and scroll-wheel locks</sub><br /><br />
      <img src="docs/assets/screenshots/en/settings-05-panel-layout.webp" alt="Console and Panel Layout Settings" width="440" />
    </td>
  </tr>
  <tr>
    <td width="50%" align="center">
      <strong>Power Flow, Awake Guard &amp; Privileged Helper</strong><br />
      <sub>AppleSMC charge limits (50%–95%), low-battery auto-release, and XPC v4 status</sub><br /><br />
      <img src="docs/assets/screenshots/en/settings-06-power-awake.webp" alt="Power and Awake Settings" width="440" />
    </td>
    <td width="50%" align="center">
      <strong>Bluetooth Takeover, Now Playing &amp; Multi-Display DDC/CI</strong><br />
      <sub>Per-ear AirPods battery, browser media tracking, and read-back verified DDC/CI</sub><br /><br />
      <img src="docs/assets/screenshots/en/settings-07-peripherals-audio.webp" alt="Peripherals and Display Settings" width="440" />
    </td>
  </tr>
  <tr>
    <td width="50%" align="center">
      <strong>System Vitals Cadence, Sensors &amp; Speed Formatting</strong><br />
      <sub>Split fast/slow polling presets, thermal/fan sensors, and Pinyin input label</sub><br /><br />
      <img src="docs/assets/screenshots/en/settings-08-vitals-sensors.webp" alt="Vitals and Sensors Settings" width="440" />
    </td>
    <td width="50%" align="center">
      <strong>SQLite Clipboard Workbench, Pins &amp; Privacy Filters</strong><br />
      <sub>1–999 WAL history, hover preview delay, screenshot watcher, and 3D ignore rules</sub><br /><br />
      <img src="docs/assets/screenshots/en/settings-09-clipboard.webp" alt="Clipboard Settings" width="440" />
    </td>
  </tr>
  <tr>
    <td width="50%" align="center" valign="bottom">
      <strong>General Preferences, Hotkeys, 5 Languages &amp; Backup</strong><br />
      <sub>Native login startup, Carbon shortcuts, instant locale switching, and JSON import/export</sub><br /><br />
      <img src="docs/assets/screenshots/en/settings-12-general-system.webp" alt="General Preferences Settings" width="440" />
    </td>
    <td width="50%" align="center" valign="bottom">
      <strong>13 Optional Menu Bar Capsules Guide</strong><br />
      <sub>Visual index for Now Playing, CPU, GPU, RAM, Network, Temp, Disk, Power, and Plugins</sub><br /><br />
      <img src="docs/assets/screenshots/en/guide-capsules.webp" alt="Optional Menu Bar Capsules Guide" height="392" />
    </td>
  </tr>
</table>
<br />
<table>
  <tr>
    <td width="50%" align="center">
      <strong>Vitals Drilldown · CPU &amp; Memory</strong><br /><br />
      <img src="docs/assets/screenshots/en/drill-vitals-cpu-memory.webp" alt="CPU and Memory Drilldown" height="380" />
    </td>
    <td width="50%" align="center">
      <strong>Vitals Drilldown · GPU &amp; Thermal</strong><br /><br />
      <img src="docs/assets/screenshots/en/drill-vitals-gpu-thermal.webp" alt="GPU and Thermal Drilldown" height="380" />
    </td>
  </tr>
  <tr>
    <td width="50%" align="center">
      <strong>Vitals Drilldown · Memory &amp; Swap</strong><br /><br />
      <img src="docs/assets/screenshots/en/drill-vitals-memory-gpu.webp" alt="Memory and Swap Drilldown" height="380" />
    </td>
    <td width="50%" align="center">
      <strong>Persistent Clipboard Panel</strong><br /><br />
      <img src="docs/assets/screenshots/en/console-clipboard-panel.webp" alt="Persistent Clipboard Panel" height="380" />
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

## Why Torus

| Native Craft &amp; Unified Identity | 3 Primary Styles &amp; 13 Capsules | 8-Channel Settings &amp; Liquid Glass | Hardware Truth &amp; Zero Idle Polling |
| :--- | :--- | :--- | :--- |
| Written in Swift 6 + C/IOKit/Mach with zero Electron or WebView bloat. Static Finder artwork and dynamic Dock tiles share the sculpted Brand Blue polar-radar squircle paired with **Avionics Cobalt** by default. | Ships with four-way symmetric **Open Squircle (1:1)** (`prismCapsule`), **Split Torus**, and **Classic 3-in-1 Ring**. Drag-reorder 14 menu bar slots with automatic notch-overflow protection. | Searchable (`⌘F`) **4-Group, 8-Channel** sidebar with live menu bar/Dock stage previews, `0%–70%` Liquid Glass tuning, and transient sliding lenses with zero idle GPU draw. | Hardware writes read back before updating UI — never optimistic fakes. Zero polling on display sleep, edge-triggered desk rules, and strict on-device `FoundationModels` inference. |

---

## 11 Core Modules &amp; 13 Optional Capsules

### 11 Cockpit Modules

| Module | Underlying Stack | Key Capabilities |
| :--- | :--- | :--- |
| **Keep Awake (`awake`)** | `IOPMAssertion` | Display-on or lock-active sleep assertions, countdown presets, and configurable low-battery auto-release (`5%–50%`) |
| **Battery &amp; Power Flow (`battery`)** | `IOKit` + `AppleSMC` + `SMAppService` | Adapter input, battery charge/discharge, total system (`PSTR`) wattage, energy-top apps, and optional `TorusPowerHelper` (XPC v4) for low/high power modes &amp; hardware charge limits |
| **Network &amp; Live Speed (`network`)** | 64-bit `sysctl` + `CoreWLAN` + `NWPathMonitor` | 64-bit counters avoiding 4 GiB wrap, live sparkline, 3-section Wi-Fi picker, transparent Location prompt handling, latency/public IP/DNS flush tools, and LAN IPv4 copy |
| **VPN &amp; Proxy (`vpn`)** | `SystemConfiguration` + Darwin `proc_name` | Detects system VPN tunnels, active `utun` interfaces, HTTP/HTTPS/SOCKS5/PAC proxies, and running TUN clients |
| **Audio Output &amp; Now Playing (`volume`)** | `CoreAudio` + `AudioToolbox` + AppleScript | Scroll-wheel volume (off by default), device hiding/reordering, 3-state Bluetooth volume tinting, and built-in **Now Playing** for Music, Spotify, NetEase, QQ Music, Soda, Kugou &amp; active browser media tabs (YouTube, Bilibili, etc.) |
| **Audio Input (`audioInput`)** | `CoreAudio` | Gain slider, one-click mute, active microphone indicator, and ordered input device switching |
| **Bluetooth Peripherals (`bluetooth`)** | `IOBluetooth` + `pmset` | Per-component battery &amp; charging badges (AirPods L/R/Case), ANC mode switching, and debounced low-battery alerts |
| **Keyboard &amp; Input Source (`inputSource`)** | `Carbon` TIS | Real-time input source switching, Caps Lock indicator, and optional Pinyin center badge |
| **System &amp; Displays (`systemControls`)** | `AVService` DDC/CI + `DisplayServices` + `ColorSync` | Built-in brightness slider, targeted external display `VCP 0x10` / `0x62` read-back control, Software Gamma dimming fallback, BetterDisplay coexistence, and global hotkeys |
| **Clipboard Workbench (`clipboard`)** | `SQLite3` (WAL) + `Vision` OCR + `DispatchSource` | 1–999 multi-UTI history, durable Snippets, image OCR, sequential Paste Stack (`⌘V` pop), **Screen Pinning** with zoom/opacity/click-through, **Region Capture to Pin/OCR**, screenshot watcher, and 3D privacy filters |
| **System Vitals &amp; Startup Audit (`systemVitals`)** | `Mach` + `IOAccelerator` + `IOHID` + `IOReport` | CPU/load, 4-segment RAM + memory pressure, GPU load, SMC/IOHID thermals &amp; fans, disk I/O, Apple Silicon DCP FPS, Top processes, and `LaunchAgents` / `LaunchDaemons` signature audit |

### 13 Optional Menu Bar Capsules

Disabled by default to keep your menu bar clean. Enable any subset in **Onboarding** or **Settings → Menu Bar &amp; Icons → Capsules**:

- `nowPlaying` (Scrolling marquee collapsing to 1:1 when idle) · `clipboard` · `cpu` · `gpu` · `memory` (`RAM`) · `network` (`↑`/`↓`) · `temperature` (`TEMP`) · `fps` (Apple Silicon DCP FPS) · `disk` (`SSD`) · `power` (`PWR` / `BAT`) · `focusMic` (Meeting mic guard) · `vitals` (Compact telemetry ring) · `plugin` (Read-only custom JSON pill)

---

## Local JSON Icon Plugins

Render read-only two-line badges directly in your menu bar without compiling plugins or running background daemons. **Settings → Scenes, Rules &amp; AI → AI &amp; JSON Plugins** includes **5 one-click templates** (`git-branch`, `docker-containers`, `pomodoro-focus`, `ci-build-status`, `ai-token-quota`):

- **Directory**: `~/Library/Application Support/Torus/IconPlugins/<plugin-id>/`
- **Security**: Strictly read-only JSON parser capped at `64 KB` per file, blocking symlinks, `..` traversal, and subprocess execution.

<details>
<summary>Minimal plugin schema (<code>manifest.json</code> + <code>data.json</code>)</summary>

`manifest.json`:

```json
{
  "id": "git-branch",
  "name": "Git Active Branch",
  "label": "GIT",
  "refreshIntervalSeconds": 3,
  "dataFile": "data.json"
}
```

`data.json`:

```json
{
  "title": "GIT",
  "value": "main",
  "accentHex": "#0A84FF",
  "tooltip": "Git: main"
}
```

</details>

---

## Quick Start

### System Requirements

- **OS**: macOS 14.0 (Sonoma) or later (Apple Silicon or Intel)
- **Building from Source**: Xcode 16+ / Swift 6 toolchain, `cc`, and `python3`

### 1. Install Prebuilt Release

1. Download `Torus-1.1.0.dmg` (and optionally `Torus-1.1.0.dmg.sha256`) from [GitHub Releases](https://github.com/LunvexAI/Torus/releases/latest).
2. Drag **Torus.app** into **Applications**.
3. **Bypass first-launch Gatekeeper prompt**: Community builds use ad-hoc signing rather than paid Apple Notarization. Run once in Terminal (or click **Open Anyway** in **System Settings → Privacy &amp; Security**):

   ```bash
   xattr -cr /Applications/Torus.app && open /Applications/Torus.app
   ```

> [!TIP]
> **Optional: Keep Location, Bluetooth &amp; Accessibility Permissions Across Upgrades**
> Without a paid Developer ID certificate, each ad-hoc build generates a new binary hash. While the DMG is mounted and `Torus.app` is in `/Applications`, run the bundled script once to bind a reusable local certificate (`"Torus Local Signer"`):
> ```bash
> bash /Volumes/Torus*/Local-Sign-Torus.command
> ```
> See the full **[Installation &amp; Local Self-Signing Guide](docs/INSTALL_GUIDE.md)** for details.

### 2. Build, Test &amp; Package from Source

```bash
git clone https://github.com/LunvexAI/Torus.git
cd Torus

# Run C hardware bridge tests + full Swift 6 unit test suite
bash scripts/verify-local.sh

# Run full preflight (5-language key parity, AppIcon, Sparkle/Cask checks, unit tests, helper self-test)
bash scripts/release-preflight.sh

# Build a Universal 2 .app & .dmg (pure ad-hoc by default, no local certificate captured)
VERSION=1.1.0 REQUIRE_SIGNING=0 bash scripts/release.sh
```

> [!NOTE]
> **Distribution &amp; Sparkle Transparency**
> - Torus requires direct hardware interfaces (`IOAVService`, `AppleSMC`, `sysctl`) and targets non-sandboxed direct distribution ([Config/Torus.entitlements](Config/Torus.entitlements) sets `com.apple.security.app-sandbox = false`).
> - [Cask/torus.rb](Cask/torus.rb) is a template; `scripts/release.sh` generates `dist/torus.rb` with verified SHA-256 checksums.
> - Sparkle `>= 2.6.0` is linked without committed keys; it activates only when `SPARKLE_PUBLIC_ED_KEY` and `SPARKLE_FEED_URL` are supplied at release time, falling back cleanly to GitHub Releases checks otherwise. See [docs/SPARKLE_AND_DISTRIBUTION.md](docs/SPARKLE_AND_DISTRIBUTION.md).

---

## Troubleshooting

<details>
<summary><strong>1. macOS says "Torus cannot be opened" or "is damaged"</strong></summary>

Community builds use ad-hoc signing instead of Apple Notarization. Move `Torus.app` to `/Applications` and run:

```bash
xattr -cr /Applications/Torus.app && open /Applications/Torus.app
```

</details>

<details>
<summary><strong>2. Location, Bluetooth, or Accessibility permissions reset after an update</strong></summary>

Toggle **Torus** off and on in **System Settings → Privacy &amp; Security**, or run `bash /Volumes/Torus*/Local-Sign-Torus.command` once to bind `"Torus Local Signer"` before future overwrite updates.

</details>

<details>
<summary><strong>3. Wi-Fi name (SSID) shows as redacted</strong></summary>

Since macOS 14 (Sonoma), Wi-Fi SSID visibility requires **Location Services**. Enable **Torus** in **System Settings → Privacy &amp; Security → Location Services**. Torus never stores or transmits coordinates.

</details>

<details>
<summary><strong>4. External monitor DDC/CI unavailable or Power Helper shows "Not Bundled"</strong></summary>

If an adapter blocks I2C DDC/CI, Torus seamlessly engages **Software Gamma Dimming**. `TorusPowerHelper` requires launching from a full `.app` bundle (e.g., `/Applications/Torus.app`) and approval in **System Settings → Login Items**.

</details>

---

## Permissions &amp; Privacy

Zero analytics, zero telemetry servers, zero background tracking. Every hardware probe runs locally on your Mac:

| Permission / Capability | Purpose | Required? | Privacy Guarantee |
| :--- | :--- | :--- | :--- |
| **Bluetooth** | Read peripheral battery/charging status and switch audio outputs | Optional | Local HID/IOBluetooth queries only |
| **Location Services** | Required by macOS 14+ to display active &amp; nearby Wi-Fi SSIDs | Optional | Zero coordinate storage or upload |
| **Local Network** | Inspect active LAN IPv4 address and wireless link rates | Optional | Displayed locally inside the network card |
| **Accessibility** | Dispatch `⌘V` for Clipboard Auto-Paste &amp; Paste Stack | Optional | Zero keylogging; respects concealed pasteboard types |
| **Automation (Apple Events)** | Read track info &amp; control playback in running Music/Spotify or browser tabs | Optional | Disabled by default; never launches closed apps |
| **Screen Recording** | Used strictly on demand for **Region Capture to Pin / OCR** | Optional | Zero continuous or background recording |
| **Privileged Power Helper** | `SMAppService` daemon for power modes, clamshell awake &amp; SMC charge limits | Optional | Explicit Login Items approval; `SecCode` verified, 120s idle exit |

---

## Architecture &amp; Contributing

```mermaid
flowchart TB
    App["Torus (AppKit / SwiftUI Cockpit / 8-Channel Settings / 3-Stage &amp; Sparkle 2 Updater)"]
    Core["TorusCore (Providers / Coordinator / Models / OmniWidgetRenderer)"]
    Proto["TorusPowerHelperProtocol (XPC v4 Contract / pmset Parser)"]
    Bridge["TorusHardwareBridge (C / Mach / IOKit / AppleSMC / IOHID / DDC-CI)"]
    Helper["TorusPowerHelper (Optional SMAppService Privileged Daemon)"]

    App --> Core
    App --> Proto
    App --> Bridge
    Core --> Bridge
    Core --> Proto
    Helper --> Proto
```

| Document | Description |
| :--- | :--- |
| [AGENTS.md](AGENTS.md) | Engineering guardrails, honesty policy, localization parity &amp; release gates |
| [docs/INSTALL_GUIDE.md](docs/INSTALL_GUIDE.md) | Step-by-step installation &amp; local self-signing guide |
| [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) | Module boundaries, on-demand scheduling &amp; two-layer rendering design |
| [docs/CONTEXT.md](docs/CONTEXT.md) | Architecture Decision Records (ADR-001 through ADR-006) |
| [docs/DATA_DRIVEN_ICON_SPEC.md](docs/DATA_DRIVEN_ICON_SPEC.md) | Primary icon geometry &amp; Brand Blue Dock tile spec |
| [docs/SPARKLE_AND_DISTRIBUTION.md](docs/SPARKLE_AND_DISTRIBUTION.md) | Universal 2 packaging, Sparkle 2.x gates &amp; Homebrew Cask workflow |
| [CONTRIBUTING.md](CONTRIBUTING.md) | Contribution workflow, style rules &amp; verification checklist |
| [SECURITY.md](SECURITY.md) | Vulnerability reporting &amp; plugin/hardware security boundaries |

- **5 Built-in Languages**: `en`, `zh-Hans`, `zh-Hant`, `ja`, and `ko`, enforced for 100% key parity by `PreferencesAndLocalizationTests.testLocalizationKeyParity` (alongside matching [English](README.md), [简体中文](README_ZH.md), [繁體中文](README_ZH_TW.md), [日本語](README_JA.md), and [한국어](README_KO.md) documentation suites).
- Pull requests and bug reports are welcome via [GitHub Issues](https://github.com/LunvexAI/Torus/issues).

---

## License, Legal &amp; Community

| Policy / Legal Document | Summary | Link |
| :--- | :--- | :--- |
| **Apache License 2.0** | Permissive open-source license with explicit patent grant, trademark non-grant, change notices, and `NOTICE` attribution | [LICENSE](LICENSE) · [NOTICE](NOTICE) |
| **Privacy Policy** | Zero telemetry, zero analytics, 100% on-device processing, explicit permission boundaries, and local data removal | [PRIVACY.md](PRIVACY.md) |
| **Terms of Use &amp; Hardware Disclaimer** | Apache 2.0 "AS IS" warranty disclaimer plus safety notices for AppleSMC, DDC/CI, Keep Awake, and community ad-hoc signing | [TERMS.md](TERMS.md) |
| **Security Policy** | Non-sandbox architecture security boundaries and private vulnerability reporting (`torus@lunvexai.com`) | [SECURITY.md](SECURITY.md) |
| **Code of Conduct** | Contributor Covenant v2.1 community participation standards | [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md) |
| **Changelog** | Bilingual release history (English &amp; Simplified Chinese) | [CHANGELOG.md](CHANGELOG.md) |

- **Trademark Notice**: Torus is an independent open-source project and is not affiliated with, endorsed by, or sponsored by Apple Inc. `macOS`, `Apple Silicon`, `AirPods`, and third-party brand names belong to their respective owners.
- **Contact**: `torus@lunvexai.com` · Website: [https://torus.lunvexai.com](https://torus.lunvexai.com)

---

## Acknowledgments

Thanks to the [LINUX DO](https://linux.do/) community for its support and open-source spirit.

---

<div align="center">
  Released under the <a href="LICENSE">Apache License 2.0</a> &nbsp;·&nbsp; Copyright &copy; 2026 LunvexAI / Torus contributors
</div>
