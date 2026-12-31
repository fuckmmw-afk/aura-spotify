// Original Aura contributions © 2026 fuckmmw. See /NOTICE for the GPL v3 §7(b) attribution term.
#import "SPCFeatures.h"
#import "SPCLog.h"

static NSString *const kNames[SPCFeatureCount] = {@"search", @"playback", @"prefetch"};
static const BOOL kDefaults[SPCFeatureCount] = {NO, YES, YES};

NSString *SPCFeatureName(SPCFeature feature) { return feature < SPCFeatureCount ? kNames[feature] : @"?"; }

static NSString *flagKey(SPCFeature f) { return [@"spotcloud.feature." stringByAppendingString:kNames[f]]; }
static NSString *strikeKey(SPCFeature f) { return [@"spotcloud.strikes." stringByAppendingString:kNames[f]]; }

BOOL SPCFeatureEnabled(SPCFeature feature) {
    if (feature >= SPCFeatureCount) return NO;
    id value = [NSUserDefaults.standardUserDefaults objectForKey:flagKey(feature)];
    return value ? [value boolValue] : kDefaults[feature];
}

void SPCFeatureSetEnabled(SPCFeature feature, BOOL enabled) {
    if (feature >= SPCFeatureCount) return;
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    [defaults setBool:enabled forKey:flagKey(feature)];
    if (enabled) [defaults removeObjectForKey:strikeKey(feature)];
}

BOOL SPCFeatureStart(SPCFeature feature, void (^start)(void)) {
    if (!SPCFeatureEnabled(feature)) {
        SPCLog(@"features", @"%@ is off", SPCFeatureName(feature));
        return NO;
    }
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    NSInteger strikes = [defaults integerForKey:strikeKey(feature)];
    if (strikes >= 3) {
        SPCLog(@"features", @"%@ crashed the app on %ld launches in a row; it stays off", SPCFeatureName(feature), (long)strikes);
        [defaults setBool:NO forKey:flagKey(feature)];
        [defaults removeObjectForKey:strikeKey(feature)];
        return NO;
    }
    // Counted as a strike until the launch is known to have survived (SPCFeaturesLaunchSucceeded).
    [defaults setInteger:strikes + 1 forKey:strikeKey(feature)];
    SPCGuard(feature, @"start", ^{ start(); });
    return YES;
}

void SPCFeaturesLaunchSucceeded(void) {
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    for (SPCFeature f = 0; f < SPCFeatureCount; f++) [defaults removeObjectForKey:strikeKey(f)];
    SPCLog(@"features", @"launch survived; crash counters cleared");
}

void SPCGuard(SPCFeature feature, NSString *what, void (^block)(void)) {
    @try {
        block();
    } @catch (NSException *exception) {
        SPCLog(SPCFeatureName(feature), @"%@ failed: %@ %@", what, exception.name, exception.reason);
    }
}
