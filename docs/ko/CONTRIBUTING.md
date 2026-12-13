> **언어**: [English](../../CONTRIBUTING.md) · [简体中文](../zh-Hans/CONTRIBUTING.md) · [繁體中文](../zh-Hant/CONTRIBUTING.md) · [日本語](../ja/CONTRIBUTING.md) · **한국어**

# 기여 가이드 (Contributing to Torus)

**Torus** 오픈소스 프로젝트에 관심을 가져 주셔서 감사합니다. 코드나 문서를 제출하기 전에 [AGENTS.md](AGENTS.md)와 아래 검증 절차를 확인해 주세요.

## 개발 환경 요구 사항
- macOS 14.0 (Sonoma) 이상 (Apple Silicon / Intel)
- Xcode 16+ / Swift 6 툴체인
- `cc` 및 `python3`

## 핵심 원칙
1. **단방향 의존성**: `Torus -> TorusCore -> TorusHardwareBridge` (및 `TorusPowerHelperProtocol`).
2. **정직성 원칙**: 하드웨어 및 시스템 호출은 실제 반환값과 리드백 검증으로 성패를 판단하며 화면 꺼짐 시 폴링을 금지합니다.
3. **5개 언어 키 일관성**: 모든 UI 키는 `Sources/Torus/Localization/{zh-Hans,zh-Hant,en,ja,ko}.lproj/Localizable.strings`와 `InfoPlist.strings`에 동일하게 유지해야 하며 emoji를 넣지 마세요.

## 로컬 검증 명령어
```bash
bash scripts/verify-local.sh
bash scripts/release-preflight.sh
```

커뮤니티 행동 강령은 [Code of Conduct](../../CODE_OF_CONDUCT.md)를 참고해 주세요.
