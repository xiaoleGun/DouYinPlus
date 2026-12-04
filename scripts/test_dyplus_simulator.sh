#!/bin/zsh
# Build actual settings/core code for an isolated simulator app, never inject into Aweme.
set -euo pipefail
cd "${0:A:h:h}"
dyplus_output=$(mktemp -d /private/tmp/dyplus-regression.XXXXXX)
dyplus_bundle="$dyplus_output/DYPlusPreview.app"
mkdir -p "$dyplus_bundle"
cp tests/DYPlus/DYPlusPreviewInfo.plist "$dyplus_bundle/Info.plist"
cp tests/DYPlus/Fixtures/contrast-video.mp4 "$dyplus_bundle/contrast-video.mp4"
xcrun --sdk iphonesimulator clang -target arm64-apple-ios15.0-simulator \
  -fobjc-arc -Wall -Werror -DDYPLUS_RELEASE_BUILD=1 -Wno-deprecated-declarations -Wno-incomplete-implementation \
  -Wno-objc-protocol-method-implementation -Wno-protocol -Wno-unused-function \
  -framework UIKit -framework Foundation -framework CoreGraphics -framework QuartzCore -framework Photos -framework ImageIO -framework Metal -framework AVFoundation \
  -I Sources/DYPlus \
  tests/DYPlus/DYPlusPreviewMain.m tests/DYPlus/DYPlusPreviewHostStubs.m tests/DYPlus/DYPlusCoreRegression.m tests/DYPlus/DYPlusCrashRetentionRegression.m tests/DYPlus/DYPlusRemoteHandlerRegression.m tests/DYPlus/DYPlusLayoutRegression.m tests/DYPlus/DYPlusCommentForegroundRegression.m tests/DYPlus/DYPlusNotificationRegression.m Sources/DYPlus/Settings/*.m \
  Sources/DYPlus/Core/Runtime/DYPlusRuntime.m Sources/DYPlus/Core/UI/DYPlusColorParser.m Sources/DYPlus/Core/Network/DYPlusRemoteConfiguration.m Sources/DYPlus/Core/Storage/DYPlusSettingsArchive.m Sources/DYPlus/Core/Configuration/DYPlusConfigurationCache.m \
  Sources/DYPlus/Core/Utilities/DYPlusUtils.m Sources/DYPlus/Core/Configuration/DYPlusUtilsConfig.m Sources/DYPlus/Core/UI/DYPlusUtilsTraversal.m \
  Sources/DYPlus/Core/UI/DYPlusTheme.m Sources/DYPlus/Core/Storage/DYPlusPaths.m Sources/DYPlus/Services/Preferences/DYPlusSwitchManager.m \
  Sources/DYPlus/Core/UI/DYPlusUIContext.m \
  Sources/DYPlus/Core/UI/DYPlusGlass.m \
  Sources/DYPlus/Core/Network/DYPlusDownloadResponse.m \
  Sources/DYPlus/Diagnostics/DYPlusCrashCatcher.m Sources/DYPlus/Diagnostics/DYPlusUILog.m \
  -o "$dyplus_bundle/DYPlusPreview" > "$dyplus_output/build.log" 2>&1 || { sed -n '1,160p' "$dyplus_output/build.log"; exit 1; }
printf 'Preview bundle: %s\n' "$dyplus_bundle"
if (( $# > 0 )); then
  dyplus_simulator="$1"
  dyplus_launch() {
    local dyplus_log="$1"
    shift
    local dyplus_attempt
    for dyplus_attempt in 1 2 3; do
      if xcrun simctl launch --terminate-running-process --console "$dyplus_simulator" com.xiaolegun.dyplus.settings-preview "$@" > "$dyplus_log" 2>&1; then return 0; fi
      if ! rg -q 'Unable to establish FIFO' "$dyplus_log"; then cat "$dyplus_log"; return 1; fi
      sleep 0.3
    done
    cat "$dyplus_log"
    return 17
  }
  xcrun simctl install "$1" "$dyplus_bundle"
  dyplus_launch "$dyplus_output/tests.log" test
  sed -n '/CORE SUMMARY/p' "$dyplus_output/tests.log"
  sed -n '/UI SUMMARY/p' "$dyplus_output/tests.log"
  sed -n '/LAYOUT SUMMARY/p' "$dyplus_output/tests.log"
  sed -n '/COMMENT FOREGROUND SUMMARY/p' "$dyplus_output/tests.log"
  sed -n '/NOTIFICATION SUMMARY/p' "$dyplus_output/tests.log"
  sed -n '/REMOTE HANDLERS/p' "$dyplus_output/tests.log"
  if ! grep -q 'CORE SUMMARY: .* PASS, 0 FAIL' "$dyplus_output/tests.log"; then
    tail -n 80 "$dyplus_output/tests.log"
    exit 1
  fi
  if ! grep -q 'REMOTE HANDLERS: 6 PASS, 0 FAIL' "$dyplus_output/tests.log"; then
    tail -n 80 "$dyplus_output/tests.log"
    exit 1
  fi
  printf 'Test log: %s\n' "$dyplus_output/tests.log"
  dyplus_launch "$dyplus_output/path-seed.log" seed-path-migration
  dyplus_launch "$dyplus_output/path-test.log" verify-path-migration
  if ! grep -q 'PATH MIGRATION: PASS' "$dyplus_output/path-test.log"; then
    tail -n 80 "$dyplus_output/path-test.log"
    exit 1
  fi
  printf 'Path migration: PASS\n'
  dyplus_launch "$dyplus_output/ui-log-test.log" ui-log-test
  if ! grep -q 'UI LOG RING: PASS' "$dyplus_output/ui-log-test.log"; then
    tail -n 80 "$dyplus_output/ui-log-test.log"
    exit 1
  fi
  sed -n '/UI LOG RING:/p' "$dyplus_output/ui-log-test.log"
  dyplus_launch "$dyplus_output/ui-stall-test.log" ui-stall-test
  if ! grep -q 'UI STALL CAPTURE: PASS' "$dyplus_output/ui-stall-test.log"; then
    tail -n 80 "$dyplus_output/ui-stall-test.log"
    exit 1
  fi
  sed -n '/UI STALL CAPTURE:/p' "$dyplus_output/ui-stall-test.log"
  dyplus_launch "$dyplus_output/retention-seed.log" seed-retention
  dyplus_launch "$dyplus_output/retention-test.log" verify-retention
  if ! grep -q 'CRASH RETENTION: PASS' "$dyplus_output/retention-test.log"; then
    tail -n 80 "$dyplus_output/retention-test.log"
    exit 1
  fi
  printf 'Crash retention: PASS\n'
  dyplus_launch "$dyplus_output/sheet-test.log" sheet-test
  if ! grep -q 'SHEET SUMMARY: 13 PASS, 0 FAIL' "$dyplus_output/sheet-test.log"; then
    tail -n 80 "$dyplus_output/sheet-test.log"
    exit 1
  fi
  sed -n '/SHEET SUMMARY/p' "$dyplus_output/sheet-test.log"
  dyplus_launch "$dyplus_output/fade-test.log" contrast-light fade-test
  if ! grep -q 'NATIVE FOREGROUND FADE: PASS' "$dyplus_output/fade-test.log"; then
    tail -n 80 "$dyplus_output/fade-test.log"
    exit 1
  fi
  sed -n '/NATIVE FOREGROUND FADE:/p' "$dyplus_output/fade-test.log"
fi
