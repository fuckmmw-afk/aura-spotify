// Original Aura contributions © 2026 fuckmmw. See /NOTICE for the GPL v3 §7(b) attribution term.
// Aura's look is Apple Music on iOS 18, so the system's own controls (switches, sheets, menus, bars Spotify draws with
// UIKit) are asked for their iOS 18 design too: UIDesignRequiresCompatibility, which UIKit reads from the app's
// Info.plist when it starts. An IPA built by Taurus or Vitrine sets it to NO for Liquid Glass, and Spotify itself
// is built with the iOS 27 SDK, so the key is set to YES in the main bundle's info dictionary before UIApplicationMain
// runs. That dictionary is the CFBundle's own and is mutable; NSBundle and CFBundle lookups both read it.
// Caveat: Apple said the key goes away after iOS 26. Where the OS ignores it, UIKit draws glass and only the mod's
// own views keep the iOS 18 look.
#import <Foundation/Foundation.h>
#import "SGUIMode.h"
#import "SGLog.h"

__attribute__((constructor)) static void SGForceClassicDesign(void) {
    if (SGSystemGlass()) return;
    @try {
        id info = NSBundle.mainBundle.infoDictionary;
        if ([info respondsToSelector:@selector(setObject:forKey:)]) {
            id before = [info objectForKey:@"UIDesignRequiresCompatibility"];
            [(NSMutableDictionary *)info setObject:@YES forKey:@"UIDesignRequiresCompatibility"];
            SGLog(@"ui: UIDesignRequiresCompatibility %@ -> YES", before ?: @"unset");
        }
    } @catch (NSException *e) {
        SGLog(@"ui: could not ask for the iOS 18 design: %@", e.reason);
    }
}
