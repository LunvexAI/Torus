#!/usr/bin/env bash
set -euo pipefail

# Torus 发布前全量预检脚本（Release Preflight）
# 只报告真实检查结果，不伪造签名、公钥或公证通过状态。

PASS=0
WARN=0
FAIL=0

ok()   { echo "[PASS] $*"; PASS=$((PASS + 1)); }
warn() { echo "[WARN] $*"; WARN=$((WARN + 1)); }
err()  { echo "[FAIL] $*"; FAIL=$((FAIL + 1)); }

echo "=== Torus Release Preflight Check ==="

# 1. 基础资源与 5 语言资源检查
for LANG in zh-Hans zh-Hant en ja ko; do
    if [[ -f "Sources/Torus/Localization/${LANG}.lproj/Localizable.strings" ]]; then
        ok "Localizable.strings exists (${LANG})"
    else
        err "Missing Sources/Torus/Localization/${LANG}.lproj/Localizable.strings"
    fi
    if [[ -f "Config/${LANG}.lproj/InfoPlist.strings" ]]; then
        ok "InfoPlist.strings exists (${LANG})"
    else
        err "Missing Config/${LANG}.lproj/InfoPlist.strings"
    fi
done

if [[ -f "Config/AppIcon.icns" ]]; then
    ok "Config/AppIcon.icns exists"
else
    warn "Config/AppIcon.icns missing (run: swift scripts/generate-appicon.swift)"
fi

if [[ -f "docs/icon-demo.html" ]]; then
    ok "docs/icon-demo.html interactive preview exists"
fi

# 2. Sparkle 与特权助手配置诚实性检查
if grep -q "sparkle-project/Sparkle" Package.swift; then
    ok "Sparkle 2.x SPM dependency linked in Package.swift"
    if grep -qE "EXAMPLE_ED25519|PLACEHOLDER" Config/Info.plist; then
        err "Config/Info.plist contains placeholder Sparkle key"
    elif /usr/libexec/PlistBuddy -c 'Print :SUPublicEDKey' Config/Info.plist >/dev/null 2>&1; then
        ok "Config/Info.plist defines SUPublicEDKey"
    else
        ok "Config/Info.plist keeps no placeholder Sparkle key (injected at release packaging via env)"
    fi
else
    err "Sparkle dependency missing from Package.swift"
fi

if grep -q "auto_updates false" Cask/torus.rb; then
    ok "Cask/torus.rb template honestly defaults auto_updates false until release keys injected"
else
    warn "Cask/torus.rb auto_updates is not false; ensure real Ed25519 keys are deployed"
fi

if [[ -f "Config/com.torus.powerhelper.plist" ]]; then
    ok "Config/com.torus.powerhelper.plist exists"
else
    err "Missing Config/com.torus.powerhelper.plist"
fi

# 3. 本机正式签名、公证与 Sparkle Ed25519 发布环境变量检查
if [[ -n "${DEVELOPER_ID_APPLICATION:-}" ]]; then
    ok "Env DEVELOPER_ID_APPLICATION is set"
elif command -v security >/dev/null 2>&1 && security find-identity -v -p codesigning 2>/dev/null | grep -q "Developer ID Application"; then
    ok "Developer ID Application certificate found in login keychain"
else
    warn "No Developer ID Application certificate found (local ad-hoc only; set DEVELOPER_ID_APPLICATION for release)"
fi

if [[ -n "${NOTARY_KEYCHAIN_PROFILE:-}" ]]; then
    ok "Env NOTARY_KEYCHAIN_PROFILE is set (${NOTARY_KEYCHAIN_PROFILE})"
else
    warn "Env NOTARY_KEYCHAIN_PROFILE not set (notarization skipped unless configured)"
fi

if [[ -n "${SPARKLE_PUBLIC_ED_KEY:-}" && -n "${SPARKLE_FEED_URL:-}" ]]; then
    ok "Sparkle release env SPARKLE_PUBLIC_ED_KEY & SPARKLE_FEED_URL configured"
else
    warn "Env SPARKLE_PUBLIC_ED_KEY / SPARKLE_FEED_URL not set (in-app Sparkle UI disabled until configured)"
fi

# 4. C + Swift 自动化验收（含 TorusPowerHelperProtocol 与全量单测）
if bash scripts/verify-local.sh; then
    ok "scripts/verify-local.sh passed"
else
    err "scripts/verify-local.sh failed"
fi

# 5. 构建并自检 TorusPowerHelper 协议与解析器
if swift build --disable-sandbox --product TorusPowerHelper && "$(swift build --disable-sandbox --show-bin-path)/TorusPowerHelper" --self-test; then
    ok "TorusPowerHelper built and passed --self-test"
else
    err "TorusPowerHelper build or --self-test failed"
fi

echo "=== Summary: ${PASS} passed, ${WARN} warnings, ${FAIL} failed ==="
if [[ "${FAIL}" -gt 0 ]]; then
    exit 1
fi
