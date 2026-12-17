#!/usr/bin/env bash
set -euo pipefail

# Torus Universal 2 Release Packaging, Developer ID Signing & Apple Notarization Pipeline
#
# 硬闸门：默认 REQUIRE_SIGNING=1，缺任一凭据立即失败，绝不静默产出 ad-hoc 包冒充 Release。
# 只有明确 REQUIRE_SIGNING=0 才允许本地 ad-hoc 调试包，且不会写 dist/.release-ready。
APP_NAME="Torus"
HELPER_NAME="TorusPowerHelper"
BUNDLE_ID="com.torus.app"
VERSION="${VERSION:-1.1.0}"
VERSION="${VERSION#v}"
BUILD_DIR=".build/apple/Products/Release"
DIST_DIR="dist"
APP="${DIST_DIR}/${APP_NAME}.app"
DMG="${DIST_DIR}/${APP_NAME}-${VERSION}.dmg"
REQUIRE_SIGNING="${REQUIRE_SIGNING:-1}"

fail() { echo "ERROR: $*" >&2; exit 1; }
[[ "$(uname -s)" == "Darwin" ]] || fail "release.sh requires macOS (codesign / notarytool / hdiutil)"

if [[ "${REQUIRE_SIGNING}" == "1" ]]; then
    [[ -n "${DEVELOPER_ID_APPLICATION:-}" ]] || fail "DEVELOPER_ID_APPLICATION is required for a release build"
    [[ -n "${NOTARY_KEYCHAIN_PROFILE:-}" ]] || fail "NOTARY_KEYCHAIN_PROFILE is required for a release build"
    command -v xcrun >/dev/null 2>&1 || fail "xcrun not found; install Xcode command line tools"
else
    echo "WARNING: REQUIRE_SIGNING=0 -> ad-hoc artifact, MUST NOT be published" >&2
fi

echo "==> Building Universal 2 (arm64 + x86_64) Release Binaries (Torus + TorusPowerHelper)..."
swift build -c release --arch arm64 --arch x86_64 --disable-sandbox

rm -f "${DIST_DIR}/.release-ready" "${DMG}" "${DMG}.sha256" "${DIST_DIR}/torus.rb" "${DIST_DIR}/appcast.xml"

mkdir -p \
    "${APP}/Contents/MacOS" \
    "${APP}/Contents/Resources" \
    "${APP}/Contents/Frameworks" \
    "${APP}/Contents/Library/LaunchServices" \
    "${APP}/Contents/Library/LaunchDaemons"

cp "${BUILD_DIR}/${APP_NAME}" "${APP}/Contents/MacOS/${APP_NAME}"

# 嵌入特权电源守护进程 TorusPowerHelper 与 SMAppService daemon plist
[[ -f "${BUILD_DIR}/${HELPER_NAME}" ]] || fail "${HELPER_NAME} binary missing in ${BUILD_DIR}"
[[ -f "Config/com.torus.powerhelper.plist" ]] || fail "Config/com.torus.powerhelper.plist missing"
cp "${BUILD_DIR}/${HELPER_NAME}" "${APP}/Contents/Library/LaunchServices/${HELPER_NAME}"
chmod 755 "${APP}/Contents/Library/LaunchServices/${HELPER_NAME}"
cp "Config/com.torus.powerhelper.plist" "${APP}/Contents/Library/LaunchDaemons/com.torus.powerhelper.plist"

# 注入 Info.plist 与应用图标；正式发布若传入 SPARKLE_PUBLIC_ED_KEY 与 SPARKLE_FEED_URL 则动态写入
[[ -f "Config/Info.plist" ]] || fail "Config/Info.plist missing"
cp "Config/Info.plist" "${APP}/Contents/Info.plist"
if [[ -f "Config/AppIcon.icns" ]]; then
    cp "Config/AppIcon.icns" "${APP}/Contents/Resources/AppIcon.icns"
fi

BUILD_NUMBER="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "${APP}/Contents/Info.plist")"
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString ${VERSION}" "${APP}/Contents/Info.plist"

SPARKLE_CONFIGURED=0
if [[ -n "${SPARKLE_PUBLIC_ED_KEY:-}" && -n "${SPARKLE_FEED_URL:-}" ]]; then
    echo "==> Injecting real Sparkle Ed25519 key & feed URL into bundled Info.plist..."
    /usr/libexec/PlistBuddy -c "Add :SUPublicEDKey string ${SPARKLE_PUBLIC_ED_KEY}" "${APP}/Contents/Info.plist" \
        || /usr/libexec/PlistBuddy -c "Set :SUPublicEDKey ${SPARKLE_PUBLIC_ED_KEY}" "${APP}/Contents/Info.plist"
    /usr/libexec/PlistBuddy -c "Add :SUFeedURL string ${SPARKLE_FEED_URL}" "${APP}/Contents/Info.plist" \
        || /usr/libexec/PlistBuddy -c "Set :SUFeedURL ${SPARKLE_FEED_URL}" "${APP}/Contents/Info.plist"
    /usr/libexec/PlistBuddy -c "Add :SUEnableAutomaticChecks bool true" "${APP}/Contents/Info.plist" \
        || /usr/libexec/PlistBuddy -c "Set :SUEnableAutomaticChecks true" "${APP}/Contents/Info.plist"
    SPARKLE_CONFIGURED=1
fi

# 嵌入 Sparkle.framework 并确保主程序具备 @executable_path/../Frameworks rpath
SPARKLE_FRAMEWORK=""
for CANDIDATE in \
    "${BUILD_DIR}/Sparkle.framework" \
    "$(find "${BUILD_DIR}" -maxdepth 4 -name "Sparkle.framework" -type d 2>/dev/null | head -n 1 || true)" \
    "$(find .build/artifacts -path "*macos*Sparkle.framework" -type d 2>/dev/null | head -n 1 || true)"; do
    if [[ -n "${CANDIDATE}" && -d "${CANDIDATE}" ]]; then
        SPARKLE_FRAMEWORK="${CANDIDATE}"
        break
    fi
done
[[ -n "${SPARKLE_FRAMEWORK}" && -d "${SPARKLE_FRAMEWORK}" ]] || fail "Sparkle.framework not found in .build; resolve dependencies first"
echo "==> Embedding Sparkle.framework (${SPARKLE_FRAMEWORK})..."
rm -rf "${APP}/Contents/Frameworks/Sparkle.framework"
ditto "${SPARKLE_FRAMEWORK}" "${APP}/Contents/Frameworks/Sparkle.framework"

if ! otool -l "${APP}/Contents/MacOS/${APP_NAME}" | grep -q "@executable_path/../Frameworks"; then
    install_name_tool -add_rpath "@executable_path/../Frameworks" "${APP}/Contents/MacOS/${APP_NAME}"
fi

# 拷贝本地化 bundle 资源
RESOURCE_BUNDLE=""
for CANDIDATE in "${BUILD_DIR}/Torus_Torus.bundle" \
                 "$(find .build/apple/Products/Release -name 'Torus_Torus.bundle' -type d 2>/dev/null | head -n 1)"; do
    if [[ -n "${CANDIDATE}" && -d "${CANDIDATE}" ]]; then
        RESOURCE_BUNDLE="${CANDIDATE}"
        break
    fi
done
if [[ -n "${RESOURCE_BUNDLE}" ]]; then
    echo "==> Embedding localization resource bundle (${RESOURCE_BUNDLE})..."
    EMBEDDED_BUNDLE="${APP}/Contents/Resources/Torus_Torus.bundle"
    rm -rf "${EMBEDDED_BUNDLE}"
    cp -R "${RESOURCE_BUNDLE}" "${EMBEDDED_BUNDLE}"
    find "${EMBEDDED_BUNDLE}" -name "*.swift" -print -delete
else
    fail "Torus_Torus.bundle not found under .build; localization would be silently missing"
fi

# 定位权限弹窗文案本地化（主 bundle Contents/Resources/<lang>.lproj/InfoPlist.strings）
LPROJ_COUNT=0
for LPROJ in Config/*.lproj; do
    [[ -d "${LPROJ}" ]] || continue
    LPROJ_COUNT=$((LPROJ_COUNT + 1))
    LANG_DIR="${APP}/Contents/Resources/$(basename "${LPROJ}")"
    mkdir -p "${LANG_DIR}"
    cp "${LPROJ}/InfoPlist.strings" "${LANG_DIR}/InfoPlist.strings"
    for KEY in NSLocationUsageDescription NSLocationWhenInUseUsageDescription; do
        grep -q "\"${KEY}\"" "${LANG_DIR}/InfoPlist.strings" || fail "missing ${KEY} in ${LPROJ}/InfoPlist.strings"
    done
done
[[ "${LPROJ_COUNT}" -gt 0 ]] || fail "no Config/*.lproj/InfoPlist.strings found"

echo "==> Verifying Universal 2 Architecture Slices & Helper Self-Test..."
for BIN in "${APP}/Contents/MacOS/${APP_NAME}" "${APP}/Contents/Library/LaunchServices/${HELPER_NAME}"; do
    SLICES=$(/usr/bin/file "${BIN}")
    echo "${SLICES}"
    grep -q "universal binary" <<<"${SLICES}" || fail "binary is not universal (${BIN})"
    grep -q "arm64" <<<"${SLICES}" || fail "arm64 slice missing (${BIN})"
    grep -q "x86_64" <<<"${SLICES}" || fail "x86_64 slice missing (${BIN})"
done
"${APP}/Contents/Library/LaunchServices/${HELPER_NAME}" --self-test

echo "==> Verifying bundle identity and minimum OS..."
[[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "${APP}/Contents/Info.plist")" == "${BUNDLE_ID}" ]] \
    || fail "CFBundleIdentifier mismatch"
[[ "$(/usr/libexec/PlistBuddy -c 'Print :LSMinimumSystemVersion' "${APP}/Contents/Info.plist")" == "14.0" ]] \
    || fail "LSMinimumSystemVersion must stay 14.0 (Sonoma)"

sign_embedded_sparkle() {
    local sign_identity="$1"
    shift
    local sparkle_dir="${APP}/Contents/Frameworks/Sparkle.framework"
    if [[ -d "${sparkle_dir}" ]]; then
        # 由内向外签署 Sparkle XPC、Updater.app、Autoupdate 与框架本身
        find "${sparkle_dir}" -type d \( -name "*.xpc" -o -name "*.app" \) | sort -r | while read -r nested; do
            codesign --force "$@" --sign "${sign_identity}" "${nested}"
        done
        if [[ -f "${sparkle_dir}/Versions/B/Autoupdate" ]]; then
            codesign --force "$@" --sign "${sign_identity}" "${sparkle_dir}/Versions/B/Autoupdate"
        fi
        codesign --force "$@" --sign "${sign_identity}" "${sparkle_dir}"
    fi
}

if [[ "${REQUIRE_SIGNING}" == "1" ]]; then
    echo "==> Signing app, Sparkle.framework & TorusPowerHelper with Hardened Runtime (${DEVELOPER_ID_APPLICATION})..."
    sign_embedded_sparkle "${DEVELOPER_ID_APPLICATION}" --options runtime --timestamp
    codesign --force --options runtime --timestamp \
        --sign "${DEVELOPER_ID_APPLICATION}" "${APP}/Contents/Library/LaunchServices/${HELPER_NAME}"
    codesign --force --options runtime --timestamp \
        --entitlements Config/Torus.entitlements \
        --sign "${DEVELOPER_ID_APPLICATION}" "${APP}"
    codesign --verify --strict --deep --verbose=2 "${APP}" || fail "codesign --verify --strict failed for app"

    echo "==> Notarizing the APP bundle..."
    APP_ZIP="${DIST_DIR}/${APP_NAME}-${VERSION}.app.zip"
    /usr/bin/ditto -c -k --keepParent "${APP}" "${APP_ZIP}"
    xcrun notarytool submit "${APP_ZIP}" \
        --keychain-profile "${NOTARY_KEYCHAIN_PROFILE}" --wait
    xcrun stapler staple "${APP}"
    xcrun stapler validate "${APP}" || fail "stapler validate failed for app"
    spctl --assess --type execute --verbose=2 "${APP}" || fail "spctl --assess --type execute failed for app"
    rm -f "${APP_ZIP}"
else
    USE_LOCAL_CERT="${USE_LOCAL_CERT:-0}"
    LOCAL_CERT="${LOCAL_SIGN_IDENTITY:-}"
    if [[ "${LOCAL_CERT}" == "-" ]]; then
        LOCAL_CERT=""
    elif [[ -z "${LOCAL_CERT}" && "${USE_LOCAL_CERT}" == "1" ]]; then
        CODESIGN_IDENTITIES="$(/usr/bin/security find-identity -v -p codesigning 2>/dev/null || true)"
        for CANDIDATE_CERT in "Torus Local Signer" "Torus Local Dev"; do
            if grep -F "\"${CANDIDATE_CERT}\"" <<<"${CODESIGN_IDENTITIES}" >/dev/null 2>&1; then
                LOCAL_CERT="${CANDIDATE_CERT}"
                break
            fi
        done
    fi

    if [[ -n "${LOCAL_CERT}" ]]; then
        echo "==> Local self-signing with certificate (${LOCAL_CERT}) (local development only; NOT Apple notarized)..."
        sign_embedded_sparkle "${LOCAL_CERT}"
        codesign --force --sign "${LOCAL_CERT}" "${APP}/Contents/Library/LaunchServices/${HELPER_NAME}"
        codesign --force --sign "${LOCAL_CERT}" --entitlements Config/Torus.entitlements "${APP}"
        codesign --verify --strict --deep "${APP}" || fail "local codesign verification failed"
    else
        echo "==> Ad-hoc signing (no local certificate; local/open-source distribution)..."
        sign_embedded_sparkle "-"
        codesign --force --sign - "${APP}/Contents/Library/LaunchServices/${HELPER_NAME}"
        codesign --force --sign - --entitlements Config/Torus.entitlements "${APP}"
        codesign --verify --strict --deep "${APP}" || fail "ad-hoc codesign verification failed"
    fi
fi

echo "==> Creating DMG archive ${DMG}..."
command -v hdiutil >/dev/null 2>&1 || fail "hdiutil not found"
[[ -f "scripts/local-resign.sh" ]] || fail "scripts/local-resign.sh missing"
DMG_STAGE="${DIST_DIR}/dmg-stage"
rm -rf "${DMG_STAGE}"
mkdir -p "${DMG_STAGE}"
cp -R "${APP}" "${DMG_STAGE}/${APP_NAME}.app"
ln -s /Applications "${DMG_STAGE}/Applications"
cp "scripts/local-resign.sh" "${DMG_STAGE}/Local-Sign-Torus.command"
chmod +x "${DMG_STAGE}/Local-Sign-Torus.command"
cat > "${DMG_STAGE}/Install-Torus.txt" <<'EOF'
Torus (环枢) 安装与本机固定签名说明

1. 安装应用：
   请先将 Torus.app 拖拽至 Applications（应用程序）快捷方式文件夹。

2. 快速启动（若首次提示“无法验证开发者”或“已损坏”）：
   - 方法 A（终端一行放行）：打开「终端」，输入以下命令回车：
     xattr -cr /Applications/Torus.app && open /Applications/Torus.app
   - 方法 B（系统设置放行）：先尝试打开一次后点击取消，再去「系统设置 -> 隐私与安全性」底部点击「仍要打开」。

3. 【推荐】本机固定签名（避免以后覆盖升级导致定位/蓝牙权限失效）：
   将 Torus.app 拖入 Applications 后，打开「终端」复制运行下面一行命令：
     bash /Volumes/Torus*/Local-Sign-Torus.command
   首次运行会为当前 Mac 创建一张「仅代码签名」的本机证书（需输入一次锁屏密码或触控 ID 确认）；
   以后下载新版覆盖后再次运行同一条命令，之前授予的定位和蓝牙权限会自动保留。

--------------------------------------------------------------------------------

Installation & Local Self-Signing Guide:

1. Install:
   Drag Torus.app into the Applications shortcut folder.

2. Quick Launch (if Gatekeeper reports an unverified developer):
   - Method A (Terminal): run:
     xattr -cr /Applications/Torus.app && open /Applications/Torus.app
   - Method B (System Settings): open Torus once, dismiss the prompt, then click "Open Anyway" in System Settings -> Privacy & Security.

3. Recommended (Preserve Location/Bluetooth permissions across future upgrades):
   After dragging Torus.app into Applications, run this command in Terminal:
     bash /Volumes/Torus*/Local-Sign-Torus.command
   It creates a reusable local code-signing certificate on your Mac (one-time password/Touch ID prompt).
   Re-running this same command after future overwrite updates preserves granted permissions.
EOF
hdiutil create -volname "${APP_NAME} ${VERSION}" -srcfolder "${DMG_STAGE}" -ov -format UDZO -imagekey zlib-level=9 "${DMG}"
rm -rf "${DMG_STAGE}"

if [[ "${REQUIRE_SIGNING}" == "1" ]]; then
    echo "==> Signing + notarizing the DMG..."
    codesign --force --sign "${DEVELOPER_ID_APPLICATION}" --timestamp "${DMG}"
    xcrun notarytool submit "${DMG}" \
        --keychain-profile "${NOTARY_KEYCHAIN_PROFILE}" --wait
    xcrun stapler staple "${DMG}"
    xcrun stapler validate "${DMG}" || fail "stapler validate failed for DMG"
    spctl -a -vvv -t install "${DMG}" || fail "spctl install assessment failed for DMG"
fi

echo "==> Writing SHA-256 checksum + publish-ready Cask..."
DMG_SHA=$(shasum -a 256 "${DMG}" | awk '{print $1}')
[[ "${#DMG_SHA}" -eq 64 ]] || fail "invalid SHA-256 for ${DMG}"
(
    cd "${DIST_DIR}"
    shasum -a 256 "$(basename "${DMG}")" > "$(basename "${DMG}").sha256"
)
echo "${DMG_SHA}  ${DMG}"

AUTO_UPDATES_VALUE="false"
if [[ "${SPARKLE_CONFIGURED}" == "1" && -n "${SPARKLE_ED_SIGNATURE:-}" ]]; then
    DOWNLOAD_URL="${SPARKLE_DOWNLOAD_URL:-https://github.com/LunvexAI/Torus/releases/download/v${VERSION}/$(basename "${DMG}")}"
    python3 scripts/generate-appcast.py \
        --version "${VERSION}" \
        --build "${BUILD_NUMBER}" \
        --dmg-path "${DMG}" \
        --download-url "${DOWNLOAD_URL}" \
        --ed-signature "${SPARKLE_ED_SIGNATURE}" \
        --output "${DIST_DIR}/appcast.xml"
    AUTO_UPDATES_VALUE="true"
fi

if [[ -f Cask/torus.rb ]]; then
    sed -n '/^cask /,$p' Cask/torus.rb \
        | sed -e "s|^  version .*|  version \"${VERSION}\"|" \
              -e "s|^  sha256 .*|  sha256 \"${DMG_SHA}\"|" \
              -e "s|^  auto_updates .*|  auto_updates ${AUTO_UPDATES_VALUE}|" \
        > "${DIST_DIR}/torus.rb"
    grep -q "${DMG_SHA}" "${DIST_DIR}/torus.rb" || fail "generated Cask missing the DMG digest"
    if grep -Eq '^[[:space:]]*sha256[[:space:]]+:no_check' "${DIST_DIR}/torus.rb"; then
        fail "generated Cask still contains sha256 :no_check"
    fi
    echo "==> Publish-ready Cask: ${DIST_DIR}/torus.rb (auto_updates ${AUTO_UPDATES_VALUE})"
fi

if [[ "${REQUIRE_SIGNING}" == "1" ]]; then
    : > "${DIST_DIR}/.release-ready"
    echo "==> Release gate PASSED: signed, notarized, stapled, verified."
else
    rm -f "${DIST_DIR}/.release-ready"
    echo "==> Release gate NOT satisfied (ad-hoc build). Do not publish."
fi
