// Original Aura contributions © 2026 fuckmmw. See /NOTICE for the GPL v3 §7(b) attribution term.
// Aura: on-device AI effects for the redesigned player (Sources/Aura): the 3D cover, the Fill background, the theme from
// the cover, the typewriter's lyrics and the lock screen's flight. All of the rest of the mod it uses comes through
// Core/AUHost.h.
#import <UIKit/UIKit.h>

// Where the models live ("https://host/aura/models"), given at build time from a GitHub secret.
#ifndef AURA_MODELS_URL
#define AURA_MODELS_URL ""
#endif

NS_ASSUME_NONNULL_BEGIN

#pragma mark - log

// One line to the mod's own log (Core/SGLog.h, "aura: ..."), which a report from the phone carries.
void AULog(NSString *format, ...) NS_FORMAT_FUNCTION(1, 2);

#pragma mark - settings

#define AUKeyTheme @"aura.theme"                 // on until switched off
#define AUKeyThemeScope @"aura.theme.scope"      // 0 everywhere, 1 the player only
#define AUKeyThemeStrength @"aura.theme.strength"
#define AUKeyDepth @"aura.depth"
#define AUKeyDepthStrength @"aura.depth.strength"
#define AUKeyCutout @"aura.cutout"                // (retired)
#define AUKeyPopOut @"aura.popout"                // off until switched on: the objects step out of the cover's frame
#define AUKeyCutoutObjects @"aura.cutout.objects" // (retired)
#define AUKeyScenePeopleOnly @"aura.scene.peopleOnly" // off: every subject on the cover gets a layer
#define AUKeyUpscale @"aura.upscale"
#define AUKeyMotionMode @"aura.motion"            // 0 the 3D scene, 1 the whole picture as one layer

BOOL AUEnabled(NSString *key);   // unset is on
BOOL AUFlag(NSString *key);      // unset is off
double AUNumber(NSString *key, double fallback);
void AUSetNumber(NSString *key, double value);
NSInteger AUInteger(NSString *key, NSInteger fallback);
// Posted on the main queue when one of Aura's settings changed.
extern NSNotificationName const AUSettingsDidChangeNotification;
void AUSettingsChanged(void);

#pragma mark - system

void AUSystemStart(void);
// Only when "Пауза при перегреве" is on (off by default) and the thermal state is serious or critical: then no
// parallax and no background work but the palette.
#define AUKeyThermalPause @"aura.thermalPause"
BOOL AUThrottled(void);
extern NSNotificationName const AUThrottleDidChangeNotification;
uint64_t AUFootprint(void);       // the process's physical footprint, bytes
uint64_t AUPeakFootprint(void);   // the highest seen since launch
NSString *AUBytes(uint64_t bytes);
NSString *AUThermalName(void);

#pragma mark - stats

double AUNowMs(void);
void AUStatRecord(NSString *name, double ms);
NSString *AUStatText(NSString *name);   // "31 мс (ср. 28, n=12)" or "—"
// Frames the parallax drew, counted for the minute's telemetry line.
void AUCountFrame(void);

#pragma mark - helpers

NSString *AUSHA1(NSString *string);

NS_ASSUME_NONNULL_END
