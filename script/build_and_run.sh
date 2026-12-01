#!/bin/bash
set -euo pipefail
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"
MODE="${1:-run}"
case "$MODE" in run|--verify|--debug|--logs|--telemetry) ;; *) echo "Usage: $0 [--verify|--debug|--logs|--telemetry]" >&2; exit 2;; esac
# Stop only this checkout's app; another checkout may have a running copy.
APP_BUNDLE="$ROOT_DIR/.build/DerivedData/Build/Products/Debug/DDNS.app"
if [[ -d "$APP_BUNDLE" ]]; then
    /usr/bin/pkill -f "^${APP_BUNDLE}/Contents/MacOS/DDNS$" || true
fi
xcodebuild -project DDNS.xcodeproj -scheme DDNS -configuration Debug \
    -toolchain org.swift.643202611191a -destination 'platform=macOS,arch=arm64' \
    -derivedDataPath .build/DerivedData -allowProvisioningUpdates build
case "$MODE" in
    --debug) exec lldb -- "$APP_BUNDLE/Contents/MacOS/DDNS" ;;
    *) /usr/bin/open -n "$APP_BUNDLE" ;;
esac
case "$MODE" in
    --verify)
        for attempt in {1..20}; do
            /usr/bin/pgrep -f "^${APP_BUNDLE}/Contents/MacOS/DDNS$" >/dev/null && exit 0
            sleep 0.25
        done
        echo "DDNS did not remain running." >&2; exit 1 ;;
    --logs) exec /usr/bin/log stream --info --predicate 'process == "DDNS"' ;;
    --telemetry) exec /usr/bin/log stream --info --predicate 'subsystem == "com.fahlsing.DDNS"' ;;
esac
