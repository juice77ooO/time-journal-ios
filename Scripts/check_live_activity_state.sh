#!/bin/zsh
set -euo pipefail
project_root="${0:A:h:h}"
device="${1:?Usage: check_live_activity_state.sh SIMULATOR_UDID}"
build_dir="$(mktemp -d /private/tmp/TimeJournalActivityState.XXXXXX)"
sdk="$(xcrun --sdk iphonesimulator --show-sdk-path)"
architecture="$(uname -m)"
xcrun --sdk iphonesimulator swiftc -sdk "$sdk" -target "$architecture-apple-ios18.0-simulator" \
  "$project_root/Shared/TaskTimerActivityAttributes.swift" \
  "$project_root/Tests/TaskTimerActivityStateChecks.swift" \
  -o "$build_dir/ActivityStateChecks"
xcrun simctl spawn "$device" "$build_dir/ActivityStateChecks"
