> **언어**: [English](../DATA_DRIVEN_ICON_SPEC.md) · [简体中文](../zh-Hans/DATA_DRIVEN_ICON_SPEC.md) · [繁體中文](../zh-Hant/DATA_DRIVEN_ICON_SPEC.md) · [日本語](../ja/DATA_DRIVEN_ICON_SPEC.md) · **한국어**

# Torus 데이터 기반 아이콘 설계 명세

[OmniWidgetRenderer.swift](../../Sources/TorusCore/Rendering/OmniWidgetRenderer.swift)와 `OmniWidgetRenderer+PrimaryStyles.swift`에 구현된 `120×120` 논리 좌표계, 2레이어 파이프라인, 3종 대칭 기본 아이콘 및 Dock 캐시 규격을 정의합니다.

---

## 1. 이중 레이어 렌더링 파이프라인

- **하단 (`Template Layer`, `isTemplate = true`)**: 메뉴 막대 밝기와 배경에 따라 자동 반전되는 단색 트랙, 하단 4개 도트, 중앙 심볼 레이어.
- **상단 (`Chromatic Layer`, `isTemplate = false`)**: 잠자기 방지 앰버(`#FF9F0A`), 저배터리 레드(`#FF453A`), 저전력 옐로(`#FFD60A`), 충전 그린(`#30D158`), 상단 충전 번개, 블루투스 블루(`#0A84FF`)를 선택적으로 합성합니다.

---

## 2. 3종 대칭 기본 아이콘 스타일

모든 요소는 `(60, 60)` 중심의 `120×120` 캔버스에 렌더링됩니다(메뉴 막대 `16~26pt`, Dock `128px`):
1. **`prismCapsule` — Open Squircle (1:1, 기본값)**: 좌우 대칭 5-세그먼트 둥근 사각 브래킷(`left=9, right=111, top=12, bottom=108, r=14.5, halfGap=28`)과 상단 충전 번개/플러그 및 하단 4개 볼륨 도트.
2. **`splitTorus` — Split Torus**: 좌우 대칭 분리 아크(`r=48`) 및 중앙 피벗 도트.
3. **`classicRing` — Classic 3-in-1 Ring**: `145°..395°` 시계 방향 외곽 링(`r=50.5`)과 `[118.5°, 99.5°, 80.5°, 61.5°]` 하단 4개 볼륨 도트.

---

## 3. Dock 타일 및 13개 선택형 캡슐

- Dock 타일은 **Brand Blue (`.brand`) / 시스템 (`.system`) / 다크 (`.dark`) / 라이트 (`.light`)** 4종 배경을 지원하며 고빈도 애니메이션 필드를 캐시 키에서 제외합니다.
- `nowPlaying`, `clipboard`, `cpu`, `gpu`, `memory`, `network`, `temperature`, `fps`, `disk`, `power`, `focusMic`, `vitals`, `plugin` 13개 캡슐 모두 동일한 좌표계와 2레이어 파이프라인을 공유합니다.
