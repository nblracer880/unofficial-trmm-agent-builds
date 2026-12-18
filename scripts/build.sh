#!/usr/bin/env bash

set -euo pipefail

VERSION="${1:?Usage: build.sh <agent-version>}"
VERSION="${VERSION#v}"

BASE="/opt/trmm-build"
SOURCE="$BASE/rmmagent"
RELEASE="$BASE/releases/$VERSION"

if [[ -e "$RELEASE" ]]; then
    echo "ERROR: Release directory already exists."
    exit 1
fi

if [[ ! -d "$SOURCE/.git" ]]; then
    git clone https://github.com/amidaware/rmmagent.git "$SOURCE"
fi

cd "$SOURCE"

if [[ -n "$(git status --porcelain)" ]]; then
    echo "ERROR: Source directory contains local changes."
    exit 1
fi

git fetch origin --tags
git checkout --detach "v$VERSION"

go mod download
go mod verify

mkdir -p "$RELEASE"

for TARGET in linux/amd64 linux/arm64 darwin/amd64 darwin/arm64; do
    OS="${TARGET%/*}"
    ARCH="${TARGET#*/}"

    echo "===== Building $OS/$ARCH ====="

    env CGO_ENABLED=0 GOOS="$OS" GOARCH="$ARCH" \
        go build -ldflags "-s -w" \
        -o "$RELEASE/rmmagent-$OS-$ARCH-v$VERSION" .
done

COMMIT="$(git rev-parse HEAD)"

cp LICENSE.md "$RELEASE/"

git archive \
    --format=tar.gz \
    --prefix="rmmagent-$VERSION/" \
    --output="$RELEASE/rmmagent-v$VERSION-source.tar.gz" \
    "v$VERSION"

cd "$RELEASE"

sha256sum rmmagent-*-v"$VERSION" > SHA256SUMS
sha256sum -c SHA256SUMS

{
    echo "Tactical RMM Agent Build Information"
    echo "Agent Version: $VERSION"
    echo "Build Date: $(date -u +%FT%TZ)"
    echo "Source: https://github.com/amidaware/rmmagent.git"
    echo "Commit: $COMMIT"
    echo "Compiler: $(go version)"
    echo 'Build Flags: CGO_ENABLED=0 -ldflags "-s -w"'
    echo
    cat SHA256SUMS
} > BUILD-INFO.txt

echo "===== BUILD COMPLETE ====="
ls -lh "$RELEASE"
