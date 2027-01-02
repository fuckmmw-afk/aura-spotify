#!/bin/bash
# Mock pages of Spotify's with the whole tweak loaded, screenshotted in the light theme and in the dark one.
#   harness/light/build.sh <Aura2.dylib built for the phone> <out dir> [all|pages|settings|details|quick|lyrics]      (Apple silicon, full Xcode)
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"; DYLIB="$1"; WHAT="${3:-all}"; mkdir -p "$2"; OUT="$(cd "$2" && pwd)"
WORK="$(mktemp -d)"
SDK="$(xcrun --sdk iphonesimulator --show-sdk-path)"
CC=(xcrun -sdk iphonesimulator clang -target arm64-apple-ios17.0-simulator -isysroot "$SDK" -fobjc-arc -g -Wno-deprecated-declarations)

TYPE=com.apple.CoreSimulator.SimDeviceType.iPhone-17-Pro
RUNTIME="$(xcrun simctl list runtimes -j | python3 -I -c '
import json, sys
print([r for r in json.load(sys.stdin)["runtimes"] if r["platform"] == "iOS" and r["isAvailable"]
       and any(d["identifier"] == sys.argv[1] for d in r["supportedDeviceTypes"])][-1]["identifier"])' "$TYPE")"
UDID="$(xcrun simctl create AuraLight "$TYPE" "$RUNTIME")"
echo "$RUNTIME $UDID"
xcrun simctl bootstatus "$UDID" -b >/dev/null

make_app() {   # name sources...
  local name="$1"; shift
  local app="$WORK/$name.app"; mkdir -p "$app/Frameworks"
  "${CC[@]}" -dynamiclib -framework Foundation -install_name @executable_path/Frameworks/shim.dylib -DSG_DRIVER=0 \
    "$ROOT/scripts/sim-shim.m" -o "$app/Frameworks/shim.dylib"
  cp "$DYLIB" "$app/Frameworks/Aura2.dylib"
  vtool -set-build-version 7 16.0 26.0 -replace -output "$app/Frameworks/Aura2.dylib" "$app/Frameworks/Aura2.dylib"
  install_name_tool -change @rpath/CydiaSubstrate.framework/CydiaSubstrate @executable_path/Frameworks/shim.dylib "$app/Frameworks/Aura2.dylib"
  "${CC[@]}" -I"$ROOT/tweak/Sources" "$@" -framework UIKit -framework QuartzCore -framework CoreGraphics -framework Foundation \
    "$app/Frameworks/shim.dylib" "$app/Frameworks/Aura2.dylib" -Wl,-needed_library,"$app/Frameworks/Aura2.dylib" -Wl,-undefined,dynamic_lookup \
    -Wl,-rpath,@executable_path/Frameworks -o "$app/$name"
  cat > "$app/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>$name</string>
<key>CFBundleIdentifier</key><string>aura.harness.$name</string>
<key>CFBundleName</key><string>$name</string>
<key>CFBundleVersion</key><string>1</string>
<key>CFBundleShortVersionString</key><string>9.1.90</string>
<key>UILaunchScreen</key><dict/>
<key>UIApplicationSceneManifest</key><dict>
  <key>UIApplicationSupportsMultipleScenes</key><false/>
  <key>UISceneConfigurations</key><dict><key>UIWindowSceneSessionRoleApplication</key><array><dict>
    <key>UISceneConfigurationName</key><string>Default</string>
    <key>UISceneDelegateClassName</key><string>${SCENE_CLASS:-SGRHarnessScene}</string>
  </dict></array></dict>
</dict></dict></plist>
PLIST
  codesign -f -s - "$app"/Frameworks/*.dylib "$app"
  xcrun simctl install "$UDID" "$app"
}

shot() {   # app picture words...
  local app="$1" picture="$2"; shift 2
  xcrun simctl terminate "$UDID" "aura.harness.$app" 2>/dev/null || true
  xcrun simctl launch --stdout="$OUT/$picture.out.txt" --stderr="$OUT/$picture.txt" "$UDID" "aura.harness.$app" "$@" || true
  sleep "${WAIT:-12}"
  # A page still blank by now is stuck rather than slow: where.
  sample "$app" 1 -file "$OUT/$picture.sample" >/dev/null 2>&1 || true
  xcrun simctl io "$UDID" screenshot "$OUT/$picture.png" || true
}

SCENE="$ROOT/harness/scene.m"
if [ "$WHAT" = quick ]; then
  make_app AuraSettings "$ROOT/harness/light/settings.m" "$SCENE"
  shot AuraSettings settings-warm menu light
  export WAIT=6
  shot AuraSettings scene AUScenePage dark
  shot AuraSettings camera AUCameraPage light scroll=300
  shot AuraSettings player SGPlayerSettingsPage light
  shot AuraSettings gestures SGGesturesSettingsPage dark
  shot AuraSettings flags SGAllFlagsPage light
  shot AuraSettings covers-foot AUDepthPage light scroll=700
  shot AuraSettings covers-layers AUDepthPage light aura.t.surface:0 scroll=300
  shot AuraSettings lock-light AULockScreenPage light
  shot AuraSettings lock-blur AULockScreenPage dark aura.lock:2 spotifyglass.lockscreen.artwork:3 scroll=500
  shot AuraSettings look-light SGAppearancePage light
  shot AuraSettings search menu dark search=размытие
  unset WAIT
elif [ "$WHAT" = lyrics ]; then
  make_app AuraSettings "$ROOT/harness/light/settings.m" "$SCENE"
  FONTS="/System/Library/Fonts/Supplemental"
  TYPED=(SGLyricsSettingsPage aura.poster.on:0 aura.type.on:1 "row=Шрифт, цвет и движение")
  POSTER=(SGLyricsSettingsPage aura.poster.on:1 "row=Шрифт, цвет и размер")
  shot AuraSettings settings-warm menu light
  export WAIT=6
  shot AuraSettings styles SGLyricsSettingsPage light
  shot AuraSettings typed "${TYPED[@]}" dark
  shot AuraSettings typed-cover "${TYPED[@]}" light aura.type.cover:1 scroll=180
  shot AuraSettings typed-serif "${TYPED[@]}" dark aura.type.cover:1 "aura.type.font~system:serif"
  shot AuraSettings typed-own "${TYPED[@]}" dark "import=$FONTS/Comic Sans MS.ttf,$FONTS/Comic Sans MS Bold.ttf,$ROOT/version.txt" "aura.type.font~family:Comic Sans MS"
  shot AuraSettings typed-squeezed "${TYPED[@]}" dark "aura.type.font~family:Georgia" aura.type.font.natural:0 aura.type.font.weight:3
  shot AuraSettings poster "${POSTER[@]}" dark
  shot AuraSettings poster-cover "${POSTER[@]}" light aura.poster.color:3 scroll=180
  shot AuraSettings poster-own "${POSTER[@]}" dark aura.poster.color:3 "import=$FONTS/Comic Sans MS Bold.ttf" "aura.poster.font~family:Comic Sans MS"
  shot AuraSettings poster-natural "${POSTER[@]}" dark aura.poster.font.natural:1 "aura.poster.font~family:Snell Roundhand"
  shot AuraSettings fonts "${TYPED[@]}" light "then=Шрифт" "import=$FONTS/Comic Sans MS.ttf,$FONTS/Herculanum.ttf" "aura.type.font~family:Comic Sans MS"
  shot AuraSettings fonts-phone "${TYPED[@]}" dark "then=Шрифт" scroll=700
  shot AuraSettings lock AULockScreenPage light
  shot AuraSettings search menu dark search=плакат
  shot AuraSettings search-typed menu light search=машинка
  WAIT=9 shot AuraSettings poster-own-later "${POSTER[@]}" dark aura.poster.color:3 "import=$FONTS/Comic Sans MS Bold.ttf" "aura.poster.font~family:Comic Sans MS"
  unset WAIT
fi
if [ "$WHAT" = all ] || [ "$WHAT" = settings ]; then
  make_app AuraSettings "$ROOT/harness/light/settings.m" "$SCENE"
  shot AuraSettings settings-warm menu dark
  export WAIT=6
  for theme in dark light; do
    shot AuraSettings menu-$theme menu $theme
    shot AuraSettings covers-$theme AUDepthPage $theme
    shot AuraSettings covers-foot-$theme AUDepthPage $theme scroll=700
    shot AuraSettings camera-$theme AUCameraPage $theme
    shot AuraSettings color-$theme AUThemePage $theme
    shot AuraSettings lock-$theme AULockScreenPage $theme
    shot AuraSettings lyrics-$theme SGLyricsSettingsPage $theme
    shot AuraSettings look-$theme SGAppearancePage $theme
    shot AuraSettings player-$theme SGPlayerSettingsPage $theme
    shot AuraSettings background-$theme SGPlayerBackgroundPage $theme
  done
  unset WAIT
fi
if [ "$WHAT" = all ] || [ "$WHAT" = details ]; then
  make_app AuraSettings "$ROOT/harness/light/settings.m" "$SCENE"
  shot AuraSettings settings-warm menu light
  export WAIT=5
  shot AuraSettings tilt AUTiltPage dark
  shot AuraSettings fill AUFillPage dark
  shot AuraSettings flight AULockFlightPage light
  shot AuraSettings scene AUScenePage dark
  shot AuraSettings camera-scroll AUCameraPage light scroll=500
  shot AuraSettings background-fill SGPlayerBackgroundPage light spotifyglass.redesign.player.background:7 scroll=300
  shot AuraSettings controls SGPlayerControlsPage light
  shot AuraSettings mini SGPlayerSettingsPage dark "row=Mini player"
  shot AuraSettings sound SGSoundPage light
  shot AuraSettings screens SGScreensPage dark
  shot AuraSettings hand SGHandPage light
  shot AuraSettings system SGSystemPage light
  shot AuraSettings look-foot SGAppearancePage light scroll=700
  shot AuraSettings lyrics-foot SGLyricsSettingsPage light scroll=500
  shot AuraSettings lyrics-display SGLyricsSettingsPage light row=Display
  shot AuraSettings lyrics-translate SGLyricsSettingsPage light row=Translation
  shot AuraSettings lyrics-ai SGLyricsSettingsPage light row=Translation "then=ИИ-переводчик"
  shot AuraSettings lyrics-sources SGLyricsSettingsPage dark row=Sources
  shot AuraSettings gestures SGGesturesSettingsPage light
  shot AuraSettings haptics SGVibrationsSettingsPage light
  shot AuraSettings ads SGAdsSettingsPage light
  shot AuraSettings covers-layers AUDepthPage light aura.t.surface:0 scroll=300
  shot AuraSettings lock-lines AULockScreenPage dark spotifyglass.lockscreen.artwork:4 scroll=200
  shot AuraSettings lock-blur AULockScreenPage light aura.lock:2 spotifyglass.lockscreen.artwork:3 scroll=500
  shot AuraSettings lyrics-typed SGLyricsSettingsPage light aura.poster.on:0 "row=Шрифт, цвет и движение"
  shot AuraSettings lyrics-poster SGLyricsSettingsPage dark aura.poster.on:1 "row=Шрифт, цвет и размер"
  shot AuraSettings lyrics-lines SGLyricsSettingsPage light aura.type.on:0 aura.poster.on:0 "row=Вид строк"
  shot AuraSettings timing AULyricTimingPage light
  shot AuraSettings models AUModelsPage dark
  shot AuraSettings load AUDiagnosticsPage light
  shot AuraSettings search menu dark search=размытие
  shot AuraSettings audio SGDSPSettingsPage light
  shot AuraSettings karaoke SGSingSettingsPage light
  shot AuraSettings mod SGAboutPage light
  shot AuraSettings tabbar SGNavbarPage light
  shot AuraSettings flags SGAllFlagsPage light
  shot AuraSettings whatsnew-dark whatsnew dark
  shot AuraSettings whatsnew-light whatsnew light
  unset WAIT
fi
if [ "$WHAT" = all ] || [ "$WHAT" = pages ]; then
make_app LightLibrary "$ROOT/harness/light/main.m" "$SCENE"
shot LightLibrary library-warm light
shot LightLibrary library-light light
shot LightLibrary library-light-scroll light scroll
shot LightLibrary library-light-filters light filters
shot LightLibrary library-dark dark

theme() {   # a harness that knows nothing of the theme: told before its defaults run
  cat > "$WORK/theme.m" <<'M'
#import <UIKit/UIKit.h>
__weak UIView *sgHarnessLitTab = nil;   // harness/tabbar's
__attribute__((constructor(102))) static void theme(void) {
    BOOL dark = [NSProcessInfo.processInfo.arguments containsObject:@"dark"];
    [NSUserDefaults.standardUserDefaults setBool:YES forKey:@"spotifyglass.redesign"];
    [NSUserDefaults.standardUserDefaults setInteger:dark ? 2 : 1 forKey:@"spotifyglass.redesign.music.theme"];
}
M
}
theme
if make_app LightPlaylist "$ROOT/harness/playlist/main.m" "$SCENE" "$WORK/theme.m"; then
  shot LightPlaylist playlist-warm other
  shot LightPlaylist liked-light liked
  shot LightPlaylist playlist-light other
  shot LightPlaylist liked-dark liked dark
fi
if SCENE_CLASS=SGHarnessScene make_app LightTabBar "$ROOT/harness/tabbar/main.m" "$ROOT/harness/tabbar/touch.m" "$WORK/theme.m"; then
  shot LightTabBar tabbar-warm
  shot LightTabBar tabbar-light
fi
if make_app LightMenus "$ROOT/harness/light/menus.m" "$ROOT/harness/tabbar/touch.m" "$SCENE" "$WORK/theme.m"; then
  shot LightMenus menus-warm menu
  shot LightMenus menu-light menu
  shot LightMenus menu-light-drag menu drag
  shot LightMenus menu-dark menu dark
  shot LightMenus queue-light queue
  shot LightMenus queue-dark queue dark
fi
fi
xcrun simctl spawn "$UDID" log show --last 15m --style compact --predicate 'eventMessage CONTAINS "harness" OR eventMessage CONTAINS "light:" OR eventMessage CONTAINS "redesign"' > "$OUT/log.txt" 2>/dev/null || true
find ~/Library/Logs/DiagnosticReports -name '*.ips' -newer "$WORK" -exec cp {} "$OUT/" \; 2>/dev/null || true
ls -la "$OUT"
