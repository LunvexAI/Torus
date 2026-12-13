> **Language**: **English** · [简体中文](zh-Hans/CONTEXT.md) · [繁體中文](zh-Hant/CONTEXT.md) · [日本語](ja/CONTEXT.md) · [한국어](ko/CONTEXT.md)

# Torus Domain Glossary & Architecture Decision Records (CONTEXT.md)

* **Baseline Version**: v1.0.0 Release Baseline
* **Namespace**: `Omni*` (strict separation from third-party symbols)
* **Purpose**: Domain model vocabulary and Architectural Decision Records (ADRs) for contributors and automated agents.

---

## 1. Domain Model Glossary

* **`OmniSceneState`**
  * Immutable pure-value aggregate snapshot (`Sendable`, `Hashable`, `Equatable`) representing battery percentage, power wattage, network throughput, active audio device & volume, keep-awake state, Bluetooth peripherals, display DDC topology, vitals, and appearance preferences—serving as the single source of truth for all rendering.
* **`OmniSlotMapping`**
  * Declarative mapping assigning hardware metrics onto the three primary icon slots: `Slot 1 (Outer Ring)`, `Slot 2 (Center Focal)`, and `Slot 3 (Base Indicator)`.
* **`OmniStateProvider`**
  * Protocol-oriented telemetry abstraction pushing strongly typed `AsyncStream<StatePayload>` streams with `start()`/`stop()` lifecycle and generation-counter protection against stale updates.
* **`OmniDemandCoordinator` & `OmniDemandToken`**
  * Reference-counted demand coordinator keeping hardware polling suspended (`.idle` Zero-Polling Invariant) unless visible panels, capsules, or live-speed slots explicitly hold active tokens.
* **`OmniAnchoredPanel`**
  * Custom borderless, non-activating `NSPanel` anchored directly beneath the `NSStatusItem` via exact screen coordinate conversion—eliminating `NSPopover` arrow artifacts, focus stealing, and animation stutter.
* **`OmniDockRenderKey`**
  * Discrete cache key stripping high-frequency animation fields (`bytesInPerSec`, `awakeRemainingSeconds`, `chargingAnimationPhase`) to prevent redundant WindowServer Dock tile redraws.
* **Template / Chromatic Dual-Layer Separation**
  * Separates status bar artwork into `Layer 0 (Template Base, isTemplate = true)` for automatic wallpaper/Dark Mode adaptation and `Layer 1 (Chromatic Overlay)` for semantic status colors (charging green, low battery red, keep-awake amber, Bluetooth blue).

---

## 2. Architectural Decision Records (ADRs)

### ADR-001: Replace `NSPopover` with Custom `OmniAnchoredPanel` (`NSPanel`)
* **Status**: Approved (2026-11-01)
* **Context**: System `NSPopover` forces a triangular arrow bezel that clashes with Liquid Glass surfaces, suffers focus/clipping glitches across Spaces and fullscreen apps, and introduces >120ms close/open lag.
* **Decision**: Implement `OmniAnchoredPanel : NSPanel` (`[.borderless, .nonactivatingPanel]`), anchored via `window.convertToScreen` with local/global click-outside monitors at `.popUpMenu` level.
* **Outcome**: Eliminates arrow artifacts, reduces panel presentation latency below 35ms, and remains stable over fullscreen Spaces.

### ADR-002: Darwin Kernel `sysctl NET_RT_IFLIST2` 64-Bit Counters Instead of `getifaddrs`
* **Status**: Approved (2026-11-01)
* **Context**: `getifaddrs`'s `struct if_data` stores `ifi_ibytes`/`ifi_obytes` as 32-bit `u_int32_t`, wrapping at 4 GiB and causing false negative/spike throughput calculations on modern gigabit/Thunderbolt links.
* **Decision**: Query `[CTL_NET, PF_ROUTE, 0, 0, NET_RT_IFLIST2, 0]` via C `sysctl`, reading native 64-bit `u_int64_t` counters from `struct if_data64` while filtering `IFF_LOOPBACK` and inactive interfaces.
* **Outcome**: Completely eliminates 4 GiB counter wrap with zero external shell processes and <0.1ms per sample.

### ADR-003: Dual-Layer Template & Chromatic Rendering Pipeline
* **Status**: Approved (2026-11-01)
* **Context**: Pure `isTemplate = true` images wipe out semantic colors (alerts, charging, awake amber), while pure `isTemplate = false` images fail to invert cleanly across light/dark wallpapers.
* **Decision**: Composite a monochrome Template base layer with an optional Chromatic overlay driven by explicit `CGColor` and `effectiveAppearance`.
* **Outcome**: Native macOS menu bar vibrancy paired with crisp semantic highlights when hardware states are active.

### ADR-004: Demand-Driven Sampling & Zero-Polling Invariant
* **Status**: Approved (2026-11-01)
* **Context**: Continuous background polling of IOKit, Bluetooth, and DDC I2C drains Apple Silicon battery efficiency and triggers excessive timer wakeups.
* **Decision**: Enforce `.idle` (event-driven IOKit/CoreAudio/Display notifications only) vs. `.backgroundTelemetry` vs. `.panelActive` via `OmniDemandCoordinator`, dropping to `.idle` automatically on screen sleep.
* **Outcome**: Cuts idle timer wakeups from ~25/sec to <=2/sec and keeps idle CPU utilization <=0.05%.

### ADR-005: Privileged `TorusPowerHelper` & `SMAppService` XPC v4 Architecture
* **Status**: Implemented v4 (2026-12-06; originally superseded earlier stub in 2026-11-02 before full implementation)
* **Context**: Switching Low/High Power Mode (`pmset`), AC clamshell keep-awake, and writing AppleSMC charge-limit keys (`CH0B`/`CH0C`/`BCLM`) require root/privileged interfaces unavailable to the unprivileged main process.
* **Decision & Real Implementation**: Register optional `TorusPowerHelper` via `SMAppService.daemon(plistName: "com.torus.powerhelper.plist")` (120s idle exit). `XPCListenerDelegate` validates client signatures via `SecCodeCopyGuestWithAttributes` + `SecCodeCopySigningInformation` (matching Team ID and `com.torus.app`).
  * `pmset` power modes and clamshell awake verify results against `pmset -g` read-backs and automatically disable AC clamshell awake when unplugged (`OmniClamshellSafetyPolicy`).
  * AppleSMC charge limits write via `TorusHardwareBridge` with mandatory read-back verification, 2% hysteresis (`OmniChargeLimitPolicy`), temporary 100% override, and automatic charge restoration on disable or quit. Unsupported hosts fail honestly without faking success.

### ADR-006: Free Capsule Reordering, Notch Guard, Multi-Source Now Playing & Snippets
* **Status**: Accepted & Implemented (2026-12-06)
* **Decisions**:
  1. `OmniMenuBarCapsuleOrder` tracks all 14 menu bar slots including `.primary`; `OmniNotchOverflowGuard` uses `NSScreen.auxiliaryTopRightArea` to gracefully collapse trailing optional capsules while preserving `.primary`. Enabling a capsule enables its hover preview toggle by default while allowing independent disablement.
  2. `OmniNowPlayingProvider` unifies Music/Spotify AppleScript, desktop window parsers (`OmniDesktopPlayerTitleParser`), and active browser media tab detection (`OmniWebMediaTabParser` for Chrome/Arc/Edge/Brave/Safari) without cold-launching closed apps.
  3. `OmniClipboardSQLiteStore` maintains a separate `clipboard_snippets` table (never wiped when clearing history) alongside manual `forceReRunOCR` support.
