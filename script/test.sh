#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
exec xcodebuild -project DDNS.xcodeproj -scheme DDNS -configuration Debug \
    -toolchain org.swift.643202611191a -destination 'platform=macOS,arch=arm64' \
    -derivedDataPath .build/DerivedData -allowProvisioningUpdates test "$@"
