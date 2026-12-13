#!/usr/bin/env bash
set -euo pipefail

# Torus Local Self-Signing Helper
# 为未公证的社区版 / 本地打包 Torus.app 创建或复用本机固定代码签名证书，
# 消除 Gatekeeper 拦截，并在未来覆盖升级后保留定位 / 蓝牙 / 辅助功能授权。

DEFAULT_APP_PATH="/Applications/Torus.app"
DEFAULT_CERT_NAME="${TORUS_LOCAL_CERT_NAME:-Torus Local Signer}"

APP_PATH=""
CERT_NAME="${DEFAULT_CERT_NAME}"
CHECK_ONLY=0
NO_LAUNCH=0

OPENSSL_BIN="/usr/bin/openssl"
SECURITY_BIN="/usr/bin/security"
CODESIGN_BIN="/usr/bin/codesign"
XATTR_BIN="/usr/bin/xattr"
OSASCRIPT_BIN="/usr/bin/osascript"
PKILL_BIN="/usr/bin/pkill"
PGREP_BIN="/usr/bin/pgrep"
OPEN_BIN="/usr/bin/open"

print_help() {
    cat <<EOF
Torus 本机固定签名助手 / Torus Local Self-Signing Helper

用法 / Usage:
  bash $(basename "$0") [options] [app_path]

参数 / Arguments:
  app_path              目标 .app 路径，默认为 ${DEFAULT_APP_PATH}
                        Target .app bundle path (default: ${DEFAULT_APP_PATH})

选项 / Options:
  --cert-name <name>    本机代码签名证书名称（默认: "${DEFAULT_CERT_NAME}"，可用 TORUS_LOCAL_CERT_NAME 覆盖）
                        Local code-signing certificate name (default: "${DEFAULT_CERT_NAME}")
  --check               只读检查应用当前签名状态与本机证书是否存在，不修改钥匙串或应用文件
                        Read-only status check without modifying Keychain or app bundle
  --no-launch           签名完成后不自动启动 Torus
                        Do not launch Torus automatically after signing
  -h, --help            显示本帮助信息 / Show this help message

说明 / Notes:
  1. 首次运行时会自动生成 10 年期「仅代码签名」本机根证书并写入当前用户的登录钥匙串，
     系统会弹窗请求一次锁屏密码或触控 ID 进行用户级信任授权（无需 sudo）。
  2. 以后下载新版本覆盖安装到 /Applications 后，只需再运行一次本脚本即可自动复用同一证书，
     已授予的定位服务、蓝牙、辅助功能权限不会失效。
EOF
}

fail() {
    echo "错误 / ERROR: $*" >&2
    exit 1
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --cert-name)
            [[ $# -ge 2 && -n "$2" ]] || fail "--cert-name 需要提供一个非空证书名称 / requires a certificate name"
            CERT_NAME="$2"
            shift 2
            ;;
        --check)
            CHECK_ONLY=1
            shift
            ;;
        --no-launch)
            NO_LAUNCH=1
            shift
            ;;
        -h|--help)
            print_help
            exit 0
            ;;
        -*)
            fail "未知选项 / Unknown option: $1 (使用 --help 查看用法)"
            ;;
        *)
            if [[ -n "${APP_PATH}" ]]; then
                fail "仅支持传入一个 app_path 参数 / Unexpected extra argument: $1"
            fi
            APP_PATH="$1"
            shift
            ;;
    esac
done

APP_PATH="${APP_PATH:-${DEFAULT_APP_PATH}}"

[[ "$(uname -s)" == "Darwin" ]] || fail "本脚本仅支持 macOS / This script requires macOS."
for bin in "${OPENSSL_BIN}" "${SECURITY_BIN}" "${CODESIGN_BIN}" "${XATTR_BIN}" "${OSASCRIPT_BIN}" "${PKILL_BIN}" "${PGREP_BIN}" "${OPEN_BIN}"; do
    [[ -x "${bin}" ]] || fail "缺少系统工具 / Missing required macOS tool: ${bin}"
done

has_local_identity() {
    "${SECURITY_BIN}" find-identity -v -p codesigning 2>/dev/null | grep -F "\"${CERT_NAME}\"" >/dev/null 2>&1
}

print_app_signature_summary() {
    local target="$1"
    "${CODESIGN_BIN}" -dv -r - "${target}" 2>&1 | grep -E '^(Identifier|Authority|Signature|TeamIdentifier|# designated)' || true
}

if [[ "${CHECK_ONLY}" == "1" ]]; then
    echo "=== Torus 本机签名与证书状态检查 (--check) ==="
    if [[ -d "${APP_PATH}" ]]; then
        echo "[检查] 目标应用存在: ${APP_PATH}"
        print_app_signature_summary "${APP_PATH}"
        if "${CODESIGN_BIN}" --verify --strict --deep "${APP_PATH}" >/dev/null 2>&1; then
            echo "[状态] codesign --verify --strict --deep: PASS"
        else
            echo "[状态] codesign --verify --strict --deep: FAIL (建议重新签名)"
        fi
    else
        echo "[检查] 未找到目标应用: ${APP_PATH}"
    fi

    if has_local_identity; then
        echo "[证书] 已在本机钥匙串检测到有效代码签名证书: \"${CERT_NAME}\""
    else
        echo "[证书] 尚未创建本机代码签名证书: \"${CERT_NAME}\""
    fi
    exit 0
fi

if [[ ! -d "${APP_PATH}" ]]; then
    cat >&2 <<EOF
错误: 未找到 ${APP_PATH}
提示: 请先在访达（Finder）或 DMG 窗口中把 Torus.app 拖入「应用程序（Applications）」文件夹，再重新运行本命令。
Hint: Please drag Torus.app into /Applications first, or pass a custom path:
  bash $(basename "$0") /path/to/Torus.app
EOF
    exit 1
fi

echo "==> [1/6] 检查并退出正在运行的 Torus 进程..."
if "${PGREP_BIN}" -x Torus >/dev/null 2>&1; then
    "${OSASCRIPT_BIN}" -e 'tell application "Torus" to quit' >/dev/null 2>&1 || true
    for _ in 1 2 3 4; do
        if ! "${PGREP_BIN}" -x Torus >/dev/null 2>&1; then
            break
        fi
        sleep 0.5
    done
    if "${PGREP_BIN}" -x Torus >/dev/null 2>&1; then
        "${PKILL_BIN}" -x Torus >/dev/null 2>&1 || true
        sleep 0.5
    fi
fi

echo "==> [2/6] 清理系统下载隔离标记 (com.apple.quarantine)..."
"${XATTR_BIN}" -cr "${APP_PATH}"

USER_KEYCHAIN="$("${SECURITY_BIN}" default-keychain -d user | tr -d ' "')"
[[ -n "${USER_KEYCHAIN}" && -f "${USER_KEYCHAIN}" ]] || fail "无法定位当前用户的登录钥匙串 / Could not resolve user default keychain."

echo "==> [3/6] 检查本机固定代码签名证书 \"${CERT_NAME}\"..."
if has_local_identity; then
    echo "    已检测到现成本地证书 \"${CERT_NAME}\"，将直接复用（覆盖升级后定位/蓝牙/辅助功能授权会保留）。"
else
    echo "    首次使用：正在为你的这台 Mac 生成 10 年期「仅代码签名」本地证书..."
    echo "    提示：下一步系统会弹出一次密码或触控 ID 确认框，用于信任本机自签证书。"

    TMP_DIR="$(mktemp -d)"
    trap 'rm -rf "${TMP_DIR}"' EXIT

    cat > "${TMP_DIR}/cert.cnf" <<EOF
[req]
distinguished_name = dn
x509_extensions = v3_codesign
prompt = no

[dn]
CN = ${CERT_NAME}
O = Torus Local

[v3_codesign]
basicConstraints = critical, CA:false
keyUsage = critical, digitalSignature
extendedKeyUsage = critical, codeSigning
EOF

    "${OPENSSL_BIN}" req -x509 -newkey rsa:2048 -nodes \
        -keyout "${TMP_DIR}/key.pem" \
        -out "${TMP_DIR}/cert.pem" \
        -days 3650 \
        -config "${TMP_DIR}/cert.cnf" >/dev/null 2>&1

    "${OPENSSL_BIN}" x509 -in "${TMP_DIR}/cert.pem" -outform DER -out "${TMP_DIR}/cert.cer"

    P12_PASS="$("${OPENSSL_BIN}" rand -hex 16)"
    "${OPENSSL_BIN}" pkcs12 -export \
        -out "${TMP_DIR}/cert.p12" \
        -inkey "${TMP_DIR}/key.pem" \
        -in "${TMP_DIR}/cert.pem" \
        -passout "pass:${P12_PASS}"

    "${SECURITY_BIN}" import "${TMP_DIR}/cert.p12" \
        -k "${USER_KEYCHAIN}" \
        -P "${P12_PASS}" \
        -T "${CODESIGN_BIN}" \
        -T "${SECURITY_BIN}" >/dev/null

    "${SECURITY_BIN}" add-trusted-cert \
        -r trustRoot \
        -p codeSign \
        -k "${USER_KEYCHAIN}" \
        "${TMP_DIR}/cert.cer"

    if ! has_local_identity; then
        fail "证书导入完成，但在钥匙串中未检测到可用的 \"${CERT_NAME}\" 代码签名身份，请检查信任弹窗是否点击了「更新设置/允许」。"
    fi
    echo "    本地证书 \"${CERT_NAME}\" 创建并信任成功。"
fi

echo "==> [4/6] 由内向外对应用及内嵌组件执行固定签名..."
SPARKLE_DIR="${APP_PATH}/Contents/Frameworks/Sparkle.framework"
if [[ -d "${SPARKLE_DIR}" ]]; then
    while IFS= read -r nested; do
        [[ -n "${nested}" ]] || continue
        "${CODESIGN_BIN}" --force --sign "${CERT_NAME}" "${nested}"
    done < <(find "${SPARKLE_DIR}" -type d \( -name "*.xpc" -o -name "*.app" \) | sort -r)

    if [[ -f "${SPARKLE_DIR}/Versions/B/Autoupdate" ]]; then
        "${CODESIGN_BIN}" --force --sign "${CERT_NAME}" "${SPARKLE_DIR}/Versions/B/Autoupdate"
    fi
    "${CODESIGN_BIN}" --force --sign "${CERT_NAME}" "${SPARKLE_DIR}"
fi

HELPER_BIN="${APP_PATH}/Contents/Library/LaunchServices/TorusPowerHelper"
if [[ -f "${HELPER_BIN}" ]]; then
    "${CODESIGN_BIN}" --force --sign "${CERT_NAME}" "${HELPER_BIN}"
fi

"${CODESIGN_BIN}" --force --preserve-metadata=entitlements --sign "${CERT_NAME}" "${APP_PATH}"

echo "==> [5/6] 校验完整签名树与 Entitlements..."
"${CODESIGN_BIN}" --verify --strict --deep "${APP_PATH}"
print_app_signature_summary "${APP_PATH}"

if [[ "${NO_LAUNCH}" == "0" ]]; then
    echo "==> [6/6] 正在启动 Torus..."
    "${OPEN_BIN}" "${APP_PATH}"
else
    echo "==> [6/6] 已跳过自动启动 (--no-launch)。"
fi

echo ""
echo "完成：Torus 已使用本机固定证书 \"${CERT_NAME}\" 完成签名并校验通过。"
echo "以后覆盖安装新版后，只需再次运行本命令一次，定位/蓝牙/辅助功能授权即可继续保留。"
