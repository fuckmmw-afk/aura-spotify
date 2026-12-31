// Original Aura contributions © 2026 fuckmmw. See /NOTICE for the GPL v3 §7(b) attribution term.
#import <Foundation/Foundation.h>

// SoundCloud's parts, each behind a flag (NSUserDefaults "spotcloud.feature.<name>") and a crash guard: one that was
// starting when the app died three launches in a row stays off until it is switched on again (UI/SPCSettings.m).
// Mixing into Spotify's own results is off until switched on, the others are on.
typedef NS_ENUM(NSInteger, SPCFeature) {
    SPCFeatureSearch,
    SPCFeaturePlayback,
    SPCFeaturePrefetch,
    SPCFeatureCount
};

NSString *SPCFeatureName(SPCFeature feature);
BOOL SPCFeatureEnabled(SPCFeature feature);
void SPCFeatureSetEnabled(SPCFeature feature, BOOL enabled);
// Runs `start` when the feature is on and not quarantined, catching Objective-C exceptions; YES if it ran.
BOOL SPCFeatureStart(SPCFeature feature, void (^start)(void));
// Called once the app has stayed up long enough: clears the launch markers.
void SPCFeaturesLaunchSucceeded(void);
// Runs `block`, catching Objective-C exceptions and logging them against the feature instead of crashing.
void SPCGuard(SPCFeature feature, NSString *what, void (^block)(void));
