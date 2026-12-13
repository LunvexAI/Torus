> **Language**: **English** · [简体中文](zh-Hans/ARCHITECTURE.md) · [繁體中文](zh-Hant/ARCHITECTURE.md) · [日本語](ja/ARCHITECTURE.md) · [한국어](ko/ARCHITECTURE.md)

# Torus Engineering Tickets & Implementation Matrix (TICKETS.md)

> Honesty Baseline (`AGENTS.md` §4): Every ticket below documents its verified implementation status alongside real unit test suites and assertions in `Tests/`.

---

## Milestone M1: Foundation & Core Hardware Telemetry

- **OB-M1-01: SPM Multi-Target Structure & C Hardware Bridge — `[Done]`**
  - Targets split cleanly into `TorusHardwareBridge` (C), `TorusCore`, `Torus`, `TorusPowerHelperProtocol`, `TorusPowerHelper`, `TorusCoreTests`, and `Tests/TorusHardwareBridgeCTests/test_hardware_bridge.c`.
- **OB-M1-02: Swift 6 `OmniStateProvider` & `AsyncStream` Pipeline — `[Done]`**
  - Enforces `Sendable` isolation and monotonic generation checks (`HardwareAndCoreTests.testGenerationMismatchDiscardsStaleData`).
- **OB-M1-03: Darwin `sysctl` 64-Bit Network Throughput Sampler — `[Done]`**
  - `omni_read_net_counters64` eliminates 32-bit 4 GiB counter wrap (`HardwareAndCoreTests.testSysctl64BitNetworkCountersFilterRules`, `testThroughputCalculationBeyond4GiBBoundary`).
- **OB-M1-04: IOKit Power & CoreAudio HAL Providers — `[Done]`**
  - `IOPSNotificationCreateRunLoopSource` power notifications + CoreAudio device/volume probes (`HardwareAndCoreTests.testIOPSNotificationStateMapping`, `testScrollWheelVolumeThrottling`).
- **OB-M1-05: `OmniDemandCoordinator` & `OmniCoalescer` — `[Done]`**
  - `.idle` / `.backgroundTelemetry` / `.panelActive` state machine + 150ms event coalescing (`HardwareAndCoreTests.testTokenLifecycleTransitions`, `testCoalescerMergesBurstEventsIntoSingleEmission`).

---

## Milestone M2: Keep Awake, DDC/CI & Peripherals

- **OB-M2-01: `OmniAwakeProvider` & Low-Battery Failsafe — `[Done]`**
  - Lock-active / Display-on assertions, timers, and `5%–50%` auto-release threshold (`HardwareAndCoreTests.testBatteryFailsafeTrigger`, `testAwakeSetFailsafeThresholdPercentClampsAndTrips`).
- **OB-M2-02: `TorusPowerHelper` & `SMAppService` XPC v4 — `[Done]`**
  - See [CONTEXT.md](CONTEXT.md) ADR-005. End-to-end `SecCode`-verified XPC v4 supporting `pmset` power modes, AC clamshell keep-awake, and AppleSMC charge limit write-back (`TierThreeInfrastructureTests`, `TorusPowerHelper --self-test`).
- **OB-M2-03: Multi-Display DDC/CI & Read-Back Verification — `[Done]`**
  - Matches `IOAVService` by `VendorID / ProductID / SerialNumber`, verifies VCP `0x10`/`0x62` read-backs (`HardwareAndCoreTests.testDDCWriteCommitsOnlyAfterVerifiedReadback`, `testDDCDisplayIdentityMatchingRules`).
- **OB-M2-04: Bounded Subprocess Runner & Peripheral Aggregation — `[Done]`**
  - `OmniBoundedProcessRunner` enforces pipe draining and hard timeouts; parses AirPods L/R/Case triplets (`HardwareAndCoreTests.testAirPodsTripletParsingAndAlertCooldown`).

---

## Milestone M3: Dual-Layer Rendering & Slot Mapping

- **OB-M3-01: Template / Chromatic Dual-Layer Vector Renderer — `[Done]`**
  - Unified `120×120` geometry, 4-step volume dots, AirPods split outer arcs, `wifi.slash`, and low-alpha unknown RSSI feedback (`RenderingAndDockTests`).
- **OB-M3-02: `NSStatusItem` Container & Scroll-Wheel Guard — `[Done]`**
  - Configurable `1%–20%` scroll step and resource cleanup (`HardwareAndCoreTests.testScrollWheelStepUsesOneSixteenthByDefault`).
- **OB-M3-03: `OmniDockRenderKey` Debounced Dock Updates — `[Done]`**
  - Excludes high-frequency throughput/countdown/animation phase fields (`RenderingAndDockTests.testDockRenderKeyIncludesAllAppearanceFields`).
- **OB-M3-04: Slot Mapping, Section Ordering & Appearance — `[Done]`**
  - `OmniSlotMapping`, `OmniPopupSectionOrder`, `OmniAccentTheme`, `OmniSystemAppearance`, and backward-compatible `OmniPreferencesStore` (`PreferencesAndLocalizationTests`).

---

## Milestone M4: Cockpit Panel, Onboarding & Notifications

- **OB-M4-01: Borderless `OmniAnchoredPanel` — `[Done]`** (`RenderingAndDockTests.testScreenBoundaryClamping`)
- **OB-M4-02: 11-Module Bento Cockpit & Interactions — `[Done]`** (`OmniConsoleView`, `OmniBentoRowPacker`, `WiFiTests`)
- **OB-M4-03: Peripheral Low-Battery Notifications — `[Done]`** (`OmniLowBatteryAlertCoordinator`, `UNUserNotificationCenter`)
- **OB-M4-04: Native Settings Window & Onboarding Escape Hatch — `[Done]`** (`OmniSettingsWindowController`, `OmniOnboardingView`)
- **OB-M4-05: Symmetric Icon & Cockpit Visual Redesign — `[Done]`** (`OmniStatusIconGeometry`, `OmniDesignSystem`, `Config/AppIcon.icns`)

---

## Milestone M5: Hardening, Verification & Release Pipeline

- **OB-M5-01: Low-Wakeup Scheduling & Process Timeouts — `[Done]`**
- **OB-M5-02: Non-Sandboxed Entitlements & Universal 2 Build Scripts — `[Done]`**
- **OB-M5-03: Sparkle 2 Dual-Source Integration (Key-Gated) — `[Done]`** (See [SPARKLE_AND_DISTRIBUTION.md](SPARKLE_AND_DISTRIBUTION.md))
- **OB-M5-04: GitHub Actions CI & Release Gate — `[Done]`** (`../.github/workflows/release.yml`)

---

## Milestone M6: System Vitals, Multi-Capsules & 5-Language Parity

- **OB-M6-01: Rendering Clamps, Breathing Alpha & Wheel Inversion — `[Done]`**
- **OB-M6-02: Clipboard Privacy Filtering & SQLite Persistence — `[Done]`** (`ClipboardTests`)
- **OB-M6-03: System Vitals & Sensor Telemetry (`C + Core + UI`) — `[Done]`** (`test_hardware_bridge.c`, `VitalsAndPolishTests`)
- **OB-M6-04: Optional Multi-Capsule Strip & Layer Masking — `[Done]`** (`RenderingAndDockTests`)
- **OB-M6-05: Software Gamma Fallback & Carbon Global Hotkeys — `[Done]`** (`PreferencesAndLocalizationTests`)
- **OB-M6-06: 5-Language Key Parity, Vector AppIcon & Preflight — `[Done]`** (`PreferencesAndLocalizationTests.testLocalizationKeyParity`)

---

## Milestone M7: Extended Media, Clipboard Snippets, Capsule Ordering & SMC Charge Limits

- **OB-M7-01: 14-Slot Capsule Reordering, Hover Sync & Notch Guard — `[Done]`** (`RenderingAndDockTests.testMenuBarCapsuleOrderAndNotchOverflowGuard`)
- **OB-M7-02: Multi-Player & Web Media Now Playing Sync — `[Done]`** (`TierOneTwoRoadmapTests.testDesktopAndWebNowPlayingParsers`)
- **OB-M7-03: Persistent Clipboard Snippets & Manual OCR Re-Run — `[Done]`** (`ClipboardTests.testClipboardSnippetsCRUDAndSurvivesHistoryClear`)
- **OB-M7-04: AppleSMC Hardware Charge Limit Control & Scene Audio Sync — `[Done]`** (`TierThreeInfrastructureTests.testChargeLimitHysteresisAndTransferDiff`)
