> **Language**: **English** · [简体中文](zh-Hans/ARCHITECTURE.md) · [繁體中文](zh-Hant/ARCHITECTURE.md) · [日本語](ja/ARCHITECTURE.md) · [한국어](ko/ARCHITECTURE.md)

# Torus Architecture & Deep Module Design (ARCHITECTURE.md)

> Document Role: **Single Source of Truth for the current codebase**. Historical architectural decisions and reversed proposals are recorded in [CONTEXT.md](CONTEXT.md).

---

## 1. Module Boundaries & SwiftPM Layout

Torus enforces a **strict unidirectional layered SwiftPM architecture** (reverse dependencies are forbidden):

```text
+-------------------------------------------------------------------+
|  Torus (Executable)                                               |
|  - App/       main.swift, OmniAppDelegate{,+Callbacks,            |
|               +AppearanceCallbacks,+HardwareSync}                 |
|  - UI/        OmniStatusItemController (1~14 unified strip slots: |
|               primary + vitals + focusMic + clipboard + CPU/GPU/  |
|               RAM/NET/TEMP/FPS/SSD/PWR + NowPlaying + JSON plugin)|
|               OmniAnchoredPanel, OmniConsoleView{,+Cards,           |
|               +CommandPalette,+Drilldowns},                       |
|               OmniClipboardFloatingPanel / SlideoutPreview (+OCR),|
|               OmniConsoleViewModel, OmniSettingsWindowController, |
|               OmniSettingsNavigationCatalog (8-channel sidebar),  |
|               OmniSettingsView+{IconsPane,BatteryAndHardwarePanes,|
|               MonitorsAndGeneralPanes,AdvancedProPane},           |
|               OmniIconDesignerView, OmniOnboardingView,           |
|               OmniDesignSystem (Liquid Glass + transient lenses)  |
|  - Services/  OmniUpdaterController (Sparkle 2 dual-source +      |
|               fullscreen defer), OmniAppIntents (macOS 14+ Siri)  |
+----------------------------------+--------------------------------+
                                   | Unidirectional only
                                   v
+-------------------------------------------------------------------+
|  TorusCore (Library, Swift 6 Strict Concurrency)                  |
|  - Protocols/   OmniStateProvider                                 |
|  - Coordinator/ OmniDemandCoordinator (with sleep gating),        |
|                 OmniCoalescer, OmniHardwareIOGate, OmniStore      |
|  - Providers/   OmniBatteryProvider (+IOPSNotificationRunLoop),   |
|                 OmniSystemVitalsProvider (+tiered polling + 5m    |
|                 cache + 1m CPU/GPU energy window + memory level), |
|                 OmniClipboardProvider (+SQLiteStore + Search),    |
|                 OmniLocalIconPluginLoader (+5 built-in read-only  |
|                 JSON templates + 64KB sandbox),                   |
|                 OmniAppleIntelligenceService (FoundationModels),  |
|                 OmniGlobalHotKeyManager (Carbon RegisterEvent),   |
|                 OmniAwakeProvider, OmniDDCController (+BetterDisplay|
|                 coordination + Software Gamma Fallback),          |
|                 OmniPrivilegedHelperManager (SMAppService XPC v4),|
|                 OmniNetworkProvider, OmniAudioProvider,           |
|                 OmniPeripheralProvider (+pmset split charging),   |
|                 OmniWiFi{ScanWorker,KnownNetwork,Location,Path},  |
|                 OmniSystemHardwareBridge{+Audio,+Bluetooth,       |
|                 +InputSource,+NetworkVPN,+WiFi}                   |
|  - Models/      OmniSceneState (+OmniPrimaryIconStyle/DockKey),   |
|                 OmniCommandPaletteEngine (+⌘K index & fallback),  |
|                 OmniAutomationRules (+zero-polling edge rules),   |
|                 OmniDeskProfiles (+multi-display topology match), |
|                 OmniApplicationEnergyWindow,                      |
|                 OmniFullScreenActivityDetector,                   |
|                 OmniBentoLayout (presets & notch width guard),    |
|                 OmniIconColorPalette (+pluggedIn/AirPods hex),    |
|                 OmniSystemVitalsModels, OmniClipboardModels,      |
|                 OmniControlModels, OmniReleaseChecker             |
|  - Rendering/   OmniWidgetRenderer{,+Dock,+Capsules,+Primary}     |
+----------------------------------+--------------------------------+
                                   | Unidirectional only
                                   v
+-------------------------------------------------------------------+
|  TorusHardwareBridge (C Target) & TorusPowerHelper{Protocol}      |
|  - C Bridge:  OmniHardwareBridge.c / _DDC.c / _Vitals.c           |
|               (sysctl 64-bit / kern.memorystatus_level / Mach /   |
|               AppleSMC w/ M3-M5 keys & >=0.05W backlight filter / |
|               IOHID / IOAccelerator / AVService DDC-CI)           |
|  - Optional Daemon: SMAppService.daemon (pmset Low/High Power,    |
|               clamshell awake, AppleSMC charge limits, SecCode)   |
+-------------------------------------------------------------------+
```

> Note: Following the reversal and clean re-architecture of ADR-005, Torus ships `TorusPowerHelper` (XPC v4 with `SecCode` validation, `pmset` verification, and AppleSMC charge limit read-back), Sparkle 2 (`>= 2.6.0`) dual-source update support, `⌘K` Command Palette, edge-triggered desk rules, multi-display desk profiles, on-device `FoundationModels`, and macOS 14+ `AppIntents`.

---

## 2. Core Data Flow & System Topology

```mermaid
flowchart LR
    HW["Hardware & OS APIs\n(Mach host_processor_info / host_statistics64 /\nIOKit Power, IOAccelerator & IOBlockStorage /\nAppleSMC & IOHID / sysctl / CoreAudio / IOAVService / CGDisplay)"]
    C["TorusHardwareBridge (C)"]
    P["TorusCore Providers & Gates\n(OmniBatteryProvider / OmniSystemVitalsProvider /\nOmniDDCController / OmniNetworkProvider / Carbon HotKey)"]
    D["OmniDemandCoordinator + OmniCoalescer (150ms)\n(.idle / .backgroundTelemetry / .panelActive)"]
    S["MainActor Scene State\nOmniAppDelegate.currentScene (OmniSceneState)"]
    R["OmniWidgetRenderer\nPrimary Strip + Secondary Capsules Dual-Layer NSImage / Dock Tile"]
    UI["NSStatusItem (1-14 slots) + OmniAnchoredPanel\n+ SwiftUI 11-Module Cockpit & 8-Channel Settings"]

    HW --> C --> P
    HW --> P
    P --> D --> S
    S --> R --> UI
    UI -- User actions / DDC read-back & Gamma fallback --> P
```

---

## 3. Swift 6 Strict Concurrency, Event-Driven Monitoring & Isolation

### 3.1 `@MainActor` vs. Background Actors & I/O Gate
- **UI Domain (`@MainActor`)**: `OmniAppDelegate`, `OmniConsoleViewModel`, `OmniAnchoredPanel`, `OmniStatusItemController`, `OmniPowerSourceRunLoopMonitor`, `OmniDisplayReconfigurationObserver`, and `OmniSystemAppearance.apply`. The main thread never runs blocking subprocesses (`ps`, `system_profiler`, `networksetup`, `pmset`) or slow CoreAudio/network scans synchronously.
- **State Providers (`actor`)**: Telemetry and persistence actors (`OmniAwakeProvider`, `OmniBatteryProvider`, `OmniNetworkProvider`, `OmniDDCController`, `OmniDemandCoordinator`, `OmniCoalescer`, `OmniHardwareIOGate`, `OmniPreferencesStore`) adhere to Swift 6 `Sendable` isolation and use monotonically increasing `generation` counters via `OmniStreamBroadcaster` to discard stale frames.
- **Serial Queue + Timeout Gate**: `OmniHardwareIOGate` dispatches synchronous C/IOKit/CoreAudio/network probes onto dedicated serial queues with bounded timeouts (isolating wedged driver handles if any call stalls). External CLI commands run through `OmniBoundedProcessRunner` (dedicated pipe drain + `DispatchSemaphore` forced `terminate()`).

### 3.2 Event-Driven Listeners & 150ms Coalescing (`OmniCoalescer`)
- **Power Source Events**: `OmniPowerSourceRunLoopMonitor` attaches IOKit's `IOPSNotificationCreateRunLoopSource` so AC attach/detach, charging changes, remaining time, and battery steps trigger immediate updates without timers.
- **Display Hot-Plug Events**: `OmniDisplayReconfigurationObserver` hooks `CGDisplayRegisterReconfigurationCallback`, ignores `.beginConfigurationFlag`, coalesces topology bursts over 150ms (`displayChangeCoalescer`), clears stale handles, and re-probes external monitors.
- **Network & Audio Burst Folding**: `OmniWiFiPathMonitor` (`NWPathMonitor`) and `CoreAudio` property listeners coalesce rapid change storms into a single upstream emission.

---

## 4. Multi-Display DDC/CI Control & Honesty Loop

1. **Exact Identity Matching**: `OmniHardwareBridge_DDC.c` inspects `VendorNumber`, `ModelNumber`, and `SerialNumber` for each external `CGDirectDisplayID`, enters `omni_copy_matching_av_service`, explicitly skips `"Embedded"` panels, and compares hardware attributes in `DisplayAttributes.ProductAttributes` (falling back to `IODisplayConnect` when needed). Only when a single external display is connected does a unique fallback match apply; in multi-monitor setups, unmatched targets fail cleanly rather than altering a neighbor monitor.
2. **Product Name, VCP `0x10` / `0x62` Verification & Software Gamma Fallback**: After writing brightness (`VCP 0x10`) or speaker volume (`VCP 0x62`), `OmniDDCController` checks the return code and reads back the actual hardware value after settlement. OSD clamping (`.clampedByDisplay`) or unresponsive links (`.unverified` / `.failed`) are reported honestly. For monitors without hardware DDC support, optional **Software Gamma Dimming** (`CGSetDisplayTransferByFormula`, safe floor `0.25`, marked `isSoftwareDimming`) automatically restores ColorSync curves (`CGDisplayRestoreColorSyncSettings()`) on unplug or app exit.

---

## 5. Demand-Driven Zero-Polling Architecture (`OmniDemandCoordinator` · ADR-004)

`OmniDemandCoordinator` manages three global demand tiers alongside vitals and clipboard gating:
- **`.idle` (Default)**: Stops high-frequency network throughput timers, Wi-Fi list scans, and AppleSMC polling. Relies on IOKit, CoreAudio, NSWorkspace, CGDisplay, and strict `.capsLock` modifier events.
- **`.backgroundTelemetry`**: Activated only when the primary center slot or fallback slot uses `.liveDownloadThroughput` or when `showsNetworkCapsule == true`, sampling 64-bit `sysctl` counters at 1.0s.
- **`.panelActive`**: Acquires a token while `OmniAnchoredPanel` is open to refresh AppleSMC power flow, top energy processes, and peripheral/Wi-Fi scans, releasing immediately on panel close.
- **Display Sleep Zero-Wake & 5-Minute Cache**: `NSWorkspace.screensDidSleepNotification` drops demand to `.idle`, stops `OmniSystemVitalsProvider` timers, and pauses local plugin 3s file checks; wake triggers an immediate single refresh. `OmniSystemVitalsProvider.cachedRecentSnapshot(maxAge: 300)` pre-populates the panel on open to eliminate blank flash.
- **Tiered Telemetry & Clipboard Gating**: `OmniHardwareRefreshSchedule` separates high-frequency (1–10s) and low-frequency (2–30s) probes for CPU (`host_processor_info`), continuous memory pressure (`kern.memorystatus_level`), AppleSMC + 64-entry deduplicated `IOHIDEventSystemClient` thermals/fans, disk I/O (`statfs` + `IOBlockStorageDriver`), and Apple Silicon DCP FPS (`libIOReport.dylib`), while `OmniApplicationEnergyWindow` tracks 1-minute `CPU + 0.6*GPU` app energy rankings. `OmniClipboardMonitor` polls `changeCount` only when clipboard features or hotkeys are enabled.

---

## 6. Multi-Capsule Strip, Liquid Glass System & Independent Appearance

- **14 Freely Ordered Slots & Modular Renderer**: `OmniStatusItemController` renders up to 14 slots (13 optional capsules—`clipboard`, `cpu`, `gpu`, `memory`, `network`, `temperature`, `fps`, `disk`, `power`, `focusMic`, `vitals`, `nowPlaying`, `plugin`—plus `.primary`) inside a single `NSStatusItem` with drag-and-drop ordering, notch overflow collapse (`OmniNotchOverflowGuard`), `16–26pt` menu bar sizing, and `128px` Dock tile rendering via `OmniWidgetRenderer` / `+Dock` / `+Capsules` / `+PrimaryStyles`.
- **Fullscreen Deferral, Native 3-Stage Updater, Web Media & Read-Only Plugins**: `OmniUpdaterController` defers automatic update checks/restarts during fullscreen apps via `OmniFullScreenActivityDetector` and includes a 3-stage `download -> SHA-256 verify -> install & relaunch` sheet alongside Sparkle 2. `OmniNowPlayingProvider` detects desktop players and active Chrome/Arc/Edge/Brave/Safari media tabs without cold-launching closed apps. `OmniLocalIconPluginLoader` enforces strict read-only `64 KB` JSON loading without symlinks or subprocesses.
- **macOS 26 Liquid Glass Layering & Backward Compatibility**: Strictly separates navigation/control surfaces (`NSGlassEffectView` / `GlassEffectContainer` / `.glassEffect` / `.glassEffectID` on macOS 26+) from content cards (`OmniGlassCard` neutral ceramic/graphite surfaces) with concentric corner radii (`panelCornerRadius = 22`, `cardCornerRadius = 14`, `compactCornerRadius = 8`) and seamless fallback on macOS 14–15, Reduce Transparency, or High-Contrast Solid mode.
- **Bento Cockpit, Route-Adaptive Sizing, Snippets & 8-Channel Settings**: Supports 3 panel presets (`472×640` Compact, `500×840` Panoramic, `660×780` Wide Dual) plus drilldown-adaptive sizing, 8 visual themes, 5 accents (default `.cobalt` Avionics Cobalt), continuous `0%–100%` Liquid Glass intensity, standalone SQLite WAL + Vision OCR + Screen Pin clipboard floating panel, and searchable (`⌘F`) 8-channel Settings window.
- **Dock Cache (`OmniDockRenderKey`) & Independent Appearance**: Buckets battery, volume, Wi-Fi, AirPods, DDC brightness, CPU load, and appearance fields while excluding high-frequency animation fields (`bytesInPerSec`, `awakeRemainingSeconds`, `chargingAnimationPhase`).

---

## 7. Persistence, Hotkeys, Localization & Security Boundaries

- **JSON Preferences & Backup**: `OmniPreferencesStore` atomically persists slot mappings, thresholds, locale, `accentTheme` (default `.cobalt`), `panelSizePreset` (default `.panoramic`), `popupSectionOrder`, capsules, clipboard rules, and 6 Carbon global hotkeys, supporting backward-compatible import with diff preview and undo.
- **Global Hotkeys**: `OmniGlobalHotKeyManager` wraps Carbon `RegisterEventHotKey` (requiring no Accessibility permission) and surfaces honest registration conflict alerts when a shortcut is already taken.
- **Clipboard Privacy**: Filters `org.nspasteboard.ConcealedType`, `TransientType`, `AutoGeneratedType`, major password managers, and user-defined ignore rules.
- **5 Locales, Automation & Distribution**: Enforces full key parity across `en`, `zh-Hans`, `zh-Hant`, `ja`, and `ko`; edge-triggered rules (`OmniAutomationEvaluator`) and `OmniDeskProfileMatcher` never poll; `OmniAppleIntelligenceService` runs strictly offline on eligible macOS 26+ devices; `../Config/Torus.entitlements` configures non-sandboxed direct distribution (`app-sandbox = false`, `automation.apple-events = true`) with verified `SecCode` XPC v4 enforcement in `TorusPowerHelper`.
