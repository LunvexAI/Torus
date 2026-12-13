> **언어**: [English](../../TERMS.md) · [简体中文](../zh-Hans/TERMS.md) · [繁體中文](../zh-Hant/TERMS.md) · [日本語](../ja/TERMS.md) · **한국어**

# 이용 약관 및 하드웨어 면책 조항 (Terms of Use)

시행일: 2026년 12월 13일

**Torus**를 다운로드·빌드·설치·사용하거나 `https://torus.lunvexai.com`에 방문함으로써 사용자는 [Apache License 2.0](../../LICENSE) 외에 아래 조건에 동의하게 됩니다.

## 1. 오픈소스 라이선스 및 "있는 그대로" 면책
본 소프트웨어는 **Apache License, Version 2.0**([LICENSE](../../LICENSE))에 따라 배포되며([NOTICE](../../NOTICE) 고지 유지, 수정 내역 명시, 특허 라이선스 및 상표권 비부여 조항 적용), **"있는 그대로(AS IS)" 어떠한 명시적·묵시적 보증 없이 제공**됩니다.

## 2. 저수준 하드웨어 제어 안내
- **AppleSMC 충전 제한 (`TorusPowerHelper`)**: SMC 키(`CH0B` / `CH0C` / `BCLM`) 쓰기는 배터리 충전 동작을 변경합니다. 히스테리시스 보호, 종료 시 복원 및 리드백 검증이 적용되어 있으나 사용 여부는 사용자 본인의 판단과 책임에 따릅니다.
- **잠자기 방지 및 클램셸 모드**: 전원 연결 상태에서 클램셸 잠자기 방지를 켠 채 밀폐된 가방 등에 보관하면 발열이 발생할 수 있습니다.
- **외장 모니터 DDC/CI**: 일부 허브·케이블·모니터 펌웨어는 DDC/CI를 지원하지 않을 수 있으며, 필요 시 소프트웨어 Gamma 디밍을 사용하세요.
- **로컬 JSON 플러그인**: Torus는 최대 `64 KB`의 JSON을 읽기 전용으로 파싱하며, 사용자가 별도 실행하는 외부 스크립트의 안전성과 적법성은 사용자 책임입니다.

## 3. 배포 및 상표권 고지
커뮤니티 빌드는 순수 **Ad-hoc 서명**으로 배포되며([scripts/local-resign.sh](../../scripts/local-resign.sh)의 로컬 인증서는 해당 Mac에서만 유효), Apple 공증이 포함되어 있지 않습니다. `macOS`, `Apple Silicon`, `AirPods`, `Spotify` 등 모든 상표는 각 권리자의 자산이며 본 프로젝트는 Apple Inc.와 제휴 관계가 없습니다. 문의: `torus@lunvexai.com`.
