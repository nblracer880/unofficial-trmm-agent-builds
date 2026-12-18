#!/usr/bin/env bash
#
# Unofficial Tactical RMM Linux Agent
# Agent download and integrity verification
#

set -euo pipefail

VERSION="2.12.0"
REPO="nblracer880/unofficial-trmm-agent-builds"
BASE_URL="https://github.com/${REPO}/releases/download/v${VERSION}"

if [[ "$(uname -s)" != "Linux" ]]; then
    echo "ERROR: This script requires Linux."
    exit 1
fi

case "$(uname -m)" in
    x86_64)
        ARCH="amd64"
        SHA256="3f657238ddb4265b2d4f7e3fa30bc357824d0a65e389ef6ba855f9479b9c47b1"
        ;;
    aarch64|arm64)
        ARCH="arm64"
        SHA256="13e0f7ed98c6a7860044c93593b28c05ee75a81743ca67933f5d4622ed31d1ec"
        ;;
    *)
        echo "ERROR: Unsupported architecture."
        exit 1
        ;;
esac

for CMD in curl sha256sum; do
    if ! command -v "$CMD" >/dev/null 2>&1; then
        echo "ERROR: Missing dependency: $CMD"
        exit 1
    fi
done

BINARY="rmmagent-linux-${ARCH}-v${VERSION}"
DEST="${1:-$PWD}"

mkdir -p "$DEST"

TMP="$(mktemp)"
trap 'rm -f "$TMP"' EXIT

echo "===== Tactical RMM Agent ====="
echo "Version:      $VERSION"
echo "Architecture: $ARCH"
echo "Destination:  $DEST"
echo

curl --fail --location --show-error \
    --proto '=https' \
    --output "$TMP" \
    "$BASE_URL/$BINARY"

echo "===== Verifying SHA256 ====="

printf '%s  %s\n' "$SHA256" "$TMP" | sha256sum -c -

install -m 0755 "$TMP" "$DEST/$BINARY"

echo
echo "SUCCESS: Agent downloaded and verified."
echo "Binary: $DEST/$BINARY"
