#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

echo "==> [1/3] Compiling & Running TorusHardwareBridge C Unit Tests..."
mkdir -p .build/c-tests

EXTRA_LDFLAGS=()
if [[ "$(uname -s)" == "Darwin" ]]; then
    EXTRA_LDFLAGS=(-framework CoreFoundation -framework IOKit)
fi

cc -Wall -Wextra -Werror -Wno-nullability-completeness \
    -I Sources/TorusHardwareBridge/include \
    Sources/TorusHardwareBridge/*.c \
    Tests/TorusHardwareBridgeCTests/test_hardware_bridge.c \
    "${EXTRA_LDFLAGS[@]}" \
    -o .build/c-tests/test_hardware_bridge
./.build/c-tests/test_hardware_bridge

if command -v swift >/dev/null 2>&1; then
    echo "==> [2/3] Running Swift 6 Package Build & XCTest Suite..."
    SWIFT_TEST_FLAGS="${SWIFT_TEST_FLAGS:---disable-sandbox}"
    # shellcheck disable=SC2086
    swift test ${SWIFT_TEST_FLAGS}
else
    echo "==> [2/3] Swift toolchain not present in current container; C bridge tests passed, Swift sources ready for macOS Xcode 16+ / Swift 6."
fi

echo "==> [3/3] Verification completed successfully."
