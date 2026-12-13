> **언어**: [English](../SPARKLE_AND_DISTRIBUTION.md) · [简体中文](../zh-Hans/SPARKLE_AND_DISTRIBUTION.md) · [繁體中文](../zh-Hant/SPARKLE_AND_DISTRIBUTION.md) · [日本語](../ja/SPARKLE_AND_DISTRIBUTION.md) · **한국어**

# Torus 배포, Sparkle 2.x 업데이트 및 권한 도우미 규격

**Universal 2 (`arm64` + `x86_64`)** 빌드, 서명/공증 게이트, Sparkle 2.x 이중 소스 업데이트, 선택형 권한 데몬 `TorusPowerHelper`, 그리고 Homebrew Cask 생성 절차를 정의합니다.

| 항목 | 규격 | 설명 |
| :--- | :--- | :--- |
| **아키텍처** | Universal 2 (`arm64` + `x86_64`) | 본체와 `TorusPowerHelper` 모두 이중 슬라이스 검증 |
| **최소 OS** | macOS 14.0 Sonoma 이상 | `Package.swift` / `Config/Info.plist` / Cask 통일 |
| **자동 업데이트** | Sparkle 2.x (키 게이트 제어) | 실제 `SUPublicEDKey`와 `SUFeedURL` 주입 시에만 활성화되며, 미주입 시 GitHub Releases 확인으로 안전 폴백 |
| **권한 도우미** | 선택형 LaunchDaemon (XPC v4) | `SecCode` 서명 검증 후 `pmset` 및 AppleSMC 충전 제한 실행 |
| **서명 경계** | `REQUIRE_SIGNING=0`은 순수 Ad-hoc | 정식 공증 배포판은 Developer ID 및 `notarytool` 자격 증명 필수([Cask/torus.rb](../../Cask/torus.rb)는 템플릿) |
