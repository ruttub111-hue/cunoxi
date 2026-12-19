#!/bin/bash
set -euo pipefail

python3 scripts/check-resources.py

# Pick an installed, available iPhone rather than relying on a particular model name.
DEVICE_ID=$(xcrun simctl list devices available -j | python3 -c '
import json, sys
devices = json.load(sys.stdin)["devices"]
for runtime, entries in devices.items():
    if ".iOS-" not in runtime:
        continue
    for device in entries:
        if device.get("isAvailable") and "iPhone" in device["name"]:
            print(device["udid"])
            sys.exit(0)
sys.exit("No available iPhone simulator")
')

xcrun simctl bootstatus "$DEVICE_ID" -b
mkdir -p build
RESULT_BUNDLE="build/TestResults-$(date -u +%Y%m%dT%H%M%SZ).xcresult"

xcodebuild test \
  -project TendiesMaker.xcodeproj \
  -scheme TendiesMaker \
  -destination "platform=iOS Simulator,id=$DEVICE_ID" \
  -configuration Debug \
  -derivedDataPath build/Simulator \
  -parallel-testing-enabled NO \
  -resultBundlePath "$RESULT_BUNDLE" \
  CODE_SIGNING_ALLOWED=NO 2>&1 | tee build/test-ios.log
