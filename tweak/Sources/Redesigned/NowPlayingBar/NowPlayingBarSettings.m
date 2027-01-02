// The now playing bar's rows of the redesign, the Mini player section of the Player page
// (Redesigned/Player/PlayerSettings.m puts them there).
#import "Core/SGCore.h"
#import "Settings/SGModPage.h"
#import "Redesigned/Navbar/Navbar.h"
#import "NowPlayingBar.h"

// Spotify's own flag for the bar's save button, forced off: Spotify leaves the button out.
static SGModRow *likeRow(void) {
    SGModRow *row = SGKillRow(@"Кнопка «Нравится»", @"ios-feature-nowplayingbar.add_button");
    row.inverted = YES;
    return row;
}

NSArray<SGModRow *> *SGRNowPlayingBarRows(void) {
    if (SGRClassicTabBar()) {
        return @[
            SGSwitchRow(@"Music controls", @"Play and Next on the mini player. Hold Next to save.", SGRKeyMusicTransport),
            SGShownRow(@"Кнопка устройства", nil, SGRHideBarConnect),
            likeRow(),
        ];
    }
    // The tab bar reads the switch as each scroll goes; a bar minimized when it goes off grows back at once.
    SGModRow *minimize = SGSwitchRow(@"Apple Music style", @"Between two tabs as a page scrolls down", SGRKeyNavbarMinimize);
    minimize.changed = ^(BOOL on) {
        if (!on) SGRSetTabBarMinimized(NO, NO);
        SGRRefreshTabBar();
    };
    // The capsule bar (iOS < 26) only: the glass bar always comes back as the page is scrolled up.
    SGModRow *expandOnUp = SGRLegacyTabBarOn() ? SGOptionRow(@"Expand on scroll up", @"Off: only at the top of the page or on a tap on a tab", SGRKeyNavbarExpandOnScrollUp) : nil;
    expandOnUp.waitsOn = SGRKeyNavbarMinimize;
    SGModRow *inlineConnect = SGOptionRow(@"Device button", @"Kept on the bar between the tabs", SGRKeyBarInlineConnect);
    inlineConnect.waitsOn = SGRKeyNavbarMinimize;
    NSMutableArray<SGModRow *> *rows = [NSMutableArray arrayWithObject:minimize];
    if (expandOnUp) [rows addObject:expandOnUp];
    [rows addObjectsFromArray:@[
        inlineConnect,
        SGShownRow(@"Кнопка устройства", @"On the full now playing bar", SGRHideBarConnect),
        likeRow(),
    ]];
    return rows;
}
