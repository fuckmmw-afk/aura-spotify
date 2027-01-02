// The mod's own pages under the redesign, iOS < 26: Mod Settings and every
// pushed SGPage when Legacy Glass is enabled (Pages/PageBar.m).
//
// Tree: the page is a UITableView the size of the screen on #000000, directly on the SPNavigationController's
// stack (no hosting controller), so the list already runs under the bar. Over it the navigation controller's blur
// (a plain 390x91 view holding a UIVisualEffectView), then SPNavigationBar with Back, the title and an
// empty trailing stack. So the blur goes and Back is pinned to the page as a glass circle; the page draws its title
// itself, large and then small (Settings/SGPage.m), so the bar's is left empty. There is no ⋯ to carry.
//
// The page is the mod's own, so it dresses its own bar (SGDressPageBar, called from SGPage's passes) instead of
// being found by a hook on Spotify's controllers.
//
// The page is a table, so the glass Back is a subview of what scrolls; SGPage calls SGPlacePageBar as the table
// moves, which only puts the circle back at the top of the screen (SGRPlacePinnedBack places it from the window).
//
// A page presented in a stack of its own (SGShowPage's fallback, the pickers, the lyrics style sheet) has no
// SPNavigationBar and is left as it is.
// Threading: main thread only.
#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Redesigned/Kit/SGRMusic.h"
#import "Settings/SGModPage.h"
#import "Pages.h"

static BOOL onSpotifyStack(UIViewController *page) {
    static Class stack;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ stack = NSClassFromString(@"SPNavigationController"); });
    return stack && [page.navigationController isKindOfClass:stack];
}

static BOOL redesignBars(UIViewController *page) {
    if (!SGRedesignedUI() || !SGBelowiOS26()) return NO;
    if (![page isKindOfClass:SGPage.class]) return NO;
    // A page with buttons or a search field of its own in the bar keeps the bar.
    UINavigationItem *item = page.navigationItem;
    return !item.rightBarButtonItems.count && !item.leftBarButtonItems.count && !item.searchController && !item.titleView;
}

BOOL SGPageOwnsBar(UIViewController *page) {
    return redesignBars(page) && onSpotifyStack(page);
}

void SGDressPageBar(UIViewController *page) {
    if (!redesignBars(page) || !onSpotifyStack(page)) return;
    // Per-item appearance is installed before the first scroll-edge pass;
    // the shared bar code also masks UIKit's background if it is recreated.
    if (SGUseLegacyGlass()) SGRClearPageNavigationAppearance(page);
    SGRDressBarPageBackOnly(page);
    UIView *back = SGRPinnedBackIn(page.viewIfLoaded);
    // Over the fade the page draws at the top of the screen.
    if (back.layer.zPosition < 8) back.layer.zPosition = 8;
    SGRLightControl(back);
}

void SGPlacePageBar(UIViewController *page) {
    if (!redesignBars(page) || !onSpotifyStack(page)) return;
    SGRPlacePinnedBack(page.viewIfLoaded);
}

void SGUndressPageBar(UIViewController *page) {
    if (!redesignBars(page) || !onSpotifyStack(page)) return;
    SGRUndressBarPage(page);
}

%ctor {
    if (!SGRedesignedUI()) return;
    if (!SGBelowiOS26()) return;
    // From the bar's passes as well: UIKit makes its Back and title again after the page's pass.
    SGRDressBarPagesFound(^UIViewController *(UINavigationController *navigation) {
        UIViewController *top = navigation.topViewController;
        return redesignBars(top) && onSpotifyStack(top) ? top : nil;
    }, SGRBarStyleBackOnly);
}
