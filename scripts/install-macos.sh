#!/usr/bin/env bash
#
# Unofficial Tactical RMM macOS Agent
# Agent download and integrity verification
#

set -euo pipefail

VERSION="2.12.0"
REPO="nblracer880/unofficial-trmm-agent-builds"
BASE_URL="https://github.com/${REPO}/releases/download/v${VERSION}"

if [[ "$(uname -s)" != "Darwin" ]]; then
    echo "ERROR: This script requires macOS."
    exit 1
fi

case "$(uname -m)" in
    arm64)
        ARCH="arm64"
        SHA256="3ef0b24b26b0a279e1736cd7c9601b5895d9a9b5eafbf0b8288c581f6faf905f"
        ;;
    x86_64)
        ARCH="amd64"
        SHA256="b1487d5db5a91d95a923b7b73498d1971fdb3f26f3bcc27b0b38247b707ebc2a"
        ;;
    *)
        echo "ERROR: Unsupported architecture."
        exit 1
        ;;
esac

for CMD in curl shasum; do
    if ! command -v "$CMD" >/dev/null 2>&1; then
        echo "ERROR: Missing dependency: $CMD"
        exit 1
    fi
done

BINARY="rmmagent-darwin-${ARCH}-v${VERSION}"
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

printf '%s  %s\n' "$SHA256" "$TMP" | shasum -a 256 -c -

install -m 0755 "$TMP" "$DEST/$BINARY"

echo
echo "SUCCESS: Agent downloaded and verified."
echo "Binary: $DEST/$BINARY"
