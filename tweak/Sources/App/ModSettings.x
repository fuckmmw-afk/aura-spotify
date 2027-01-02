// Settings: a Mod Settings row at the end of Spotify's settings list opens Aura's own page: its search field, then the
// rows under headings by what they are about. Each thing has one place. Вид: the redesign's switch and the app's own
// screens. Плеер: its background and controls, how the cover moves, its colors. Lyrics: their look and their timing.
// Звук: the effects, Karaoke with Spatial voice on it, AutoMix, the DJ, SoundCloud. Lock screen: what fills it and its
// Live Activity. Управление: vibrations, AirPods, ads, stats. Система: models, load, Labs, every flag, the build. The
// same row leads the side drawer's list (trees/test6.txt), above Your plan, so the page is a tap from
// Home, and holding Home on the tab bar opens it too. The tweaks read the switches when they run, so a
// change shows after Spotify restarts; the tab editor on the Tab bar page applies as soon as the bar lays
// out again.
//
// Tree (trees/settings.txt): SettingsListViewController.view > SettingsListCollectionView of
//   Element_List cells 402x56: 24pt icon at x 12, 13pt white title and 11pt gray subtitle at
//   x 48, 12pt chevron on the right. A pushed page (trees/settings notifications opened.txt) is a
//   UITableView bg #121212: header with an 11pt gray description at (16, 24), 53pt cells with the
#import "Core/SGCore.h"
#import "Shared/Haptics/SGHapticRelay.h"
#import "Settings/SGPage.h"
#import "Settings/SGPageStyle.h"
#import "Settings/SGModPage.h"
#import "ModSearchPage.h"
#import "Native/Home/Home.h"
#import "Redesigned/Home/Home.h"
#import "Redesigned/Library/Library.h"
#import "Shared/AdBlock/AdBlock.h"
#import "Shared/Flags/Flags.h"
#import "Shared/AudioEffects/AudioEffectsPage.h"
#import "Shared/AutoMix/AutoMix.h"
#import "Shared/LiveActivity/LiveActivity.h"
#import "Shared/ListeningStats/ListeningStats.h"
#import "Shared/HeadGestures/HeadGestures.h"
#import "Shared/Player/PlayerSettings.h"
#import "Shared/Sing/Sing.h"
#import "Shared/Haptics/Haptics.h"
#import "App/About/About.h"
#import "App/Onboarding/Onboarding.h"
#import "Redesigned/Album/Album.h"
#import "Redesigned/Artist/Artist.h"
#import "Redesigned/Search/Search.h"
#import "Redesigned/Navbar/Navbar.h"
#import "Redesigned/Kit/SGRMusic.h"
#import "Redesigned/Kit/SGRTokens.h"
#import "Pages.h"
#import "Aura/UI/AUSettings.h"
#import "Aura/UI/AULyricPages.h"
#import "Aura/UI/AUTuningPage.h"
#import "SpotCloud/SpotCloud.h"

static const CGFloat kRowHeight = 56;
static char kRowKey, kInsetKey;

static SGModRow *pageRow(NSString *title, NSString *symbol, UIViewController *(^page)(void)) {
    return SGWithSymbol(SGIndexedPageRow(title, page), symbol);
}

// A page that owns its data rather than rows of SGModPage's: search knows the names of what is on it, and does not build it.
static SGModRow *namedRow(SGModRow *row, NSArray<NSString *> *names) {
    row.searchChildren = NO;
    row.searchAliases = names;
    return row;
}

static SGModRow *when(BOOL (^visible)(void), SGModRow *row) {
    row.visible = visible;
    return row;
}

static SGModRow *reading(SGModRow *row, NSString *(^value)(void)) {
    row.value = value;
    return row;
}

static UIViewController *searchPage(void) {
    return [[SGModPage alloc] initWithTitle:@"Search" intro:SGRestartNote sections:@[
        SGSection(nil, @[SGRSearchCodesRow(), SGRSearchResultColorRow()]),
    ] footer:nil];
}

static UIViewController *modSettingsPage(void) {
    SGCheckForUpdate(NO);
    NSMutableArray<SGModSection *> *sections = [NSMutableArray array];
    // A build the lock screen cannot open leads the page, above the tweaks: it is the one thing here
    // that no switch can put right, and it is worth reading before anything else.
    SGModRow *signing = SGSigningWarningRow();
    NSMutableArray<SGModRow *> *warnings = [NSMutableArray arrayWithArray:SGEnvironmentWarningRows()];
    if (signing) [warnings insertObject:signing atIndex:0];
    [warnings addObjectsFromArray:AUWarningRows()];
    // A free Apple ID's week runs out with no warning from iOS, so its date waits here too, not only under Mod.
    if (SGSigningWeekLong()) [warnings addObject:SGWithSymbol(SGSigningExpiryRow(), @"clock.badge.exclamationmark")];
    // A newer Vitrine Addon inside this build than the one installed: at the top, while it is so. Only the add-on's own
    // answer from SpringBoard makes it so, so only a jailbroken phone with the add-on shows it (SGHapticRelay.h).
    [warnings addObject:when(^BOOL { return SGHapticAddonOutdated(); },
                             SGWithSymbol(SGActionRow(@"Update Vitrine Addon", @"A newer add-on comes with this Vitrine", ^{ SGHapticAddonShareSoon(); }), @"arrow.down.circle"))];
    [sections addObject:SGSection(nil, warnings)];

    // The rows of one look are asked again as Redesigned UI is flipped, so the page shows what the restart brings.
    BOOL (^redesigned)(void) = ^BOOL { return SGRedesignedUIStored(); };
    BOOL (^native)(void) = ^BOOL { return !SGRedesignedUIStored(); };

    [sections addObject:SGSection(@"Вид", @[
        SGRedesignedUIRow(),
        pageRow(@"Appearance", @"paintpalette", ^UIViewController *{ return SGAppearancePage(); }),
        namedRow(pageRow(@"Tab bar", @"dock.rectangle", ^UIViewController *{ return SGNavbarPage(); }),
                 SGRedesignedUIStored() ? SGRNavbarSearchTerms() : @[@"Custom navbar", @"Add a tab", @"Split tabs", @"Use Spotify's order"]),
        when(native, pageRow(@"Home & Library", @"house", ^UIViewController *{ return SGHomeSettingsPage(); })),
        when(redesigned, pageRow(@"Home", @"house", ^UIViewController *{ return SGRHomeSettingsPage(); })),
        when(redesigned, pageRow(@"Search", @"magnifyingglass", ^UIViewController *{ return searchPage(); })),
        when(redesigned, pageRow(@"Library", @"books.vertical", ^UIViewController *{ return SGRLibrarySettingsPage(); })),
        when(redesigned, pageRow(@"Albums", @"square.stack", ^UIViewController *{ return SGRAlbumSettingsPage(); })),
        when(redesigned, pageRow(@"Artists", @"music.mic", ^UIViewController *{ return SGRArtistSettingsPage(); })),
    ])];

    SGModRow *player = pageRow(@"Player", @"play.circle", ^UIViewController *{ return SGPlayerSettingsPage(); });
    if (SGRedesignedUIStored()) player.searchAliases = @[@"Background", @"Fluid", @"Animated", @"Visualizer", @"Black", @"Still", @"Colors", @"Fill", @"Полноэкранная обложка"];
    [sections addObject:SGSection(@"Плеер", @[
        player,
        when(redesigned, pageRow(@"Живые обложки", @"cube.transparent", ^UIViewController *{ return AUDepthPage(); })),
        when(redesigned, pageRow(@"Тонкая настройка", @"slider.horizontal.3", ^UIViewController *{ return AUTuningPage(); })),
        when(redesigned, reading(pageRow(@"Цвет под трек", @"drop.halffull", ^UIViewController *{ return AUThemePage(); }), ^NSString *{ return AUThemeSummary(); })),
    ])];

    [sections addObject:SGSection(@"Lyrics", @[
        pageRow(@"Вид и перевод", @"quote.bubble", ^UIViewController *{ return SGLyricsSettingsPage(); }),
        when(redesigned, pageRow(@"Тайминг и распознавание", @"waveform", ^UIViewController *{ return AULyricTimingPage(); })),
    ])];

    // The sound's own pages, which work under either look. Spatial voice is on Karaoke's.
    [sections addObject:SGSection(@"Звук", @[
        reading(namedRow(pageRow(@"Audio effects", @"slider.vertical.3", ^UIViewController *{ return SGDSPSettingsPage(); }), SGDSPSettingsSearchTerms()),
                ^NSString *{ return SGDSPSummary(); }),
        reading(pageRow(@"Karaoke", @"mic", ^UIViewController *{ return SGSingSettingsPage(); }), ^NSString *{ return SGSingSummary(); }),
        reading(pageRow(@"AutoMix", @"arrow.triangle.merge", ^UIViewController *{ return SGAutoMixSettingsPage(); }), ^NSString *{ return SGAutoMixSummary(); }),
        pageRow(@"DJ", @"person.wave.2", ^UIViewController *{ return SGDJSettingsPage(); }),
        pageRow(@"SoundCloud", @"cloud", ^UIViewController *{ return SPCSettingsPage(); }),
    ])];

    NSMutableArray<SGModRow *> *lock = [NSMutableArray arrayWithObject:
        reading(pageRow(@"Обложка и текст", @"lock.iphone", ^UIViewController *{ return AULockScreenPage(); }), ^NSString *{ return AULockSummary(); })];
    // Where ActivityKit's card is.
    if (@available(iOS 17.0, *)) [lock addObject:pageRow(@"Live Activity", @"iphone", ^UIViewController *{ return SGLiveActivitySettingsPage(); })];
    [sections addObject:SGSection(@"Lock screen", lock)];

    [sections addObject:SGSection(@"Управление", @[
        // Vibrations hook Spotify's own controls and its audio, so they answer under either look.
        pageRow(@"Vibrations", @"iphone.radiowaves.left.and.right", ^UIViewController *{ return SGVibrationsSettingsPage(); }),
        pageRow(@"AirPods gestures", @"airpods", ^UIViewController *{ return SGHeadGesturesSettingsPage(); }),
        pageRow(@"Ads & privacy", @"hand.raised", ^UIViewController *{ return SGAdsSettingsPage(); }),
        pageRow(@"Listening stats", @"chart.bar", ^UIViewController *{ return SGListeningStatsPage(); }),
    ])];

    [sections addObject:SGSection(@"Система", @[
        when(redesigned, pageRow(@"Модели и кеш", @"cpu", ^UIViewController *{ return AUModelsPage(); })),
        when(redesigned, pageRow(@"Нагрузка и диагностика", @"gauge.with.dots.needle.67percent", ^UIViewController *{ return AUDiagnosticsPage(); })),
        pageRow(@"Labs", @"testtube.2", ^UIViewController *{ return SGLabsPage(); }),
        namedRow(pageRow(@"All flags", @"flag", ^UIViewController *{ return SGAllFlagsPage(); }), @[@"Flag overrides", @"Remote config"]),
        pageRow(@"Mod", @"info.circle", ^UIViewController *{ return SGAboutPage(); }),
    ])];
    SGModPage *page = [[SGModSearchPage alloc] initWithTitle:@"Aura" intro:[NSString stringWithFormat:@"Версия %s", SG_VERSION] sections:sections footer:nil];
    page.tiles = YES;
    return page;
}

#pragma mark - row in the settings list and the side drawer

// The last row of Spotify's settings list, chevron and all, or the first of the side drawer's,
// drawn like the drawer's own rows: no chevron, icon and title 4pt further in.
@interface SGModSettingsRow : UIControl
@property (nonatomic) BOOL drawer;
@end

@implementation SGModSettingsRow {
    UIImageView *_icon;
    UILabel *_title;
    UIImageView *_chevron;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    _icon = SGSymbolView(@"slider.horizontal.3", 20, UIImageSymbolWeightRegular, 24);
    _title = [UILabel new];
    _title.text = SGL(@"Mod Settings");
    _title.textColor = UIColor.whiteColor;
    _chevron = SGSymbolView(@"chevron.right", 11, UIImageSymbolWeightSemibold, 12);
    for (UIView *v in @[_icon, _title, _chevron]) [self addSubview:v];
    [self addTarget:self action:@selector(open) forControlEvents:UIControlEventTouchUpInside];
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    if (SGRedesignedUI()) {
        _title.font = [UIFont systemFontOfSize:16 weight:UIFontWeightRegular];
        _title.textColor = SGRMusicInk();
        _icon.tintColor = SGRAccent();
        _chevron.tintColor = SGRMusicDetail();
        _chevron.hidden = NO;
    } else _title.font = SGSpotifyListFont(self.drawer);
    CGFloat width = self.bounds.size.width, height = self.bounds.size.height, lead = self.drawer ? 4 : 0;
    _icon.frame = CGRectMake(12 + lead, (height - 24) / 2, 24, 24);
    _title.frame = CGRectMake(48 + lead, 0, width - 96, height);
    _chevron.frame = CGRectMake(width - 24, (height - 12) / 2, 12, 12);
    _chevron.hidden = self.drawer && !SGRedesignedUI();
}

- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    self.alpha = highlighted ? 0.5 : 1;
}

static UINavigationController *navigationIn(UIViewController *page) {
    if ([page isKindOfClass:UINavigationController.class]) return (UINavigationController *)page;
    for (UIViewController *child in page.childViewControllers) {
        UINavigationController *found = navigationIn(child);
        if (found) return found;
    }
    return nil;
}

// The drawer is presented over the app, so its row closes it first and pushes onto the stack it
// was covering, the way the drawer's own rows open their pages.
- (void)open {
    UIViewController *owner = nil;
    for (UIResponder *r = self; r && !owner; r = r.nextResponder) {
        if ([r isKindOfClass:UIViewController.class]) owner = (UIViewController *)r;
    }
    UIViewController *presenting = self.drawer ? owner.presentingViewController : nil;
    if (!presenting) {
        SGShowPage(owner, modSettingsPage());
        return;
    }
    [presenting dismissViewControllerAnimated:YES completion:^{
        SGShowPage(navigationIn(presenting).topViewController ?: presenting, modSettingsPage());
    }];
}

@end

// The tab bar's controller holds no stack itself; the selected tab's sits among its parent's children.
void SGOpenModSettings(UIView *source) {
    UIViewController *owner = nil;
    for (UIResponder *r = source; r && !owner; r = r.nextResponder) {
        if ([r isKindOfClass:UIViewController.class]) owner = (UIViewController *)r;
    }
    UINavigationController *nav = nil;
    for (UIViewController *page = owner; page && !nav; page = page.parentViewController) nav = navigationIn(page);
    SGShowPage(nav.topViewController ?: SGTopController(), modSettingsPage());
}

// At the end of the settings list, or above the first row of the drawer's, with the inset for it
// added again whenever Spotify resets the inset.
static void placeRow(UICollectionView *list, SGModSettingsRow *row) {
    // The row took the fallback font if it laid out before the list had rows to read.
    if (SGAdoptFonts(list, row, row.drawer)) [row setNeedsLayout];
    CGFloat bottom = list.contentSize.height;
    row.hidden = !row.drawer && bottom <= 0;
    row.frame = CGRectMake(0, row.drawer ? -kRowHeight : bottom, list.bounds.size.width, kRowHeight);

    UIEdgeInsets inset = list.contentInset;
    NSValue *applied = objc_getAssociatedObject(list, &kInsetKey);
    if (applied && UIEdgeInsetsEqualToEdgeInsets(inset, applied.UIEdgeInsetsValue)) return;
    if (row.drawer) inset.top += kRowHeight;
    else inset.bottom += kRowHeight;
    objc_setAssociatedObject(list, &kInsetKey, [NSValue valueWithUIEdgeInsets:inset], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    list.contentInset = inset;
}

// Media quality, Playback, Account and most of the rest of settings are the same controller class
// as the list they were opened from, which is why the row turned up at the end of all of them.
// What is on the navigation stack is not that controller though: every page in the app is wrapped
// in a MusicAppPageHostingViewController (trees/settings notifications opened.txt), and Spotify
// pushes a settings sub page as a page of its own, leaving the list it came from on the stack
// underneath. So the settings list inside the lowest wrapper that holds one is the list the row
// belongs at the end of, and a controller with no stack to be found on keeps the row rather than
// losing it.
static UIViewController *settingsListIn(UIViewController *page, Class kind) {
    if ([page isKindOfClass:kind]) return page;
    for (UIViewController *child in page.childViewControllers) {
        UIViewController *found = settingsListIn(child, kind);
        if (found) return found;
    }
    return nil;
}

static BOOL isSettingsRoot(UIViewController *list) {
    for (UIViewController *page in list.navigationController.viewControllers) {
        UIViewController *found = settingsListIn(page, list.class);
        if (found) return found == list;
    }
    return YES;
}

// The class of the list the settings row was put on, so other lists' layouts can pass it by.
static Class sg_settingsList;

%hook _TtC21Settings_PlatformImpl26SettingsListViewController
- (void)viewDidLayoutSubviews {
    %orig;
    BOOL root = isSettingsRoot((UIViewController *)self);
    for (UIView *sub in ((UIViewController *)self).view.subviews) {
        if (![sub isKindOfClass:UICollectionView.class]) continue;
        SGModSettingsRow *row = objc_getAssociatedObject(sub, &kRowKey);
        // A page that laid itself out before it was on the stack looked like the list for as long
        // as that took; the row goes again as soon as it can be seen for what it is.
        if (!root) {
            [row removeFromSuperview];
            objc_setAssociatedObject(sub, &kRowKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            continue;
        }
        if (row) continue;
        sg_settingsList = sub.class;
        row = [[SGModSettingsRow alloc] initWithFrame:CGRectZero];
        objc_setAssociatedObject(sub, &kRowKey, row, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [sub addSubview:row];
    }
}
%end

// The drawer's list (trees/test6.txt: SideDrawerListCollectionView under the profile header, Your
// plan its first cell) is one of several collection views on the page, so it is found by name, and
// its class is kept for the list's own layout below to know it by. Spotify 9.1.78's private class is
// looked up at launch, so the list gets its row on its first layout, even before its controller's.
static NSString *const kDrawerList = @"_TtC23SideDrawer_ListPageImplP33_1D8CA7A9CC41E8D184AF8B9AAE4E684E28SideDrawerListCollectionView";
static Class sg_drawerList;

// Spotify can take the list's subviews away and fill it again while keeping the list itself, so a
// row that has lost its place is put back rather than a second one made.
static void attachDrawerRow(UICollectionView *list) {
    SGModSettingsRow *row = objc_getAssociatedObject(list, &kRowKey);
    if (!row) {
        row = [[SGModSettingsRow alloc] initWithFrame:CGRectZero];
        row.drawer = YES;
        objc_setAssociatedObject(list, &kRowKey, row, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (row.superview != list) [list addSubview:row];
}

%hook _TtC23SideDrawer_ListPageImpl18ListViewController
- (void)viewDidLayoutSubviews {
    %orig;
    SGForEachView(((UIViewController *)self).view, ^(UIView *v) {
        if (![v isKindOfClass:UICollectionView.class] || !SGClassNamed(v.class, @"SideDrawerListCollectionView")) return;
        sg_drawerList = v.class;
        attachDrawerRow((UICollectionView *)v);
    });
}
%end

// The lists lay out after their controllers and again whenever their content changes. The drawer's
// can fill after its controller laid out, so its row is made or put back there too. Either list's row
// that Spotify took away with the list's subviews is put back before it is placed.
%hook UICollectionView
- (void)layoutSubviews {
    %orig;
    BOOL drawer = sg_drawerList && [self isKindOfClass:sg_drawerList];
    if (!drawer && !(sg_settingsList && [self isKindOfClass:sg_settingsList])) return;
    if (drawer) attachDrawerRow(self);
    SGModSettingsRow *row = objc_getAssociatedObject(self, &kRowKey);
    if (!row) return;
    if (row.superview != self) [self addSubview:row];
    placeRow(self, row);
}
%end

%ctor {
    sg_drawerList = NSClassFromString(kDrawerList);
    %init;
    SGRequireClasses(@[@"_TtC21Settings_PlatformImpl26SettingsListViewController", @"_TtC23SideDrawer_ListPageImpl18ListViewController"]);
    SGRegisterPages();
    SGCheckSigningOnce();
    SGWatchForUpdates();
}
