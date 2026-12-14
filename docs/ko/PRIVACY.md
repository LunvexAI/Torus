> **언어**: [English](../../PRIVACY.md) · [简体中文](../zh-Hans/PRIVACY.md) · [繁體中文](../zh-Hant/PRIVACY.md) · [日本語](../ja/PRIVACY.md) · **한국어**

# 개인정보 처리방침 (Privacy Policy)

시행일: 2026년 12월 13일

**Torus**는 **LunvexAI / Torus contributors**가 관리하는 오픈소스 소프트웨어입니다(공식 웹사이트: `https://torus.lunvexai.com`, GitHub: `https://github.com/LunvexAI/Torus`). **기기 원격 측정, 하드웨어 상태 및 개인 데이터는 Mac 외부로 전송되지 않습니다.**

## 1. 텔레메트리 및 데이터 수집 제로
분석 SDK, 충돌 전송, 추적기, 사용자 계정이 없으며 하드웨어 일련번호, 배터리 정보, Wi-Fi SSID, 위치 좌표, 클립보드 기록, OCR 텍스트를 수집하거나 전송하지 않습니다.

## 2. macOS 권한 사용 목적 (모두 선택 사항)
- **블루투스**: 연결된 기기 배터리 잔량 및 ANC 상태 로컬 조회.
- **위치 서비스**: macOS 14 이상에서 Wi-Fi 이름(SSID)을 표시하기 위한 OS 요구 사항(위치 좌표 저장·전송 없음).
- **로컬 네트워크**: 네트워크 카드 내 로컬 IPv4 표시 전용.
- **손쉬운 사용**: 클립보드 자동 붙여넣기 사용 시에만 `⌘V` 전송(키 로깅 없음).
- **자동화**: 실행 중인 음악 앱·브라우저 미디어 탭 동기화(닫힌 앱을 실행하지 않음).
- **화면 기록**: 사용자가 직접 "영역 캡처 → 화면 고정/OCR"을 실행할 때만 사용.
- **권한 도우미 (`SMAppService`)**: 명시적 등록 및 로그인 항목 승인 후에만 동작하며 120초 유휴 시 종료.

## 3. 로컬 저장 및 삭제
설정과 SQLite3 WAL 클립보드 DB는 `~/Library/Application Support/Torus/`에만 저장되며 Vision OCR과 `FoundationModels` 분석도 완전히 오프라인으로 실행됩니다. `~/Library/Application Support/Torus/` 및 `~/Library/Preferences/com.torus.app.plist`를 삭제하면 모든 로컬 데이터를 즉시 제거할 수 있습니다.

### 공식 웹사이트 (`torus.lunvexai.com`) 안내

macOS 앱 본체는 **100% 텔레메트리 제로**를 유지합니다. 공식 웹사이트(`website/`)에는 쿠키를 저장하지 않는 자체 호스팅 Umami 익명 방문 집계(`al.geekfunlab.com`)만 적용되어 있으며 개인 식별 정보나 광고 추적 쿠키를 수집하지 않습니다. 테마 및 언어 설정은 브라우저의 `localStorage`에만 저장됩니다. 문의: `torus@lunvexai.com`.
