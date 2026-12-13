> **언어**: [English](../ARCHITECTURE.md) · [简体中文](../zh-Hans/ARCHITECTURE.md) · [繁體中文](../zh-Hant/ARCHITECTURE.md) · [日本語](../ja/ARCHITECTURE.md) · **한국어**

# Torus 시스템 아키텍처 설계 (ARCHITECTURE.md)

> **현재 코드베이스의 단일 진실 공급원 (Single Source of Truth)**. 설계 의사결정 이력은 [CONTEXT.md](CONTEXT.md)를 참고하세요.

---

## 1. 모듈 경계 (엄격한 단방향 의존)

```text
Torus (AppKit / SwiftUI 콕핏 · 8-채널 설정 · 클립보드 패널 · Sparkle 2 · AppIntents)
  └──> TorusCore (Swift 6 Strict Concurrency: Providers, OmniDemandCoordinator, Models, OmniWidgetRenderer)
         └──> TorusHardwareBridge (C / Mach / IOKit / AppleSMC / IOHID / DDC-CI) & TorusPowerHelperProtocol / TorusPowerHelper (XPC v4)
```

---

## 2. 데이터 흐름

```mermaid
flowchart LR
    HW["하드웨어 & OS API\n(Mach / IOKit / AppleSMC / IOHID / sysctl / CoreAudio / IOAVService / CGDisplay)"]
    C["TorusHardwareBridge (C)"]
    P["TorusCore Providers & Gates"]
    D["OmniDemandCoordinator + OmniCoalescer (150ms)\n(.idle / .backgroundTelemetry / .panelActive)"]
    S["MainActor Scene State (OmniSceneState)"]
    R["OmniWidgetRenderer (Dual-Layer NSImage / Dock Tile)"]
    UI["NSStatusItem (1-14 슬롯) + OmniAnchoredPanel + 8-채널 설정"]

    HW --> C --> P
    HW --> P
    P --> D --> S
    S --> R --> UI
    UI -- 사용자 입력 / DDC 리드백 & Gamma 폴백 --> P
```

---

## 3. 이벤트 기반 제로 폴링, DDC/CI & Liquid Glass

- **Swift 6 동시성 및 I/O 격리**: 차단형 시스템 호출(`ps`, `system_profiler`, `pmset`, CoreAudio)은 `OmniHardwareIOGate` 직렬 큐 + 타임아웃 보호 및 `OmniBoundedProcessRunner`를 통해 백그라운드에서만 수행합니다.
- **수요 기반 스케줄링 (ADR-004)**: `OmniDemandCoordinator`가 `.idle` / `.backgroundTelemetry` / `.panelActive` 상태를 전환하며, 디스플레이 잠자기 시(`screensDidSleepNotification`) 모든 타이머와 플러그인 폴링을 즉시 중단합니다.
- **다중 모니터 DDC/CI 및 소프트웨어 Gamma**: `VendorNumber` / `ModelNumber` / `SerialNumber`로 외장 모니터를 식별해 VCP `0x10`/`0x62` 리드백을 검증하며, 미지원 모니터에서는 소프트웨어 Gamma 디밍(최소 `0.25`) 후 종료 시 ColorSync 커브를 복원합니다.
- **macOS 26 Liquid Glass 계층**: 제어 및 내비게이션 레이어는 `NSGlassEffectView` / `GlassEffectContainer`와 유휴 GPU 부하 0의 슬라이딩 렌즈를 사용하고, 콘텐츠 카드는 가독성 높은 중립 표면을 유지합니다.
- **비-샌드박스 & 5개 언어 검증**: [Config/Torus.entitlements](../../Config/Torus.entitlements)에 `app-sandbox = false`와 `automation.apple-events = true`를 설정하고 `testLocalizationKeyParity`로 5개 언어 일관성을 검증합니다.
