// Original Aura contributions © 2026 fuckmmw. See /NOTICE for the GPL v3 §7(b) attribution term.
// SoundCloud's start (SpotCloud.h).
#import "SpotCloud/SpotCloud.h"
#import "SpotCloud/Core/SPCFeatures.h"
#import "SpotCloud/Core/SPCLog.h"
#import "Core/SGCore.h"

static BOOL sg_running;

BOOL SPCRunning(void) {
    return sg_running;
}

BOOL SPCStandaloneLoaded(void) {
    // Two of its classes by name: a signer may have renamed the file.
    return NSClassFromString(@"SCStreamJob") && NSClassFromString(@"SCLibrary");
}

%ctor {
    if (!SGEnabled(SPCKeyOn)) return;
    if (SPCStandaloneLoaded()) {
        SPCLog(@"start", @"the stand-alone SpotCloud is injected too, the built-in one rests");
        return;
    }
    sg_running = YES;
    SPCGuard(SPCFeatureSearch, @"start", ^{ SPCSearchHookStart(); });
    SPCFeatureStart(SPCFeaturePlayback, ^{ SPCPlaybackHookStart(); });
    if (SGEnabled(SPCKeyTabs)) SPCGuard(SPCFeatureSearch, @"tabs", ^{ SPCSearchPaneStart(); });
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 8 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{ SPCFeaturesLaunchSucceeded(); });
}
