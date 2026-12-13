> **언어**: [English](../../AGENTS.md) · [简体中文](../zh-Hans/AGENTS.md) · [繁體中文](../zh-Hant/AGENTS.md) · [日本語](../ja/AGENTS.md) · **한국어**

# AGENTS.md — Torus 엔지니어링 가드레일

> 본 문서는 Torus 저장소의 **엔지니어링 가드레일**을 정의합니다. 모든 기여자 및 자동화 에이전트는 작업 전 반드시 읽고 준수해야 합니다.

## 1. 프로젝트 개요
Torus는 **macOS 네이티브 메뉴 막대 통합 상태 및 하드웨어 제어 허브**입니다. 잠자기 방지, 배터리 및 전력 흐름, 64비트 실시간 네트워크 속도, VPN/프록시, 오디오 출력 및 재생 중 제어, 마이크 입력, 블루투스 주변기기, 입력 소스, 외장 모니터 DDC/CI(소프트웨어 Gamma 폴백 포함), SQLite 클립보드/OCR/화면 고정, 시스템 성능 및 센서 모니터링 등 **11개 모듈**을 확장 가능한 멀티 캡슐 아이콘과 콕핏 패널에 통합합니다.

## 2. 빌드 및 테스트 명령어
```bash
# 전체 로컬 검증 (C 하드웨어 브리지 테스트 + Swift 단위 테스트)
bash scripts/verify-local.sh

# 개별 빌드/테스트 (로컬 제한 샌드박스 환경에서는 --disable-sandbox 사용)
swift build --disable-sandbox
swift test  --disable-sandbox

# Universal 2 배포 바이너리 및 .dmg 생성
bash scripts/release.sh
```

## 3. 모듈 맵 (엄격한 단방향 의존성)
```text
TorusHardwareBridge       C/IOKit/Mach 하드웨어 브리지 (sysctl 64비트 / AppleSMC / IOHID / IOAccelerator / DDC-CI)
TorusPowerHelperProtocol  메인 앱과 권한 도우미 간 XPC 계약 (v4) 및 pmset 파서
TorusPowerHelper          선택형 SMAppService 권한 데몬 (고·저전력 모드, 클램셸 잠자기 방지, AppleSMC 충전 제한, SecCode 서명 검증, 120초 유휴 종료)
TorusCore                 도메인 레이어 (Providers / Coordinator / Models / Rendering)
Torus                     메인 앱 (App / UI / Services)
```
- 의존성은 `Torus -> TorusCore -> TorusHardwareBridge`(및 `TorusPowerHelperProtocol`)의 단방향만 허용되며 **역방향 의존성은 금지**됩니다.

## 4. 정직성 원칙 (최우선)
1. **허위 성공 금지**: DDC 쓰기, `pmset`, AppleSMC 충전 제한 쓰기는 반드시 실제 반환값과 리드백 검증 결과를 반환합니다.
2. **문서와 코드 일치**: 선언한 기능은 테스트 가능한 형태로 연결되어야 하며, `ARCHITECTURE.md` / `CONTEXT.md`는 항상 현재 구현과 일치해야 합니다([CONTEXT.md](CONTEXT.md)).

## 5. 5개 언어 현지화 및 금지 사항
- 하드코딩된 UI 문자열을 금지하며, 모든 키는 `{zh-Hans,zh-Hant,en,ja,ko}.lproj/Localizable.strings` 및 `InfoPlist.strings`에 동일하게 유지해야 합니다(`PreferencesAndLocalizationTests.testLocalizationKeyParity` 검증).
- 사용자 노출 문자열과 디버그 로그에 emoji 삽입을 금지합니다.
- [Config/Torus.entitlements](../../Config/Torus.entitlements)는 `app-sandbox = false`로 설정된 비-샌드박스 직접 배포 앱이며, macOS TCC 권한 프롬프트 우회를 금지합니다.
- `REQUIRE_SIGNING=0` 빌드는 순수 Ad-hoc 산출물이며 Apple 공증 빌드로 표기할 수 없습니다.
