> **언어**: [English](../CONTEXT.md) · [简体中文](../zh-Hans/CONTEXT.md) · [繁體中文](../zh-Hant/CONTEXT.md) · [日本語](../ja/CONTEXT.md) · **한국어**

# Torus 도메인 용어집 및 아키텍처 결정 기록 (CONTEXT.md)

* **기준 버전**: v1.0.0 Release Baseline
* **네임스페이스**: `Omni*`

---

## 1. 핵심 도메인 모델

* **`OmniSceneState`**: 배터리, 소비전력, 네트워크 속도, 오디오, 잠자기 방지, 블루투스, DDC 토폴로지, 시스템 센서 및 테마 설정을 담는 불변 `Sendable` 스냅샷.
* **`OmniSlotMapping`**: `Slot 1 (외곽 링)` / `Slot 2 (중앙 심볼)` / `Slot 3 (하단 표시)` 선언적 매핑 모델.
* **`OmniDemandCoordinator` & `OmniDemandToken`**: 참조 카운팅 토큰으로 유휴·잠자기 상태 제로 폴링을 강제.
* **`OmniAnchoredPanel`**: 화살표 베젤이 없는 자체 비활성 `NSPanel`(35ms 미만 응답, 전체 화면 공간에서도 안정).
* **`OmniDockRenderKey`**: 초 단위 고빈도 애니메이션 필드를 제외해 WindowServer 재렌더링을 방지하는 캐시 키.

---

## 2. 아키텍처 결정 기록 (ADRs)

* **ADR-001**: 시스템 `NSPopover`를 자체 `OmniAnchoredPanel`로 대체해 화살표 왜곡과 전체 화면 겹침 오류 제거.
* **ADR-002**: `getifaddrs`(32비트 4 GiB 오버플로) 대신 Darwin `sysctl NET_RT_IFLIST2`(`struct if_data64` 64비트 카운터) 채택.
* **ADR-003**: `Template Base`와 `Chromatic Overlay` 2레이어 분리로 배경 반전 적응과 시맨틱 상태 컬러 동시 지원.
* **ADR-004**: 화면 꺼짐 시 폴링 완전 중단으로 대기 CPU 점유율 <= 0.05%, 타이머 기상 <= 2회/초 달성.
* **ADR-005 (XPC v4 구현 완료)**: 선택형 `TorusPowerHelper`(`SMAppService.daemon`, 120초 유휴 종료)에서 `SecCode` 서명 검증 후 `pmset` 전력 모드·AC 클램셸 잠자기 방지·AppleSMC 충전 제한(리드백 검증 포함) 수행.
* **ADR-006 (구현 완료)**: 14개 슬롯 자유 정렬 및 노치 보호(`OmniNotchOverflowGuard`), 데스크톱·웹 브라우저 재생 중 동기화, `clipboard_snippets` 영구 저장 및 수동 Vision OCR 재인식 지원.
