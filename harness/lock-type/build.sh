#!/bin/bash
# The lock screen's lyrics clips, drawn by the built tweak in the simulator and checked (main.m).
#   harness/lock-type/build.sh <Aura2.dylib built for the phone> <out dir>      (Apple silicon, full Xcode)
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"; DYLIB="$1"; mkdir -p "$2"; OUT="$(cd "$2" && pwd)"
WORK="$(mktemp -d)"; APP="$WORK/LockType.app"; mkdir -p "$APP/Frameworks"
SDK="$(xcrun --sdk iphonesimulator --show-sdk-path)"
CC=(xcrun -sdk iphonesimulator clang -target arm64-apple-ios17.0-simulator -isysroot "$SDK" -fobjc-arc -g -Wno-deprecated-declarations)
"${CC[@]}" -dynamiclib -framework Foundation -install_name @executable_path/Frameworks/shim.dylib -DSG_DRIVER=0 \
  "$ROOT/scripts/sim-shim.m" -o "$APP/Frameworks/shim.dylib"
cp "$DYLIB" "$APP/Frameworks/Aura2.dylib"
vtool -set-build-version 7 16.0 26.0 -replace -output "$APP/Frameworks/Aura2.dylib" "$APP/Frameworks/Aura2.dylib"
install_name_tool -change @rpath/CydiaSubstrate.framework/CydiaSubstrate @executable_path/Frameworks/shim.dylib "$APP/Frameworks/Aura2.dylib"
"${CC[@]}" -I"$ROOT/tweak/Sources" "$ROOT/harness/lock-type/main.m" "$ROOT/harness/scene.m" \
  -framework UIKit -framework Foundation -framework CoreGraphics -framework AVFoundation -framework CoreMedia -framework CoreVideo \
  "$APP/Frameworks/shim.dylib" "$APP/Frameworks/Aura2.dylib" -Wl,-rpath,@executable_path/Frameworks -o "$APP/LockType"
cat > "$APP/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>LockType</string>
<key>CFBundleIdentifier</key><string>aura.harness.LockType</string>
<key>CFBundleName</key><string>LockType</string>
<key>CFBundleVersion</key><string>1</string>
<key>CFBundleShortVersionString</key><string>9.1.94</string>
<key>UILaunchScreen</key><dict/>
<key>UIApplicationSceneManifest</key><dict>
  <key>UIApplicationSupportsMultipleScenes</key><false/>
  <key>UISceneConfigurations</key><dict><key>UIWindowSceneSessionRoleApplication</key><array><dict>
    <key>UISceneConfigurationName</key><string>Default</string>
    <key>UISceneDelegateClassName</key><string>SGRHarnessScene</string>
  </dict></array></dict>
</dict></dict></plist>
PLIST
codesign -f -s - "$APP"/Frameworks/*.dylib "$APP"

TYPE=com.apple.CoreSimulator.SimDeviceType.iPhone-17-Pro
RUNTIME="$(xcrun simctl list runtimes -j | python3 -I -c '
import json, sys
print([r for r in json.load(sys.stdin)["runtimes"] if r["platform"] == "iOS" and r["isAvailable"]
       and any(d["identifier"] == sys.argv[1] for d in r["supportedDeviceTypes"])][-1]["identifier"])' "$TYPE")"
UDID="$(xcrun simctl create LockType "$TYPE" "$RUNTIME")"
xcrun simctl bootstatus "$UDID" -b >/dev/null
xcrun simctl install "$UDID" "$APP"
xcrun simctl launch --terminate-running-process --stdout="$OUT/out.txt" --stderr="$OUT/err.txt" "$UDID" aura.harness.LockType
for _ in $(seq 180); do grep -q '^lock-type:' "$OUT/out.txt" 2>/dev/null && break; sleep 2; done
cp -R "$(xcrun simctl get_app_container "$UDID" aura.harness.LockType data)/Documents/clips/." "$OUT/" || true
find ~/Library/Logs/DiagnosticReports -name '*.ips' -newer "$WORK" -exec cp {} "$OUT/" \; 2>/dev/null || true
cat "$OUT/out.txt"; grep "lock type" "$OUT/err.txt" || true
grep -q '^lock-type: all passed' "$OUT/out.txt"
