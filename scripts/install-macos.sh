#!/usr/bin/env bash
# Interactive installer for the unofficial Tactical RMM agent.
set -euo pipefail
umask 077
VERSION="2.12.0"
REPO="nblracer880/unofficial-trmm-agent-builds"
PLATFORM="darwin"
DEFAULT_TYPE="workstation"
CONFIG=/etc/tacticalagent
AGENT_DIR=/opt/tacticalagent
BIN="$AGENT_DIR/tacticalagent"
UNIT=/etc/systemd/system/tacticalagent.service
PLIST=/Library/LaunchDaemons/tacticalagent.plist

die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }
[[ "$(uname -s)" == "Darwin" ]] || die "This installer requires Darwin."
[[ $EUID -eq 0 ]] || die "Run with sudo bash $0 (or as root)."
case "$(uname -m)" in
    x86_64) ARCH=amd64; SHA256="b1487d5db5a91d95a923b7b73498d1971fdb3f26f3bcc27b0b38247b707ebc2a" ;;
    arm64|aarch64) ARCH=arm64; SHA256="3ef0b24b26b0a279e1736cd7c9601b5895d9a9b5eafbf0b8288c581f6faf905f" ;;
    *) die "Unsupported architecture." ;;
esac
command -v curl >/dev/null || die "curl is required."
if [[ "$PLATFORM" == linux ]]; then
    command -v sha256sum >/dev/null || die "sha256sum is required."
    command -v systemctl >/dev/null || die "systemd is required."
    [[ -d /run/systemd/system ]] || die "systemd is not running."
    if systemctl cat tacticalagent.service >/dev/null 2>&1; then
        die "Existing service detected. Use the upgrade procedure instead."
    fi
else
    command -v shasum >/dev/null || die "shasum is required."
    if launchctl print system/tacticalagent >/dev/null 2>&1; then
        die "Existing launch daemon detected. Use the upgrade procedure instead."
    fi
fi
for path in "$CONFIG" "$AGENT_DIR" "$UNIT" "$PLIST"; do
    if [[ -e "$path" || -L "$path" ]]; then
        die "Existing installation or residual path: $path. Review before retrying."
    fi
done

# Always use the local terminal, even if stdin is redirected.
exec 3<>/dev/tty || die "An interactive terminal is required."
printf '\nTactical RMM agent %s (%s/%s)\n\n' "$VERSION" "$PLATFORM" "$ARCH"
read -r -p 'TRMM API URL (https://api.example.com): ' API <&3
API="${API%/}"
[[ "$API" =~ ^https://[A-Za-z0-9.-]+(:[0-9]+)?$ ]] || die "Enter an HTTPS API base URL."
read -r -p 'Client ID: ' CLIENT <&3
[[ "$CLIENT" =~ ^[1-9][0-9]*$ ]] || die "Client ID must be a positive integer."
read -r -p 'Site ID: ' SITE <&3
[[ "$SITE" =~ ^[1-9][0-9]*$ ]] || die "Site ID must be a positive integer."
read -r -p "Monitoring type [$DEFAULT_TYPE] (server/workstation): " TYPE <&3
TYPE="${TYPE:-$DEFAULT_TYPE}"
[[ "$TYPE" == server || "$TYPE" == workstation ]] || die "Invalid monitoring type."
read -r -s -p 'Enrollment token: ' TOKEN <&3
printf '\n'
[[ -n "$TOKEN" && ! "$TOKEN" =~ [[:space:]] ]] || die "Invalid or empty token."
printf '\nHost: %s\nAPI: %s\nClient: %s | Site: %s | Type: %s\n' "$(hostname)" "$API" "$CLIENT" "$SITE" "$TYPE"
read -r -p 'Install and enroll this machine? [y/N]: ' CONFIRM <&3
case "$CONFIRM" in y|Y|yes|YES) ;; *) echo 'Cancelled.'; exit 0;; esac

TMP=$(mktemp -d)
trap 'unset TOKEN; rm -rf -- "$TMP"' EXIT
ASSET="rmmagent-${PLATFORM}-${ARCH}-v${VERSION}"
FILE="$TMP/$ASSET"
curl --fail --location --show-error --proto '=https' --proto-redir '=https' \
    --output "$FILE" "https://github.com/$REPO/releases/download/v$VERSION/$ASSET"
if [[ "$PLATFORM" == linux ]]; then
    printf '%s  %s\n' "$SHA256" "$FILE" | sha256sum -c -
else
    printf '%s  %s\n' "$SHA256" "$FILE" | shasum -a 256 -c -
fi
chmod 0755 "$FILE"
if [[ "$PLATFORM" == darwin ]]; then
    codesign --verify "$FILE" || die "macOS signature verification failed."
fi
# Use the upstream native enrollment routine; do not disable TLS verification.
# On macOS the native installer may remove a previous MeshCentral installation.
if [[ "$PLATFORM" == darwin ]]; then
    echo 'Note: the upstream macOS installer checks for and may remove old MeshCentral files.'
    read -r -p 'Continue with native macOS installation? [y/N]: ' CONFIRM <&3
    case "$CONFIRM" in y|Y|yes|YES) ;; *) echo 'Cancelled.'; exit 0;; esac
fi
if ! "$FILE" -m install -api "$API" -client-id "$CLIENT" -site-id "$SITE" \
    -agent-type "$TYPE" -auth "$TOKEN" -nomesh -log INFO -logto stdout; then
    die "Enrollment failed. Check TRMM and local files before retrying."
fi
unset TOKEN
[[ -s "$CONFIG" ]] || die "No agent configuration created. Check TRMM before retrying."
chmod 600 "$CONFIG"
if [[ "$PLATFORM" == linux ]]; then
    install -d -m 0755 "$AGENT_DIR"
    install -m 0755 "$FILE" "$BIN"
    cat > "$UNIT" <<'UNIT_EOF'
[Unit]
Description=Tactical RMM Agent
Wants=network-online.target
After=network-online.target

[Service]
Type=simple
User=root
WorkingDirectory=/opt/tacticalagent
ExecStart=/opt/tacticalagent/tacticalagent -m svc
Restart=always
RestartSec=10

[Install]
WantedBy=multi-user.target
UNIT_EOF
    chmod 644 "$UNIT"
    systemctl daemon-reload
    systemctl enable --now tacticalagent.service
    systemctl is-active --quiet tacticalagent.service || die "Service not active; inspect journalctl -u tacticalagent."
else
    [[ -x "$BIN" && -f "$PLIST" ]] || die "Native installer did not create expected files."
    launchctl print system/tacticalagent | grep -q 'state = running' || die "Launch daemon not running; inspect launchctl print system/tacticalagent."
fi
printf '\nSUCCESS: Local agent service is running. Confirm this endpoint is online in TRMM.\n'
