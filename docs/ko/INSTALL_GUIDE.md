> **언어**: [English](../INSTALL_GUIDE.md) · [简体中文](../zh-Hans/INSTALL_GUIDE.md) · [繁體中文](../zh-Hant/INSTALL_GUIDE.md) · [日本語](../ja/INSTALL_GUIDE.md) · **한국어**

# Torus 설치 및 로컬 자체 서명 가이드

Torus는 유료 Apple Developer ID 공증(연 \$99) 없이 무료 오픈소스로 배포됩니다. 이 문서는 최초 실행 절차와 업데이트 이후에도 위치·블루투스·손쉬운 사용 권한을 유지하는 방법을 안내합니다.

---

## 1. 30초 빠른 설치

1. **DMG 다운로드**: [GitHub Releases](https://github.com/LunvexAI/Torus/releases/latest)에서 최신 `Torus-*.dmg`를 받아 엽니다.
2. **Applications로 이동**: **Torus.app**을 **Applications** 폴더로 드래그합니다.
3. **최초 실행 Gatekeeper 허용**: 커뮤니티 빌드는 Ad-hoc 서명을 사용하므로 최초 실행 시 "확인되지 않은 개발자" 경고가 표시될 수 있습니다:
   - **방법 1 (GUI)**: 한 번 실행 후 **시스템 설정 → 개인정보 보호 및 보안** 하단의 **확인 없이 열기** 클릭.
   - **방법 2 (터미널·권장)**:
     ```bash
     xattr -cr /Applications/Torus.app && open /Applications/Torus.app
     ```
4. **필요한 권한만 허용**: 메뉴 막대 아이콘이 나타나면 Wi-Fi 이름이나 블루투스 배터리 표시에 필요한 항목만 앱 내 안내에 따라 허용합니다.

---

## 2. 덮어쓰기 업데이트 후 권한이 초기화되는 이유

유료 개발자 인증서가 없는 Ad-hoc 빌드는 바이너리 해시(`cdhash`)로만 식별되므로, 새 버전 업데이트 시 macOS(TCC)가 보안을 위해 기존 권한을 재확인합니다. **사용자 Mac의 로그인 키체인에 고정 로컬 인증서를 생성해 서명**하면 이후 업데이트에서도 권한이 유지됩니다.

---

## 3. 방법 A: 원클릭 로컬 서명 스크립트 (권장)

DMG와 저장소에 포함된 오픈소스 스크립트 `Local-Sign-Torus.command`([scripts/local-resign.sh](../../scripts/local-resign.sh))를 실행할 수 있습니다.

1. **Torus.app**을 `/Applications`에 넣은 상태에서 터미널에서 실행합니다:
   - **DMG 마운트 상태**:
     ```bash
     bash /Volumes/Torus*/Local-Sign-Torus.command
     ```
   - **소스 저장소 기준**:
     ```bash
     bash scripts/local-resign.sh
     ```
2. 최초 1회 로그인 키체인에 코드 서명 전용 `Torus Local Signer` 인증서(`sudo` 불필요)를 신뢰할 때 Mac 암호 또는 Touch ID로 승인합니다.
3. 추후 새 버전을 `/Applications`에 덮어쓴 뒤 같은 명령을 한 번 실행하면 동일 인증서가 재사용되어 위치·블루투스·손쉬운 사용 권한이 그대로 유지됩니다.
4. 제거가 필요하면 **키체인 접근(Keychain Access)**에서 `Torus Local Signer` 인증서와 개인 키를 삭제하면 됩니다.

---

## 4. 방법 B: 키체인 접근으로 수동 인증서 생성 및 서명

**키체인 접근 → 인증서 지원 → 인증서 생성**에서 **이름**: `Torus Local Signer`, **신원 유형**: `자체 서명 루트`, **인증서 유형**: `코드 서명`을 생성해 "항상 신뢰"로 지정한 뒤 아래 명령을 실행합니다:

```bash
osascript -e 'tell application "Torus" to quit' >/dev/null 2>&1 || true
xattr -cr /Applications/Torus.app
CERT="Torus Local Signer"
SPARKLE="/Applications/Torus.app/Contents/Frameworks/Sparkle.framework"
if [ -d "$SPARKLE" ]; then
  find "$SPARKLE" -type d \( -name "*.xpc" -o -name "*.app" \) | sort -r | while read -r item; do
    codesign --force --sign "$CERT" "$item"
  done
  [ -f "$SPARKLE/Versions/B/Autoupdate" ] && codesign --force --sign "$CERT" "$SPARKLE/Versions/B/Autoupdate"
  codesign --force --sign "$CERT" "$SPARKLE"
fi
[ -f "/Applications/Torus.app/Contents/Library/LaunchServices/TorusPowerHelper" ] && \
  codesign --force --sign "$CERT" "/Applications/Torus.app/Contents/Library/LaunchServices/TorusPowerHelper"
codesign --force --preserve-metadata=entitlements --sign "$CERT" /Applications/Torus.app
codesign --verify --strict --deep /Applications/Torus.app
open /Applications/Torus.app
```

---

## 5. 참고 사항

- 로컬 자체 서명 인증서는 생성한 Mac에서만 유효합니다.
- 최신 macOS에서는 선택형 `SMAppService` 데몬(`TorusPowerHelper`) 등록 시 Apple Developer ID 서명·공증이 필요할 수 있으나, 미설치 상태에서도 배터리 카드에서 시스템 설정으로 바로 이동할 수 있으며 다른 모듈은 정상 동작합니다.
