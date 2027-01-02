#import "Core/SGCore.h"
#import "Shared/AppIcon/AppIcon.h"
#import "Shared/Fonts/Fonts.h"
#import "Shared/LyricsTranslation/LyricsTranslation.h"
#import "Redesigned/Player/Player.h"
#import "Settings/SGModPage.h"
#import "Settings/SGPageStyle.h"
#import "Pages.h"
#import "App/About/About.h"
#import "Redesigned/Album/Album.h"
#import "Redesigned/Artist/Artist.h"
#import "Redesigned/Library/Library.h"
#import "Redesigned/Search/Search.h"
#import "Shared/AudioEffects/AudioEffectsPage.h"
#import "Shared/AutoMix/AutoMix.h"
#import "Shared/Haptics/Haptics.h"
#import "Shared/HeadGestures/HeadGestures.h"
#import "Shared/ListeningStats/ListeningStats.h"
#import "SpotCloud/SpotCloud.h"
#import "Aura/UI/AULyricPages.h"
#import "Aura/UI/AUSettings.h"
#import "Native/Home/Home.h"
#import "Redesigned/Home/Home.h"
#import "Shared/Flags/Flags.h"
#import "Shared/ArtistBlock/ArtistBlock.h"
#import "Shared/Gestures/Gestures.h"
#import "Shared/Lyrics/Lyrics.h"
#import "Shared/LyricsMeanings/Meanings.h"
#import "Shared/Player/PlayerSettings.h"
#import "Shared/Player/SpeedPitch.h"
#import "Shared/Sing/Sing.h"
#import "Native/Appearance/Appearance.h"
#import "Native/Navbar/Navbar.h"
#import "Native/NowPlayingBar/NowPlayingBar.h"
#import "Native/Player/NowPlaying.h"
#import "Shared/LiveActivity/LiveActivity.h"
#import "Shared/Lossless/SGLossless.h"
#import "Redesigned/Lyrics/LyricsText.h"
#import "Redesigned/Lyrics/LyricsLook.h"
#import "Redesigned/Navbar/Navbar.h"
#import "Redesigned/NowPlayingBar/NowPlayingBar.h"
#import "Redesigned/Kit/SGRAccent.h"
#import "Redesigned/Kit/SGRGlassLook.h"

NSString *const SGRedesignedUIInfo = @"The newest version of Vitrine, leaning toward Apple Music's style. It is not compatible with the legacy look's settings.\n\nThe legacy look gives you more freedom, yet still looks like Spotify.";

// Below iOS 26 the redesign also needs SGKeyRedesignUntested (Core/SGUIMode.h): whoever calls this has
// shown the warning. Turning it off takes that back, so turning it on again warns again.
void SGSetRedesignedUI(BOOL on) {
    SGSetEnabled(SGKeyRedesign, on);
    SGSetEnabled(SGKeyRedesignUntested, on && !SGRedesignAvailable());
}

NSString *SGRedesignUntestedWarning(void) {
    return [NSString stringWithFormat:SGL(@"The redesign is built on iOS 26's Liquid Glass. iOS %@ draws a blur in its place, and nobody has tested the redesign there: pages can be laid out wrongly, and Spotify can freeze as it starts. If Spotify does not start with it, the next launch goes back to Legacy."),
            UIDevice.currentDevice.systemVersion];
}

// The whole look changes hands at launch, so the switch asks for the restart straight away rather than
// leaving Spotify half in the old look.
static void offerRestart(BOOL on) {
    SGOfferRestart(on ? @"The redesign takes over when Spotify starts again. Spotify closes now; open it again to see it."
                      : @"Spotify's own look comes back when Spotify starts again. Spotify closes now; open it again to see it.");
}

// Below iOS 26 the switch stores the warning's key, not the look's: it is on only once the warning has
// been accepted, which restarts Spotify at once, so the switch never reads on for a look that is not coming.
static SGModRow *untestedRow(void) {
    SGModRow *row = SGOptionRow(@"Redesigned UI", [NSString stringWithFormat:SGL(@"Untested on iOS %@"), UIDevice.currentDevice.systemVersion], SGKeyRedesignUntested);
    row.glows = YES;
    row.info = SGRedesignedUIInfo;
    row.changed = ^(BOOL on) {
        if (!on) {
            SGSetRedesignedUI(NO);
            offerRestart(NO);
            return;
        }
        SGSetEnabled(SGKeyRedesignUntested, NO);   // the page reloads to off; the warning's button turns it on
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:SGL(@"Turn on the redesign?")
            message:[NSString stringWithFormat:SGL(@"%@\n\nSpotify restarts to turn it on."), SGRedesignUntestedWarning()]
            preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:SGL(@"Cancel") style:UIAlertActionStyleCancel handler:nil]];
        [alert addAction:[UIAlertAction actionWithTitle:SGL(@"Turn On and Restart") style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            SGSetRedesignedUI(YES);
            SGRestartSpotify();
        }]];
        [SGTopController() presentViewController:alert animated:YES completion:nil];
    };
    return SGWithTile(row, @"sparkles", UIColor.systemIndigoColor);
}

SGModRow *SGRedesignedUIRow(void) {
    if (!SGRedesignAvailable()) return untestedRow();
    SGModRow *redesign = SGOptionRow(@"Redesigned UI", nil, SGKeyRedesign);
    redesign.glows = YES;
    redesign.info = SGRedesignedUIInfo;
    redesign.changed = ^(BOOL on) {
        SGSetRedesignedUI(on);
        offerRestart(on);
    };
    return SGWithTile(redesign, @"sparkles", UIColor.systemIndigoColor);
}

#pragma mark - the pages that lead to others

SGModRow *SGHubRow(NSString *title, NSString *subtitle, NSString *symbol, UIViewController *(^page)(void)) {
    SGModRow *row = SGWithSymbol(SGIndexedPageRow(title, page), symbol);
    row.subtitle = subtitle;
    return row;
}

// A page that owns its data rather than rows of SGModPage's: search knows the names of what is on it, and does not build it.
static SGModRow *namedRow(SGModRow *row, NSArray<NSString *> *names) {
    row.searchChildren = NO;
    row.searchAliases = names;
    return row;
}

static SGModRow *reading(SGModRow *row, NSString *(^value)(void)) {
    row.value = value;
    return row;
}

static SGModPage *hub(NSString *title, NSArray<SGModSection *> *sections) {
    SGModPage *page = [[SGModPage alloc] initWithTitle:title intro:nil sections:sections footer:nil];
    page.tiles = YES;
    return page;
}

static SGModPage *plain(NSString *title, NSArray<SGModSection *> *sections) {
    return [[SGModPage alloc] initWithTitle:title intro:nil sections:sections footer:nil];
}

static SGModRow *orNil(BOOL there, SGModRow *row) {
    row.visible = ^BOOL { return there; };
    return row;
}

UIViewController *SGNavbarPage(void) {
    return SGRedesignedUIStored() ? SGRNavbarSettingsPage() : SGNavbarSettingsPage();
}

// Redesigned UI, then the stored look's own rows, and the tab bar, the font and the app icon, which work under either.
UIViewController *SGAppearancePage(void) {
    BOOL redesigned = SGRedesignedUIStored();
    NSMutableArray<SGModSection *> *sections = [NSMutableArray array];
    if (redesigned) [sections addObjectsFromArray:SGRAppearanceSections()];
    else [sections addObject:SGSection(nil, SGNativeAppearanceRows())];
    NSMutableArray<SGModRow *> *more = [NSMutableArray arrayWithObject:
        namedRow(SGPageRow(@"Tab bar", ^UIViewController *{ return SGNavbarPage(); }),
                 redesigned ? SGRNavbarSearchTerms() : @[@"Custom navbar", @"Add a tab", @"Split tabs", @"Use Spotify's order"])];
    SGModSection *glass = redesigned ? SGRGlassSection() : nil;
    if (glass) [more addObject:SGIndexedPageRow(@"Liquid Glass", ^UIViewController *{
        SGModSection *own = SGRGlassSection();
        own.title = nil;
        return plain(@"Liquid Glass", @[own]);
    })];
    if (!redesigned) [more addObjectsFromArray:SGAppFontRows()];
    SGModRow *icon = SGAppIconRow();
    if (icon) [more addObject:icon];
    [sections addObject:SGSection(nil, more)];
    [sections addObject:SGSection(nil, @[SGRedesignedUIRow()])];
    return plain(@"Appearance", sections);
}

#pragma mark - lyrics

static UIViewController *lyricsSourcesPage(void) {
    SGModSection *sources = SGLyricsSourcesSection(YES);
    if (!sources.footer) sources.footer = SGRestartNote;
    return plain(@"Sources", @[sources]);
}

static UIViewController *lyricsTranslationPage(void) {
    return plain(@"Translation", @[
        SGSection(nil, [@[SGLyricsTranslationLanguageRow(), SGTranslateEverySongRow()] arrayByAddingObjectsFromArray:SGOnDeviceTranslatorRows()]),
        SGSection(nil, @[
            SGIndexedPageRow(@"ИИ-переводчик", ^UIViewController *{ return plain(@"ИИ-переводчик", @[SGSection(nil, SGAITranslatorRows())]); }),
            SGSavedTranslationsRow(),
        ]),
    ]);
}

static UIViewController *lyricsDisplayPage(void) {
    return plain(@"Display", @[
        SGSection(nil, @[
            SGRLyricsTextSizesRow(), SGRLyricsHideRow(),
            SGSwitchRow(@"Landscape lyrics", @"Turn the phone with the lyrics open", SGRKeyLyricsLandscape),
            SGSwitchRow(@"Keep screen on", @"While the lyrics are open and a song plays", SGRKeyLyricsKeepAwake),
            SGOptionRow(@"Show backing vocals on cue", @"Backing vocals come in as they are sung, then go", SGRKeyLyricsBackingOnCue),
            SGLyricsWordTimingRow(),
        ]),
        SGNotedSection(nil, @[SGLyricsRomanisedRow(), SGLyricsRomanisedReplaceRow()], SGRestartNote),
    ]);
}

// The redesign's page leads with its lyrics playing in the style picked; what either is made of is a page deeper. Pronunciation,
// romanized lines, translation, word sweeping and line meanings exist only in the redesign's lyrics view.
UIViewController *SGLyricsSettingsPage(void) {
    if (!SGRedesignedUIStored()) return [[SGModPage alloc] initWithTitle:@"Lyrics" intro:SGRestartNote sections:@[
        SGLyricsSourcesSection(NO),
        SGNotedSection(@"Timing", @[SGLyricsDelayRow()],
                       @"Every line shows this much later than the song, for Bluetooth headphones that play a little behind the lyrics. Applies at once."),
        SGSection(nil, @[SGGlassLyricsRow()]),
    ] footer:nil];
    SGModPage *page = hub(@"Lyrics", @[
        AULyricStyleSection(),
        SGSection(nil, @[
            SGHubRow(@"Display", nil, @"textformat.size", ^UIViewController *{ return lyricsDisplayPage(); }),
            SGHubRow(@"Translation", nil, @"character.bubble", ^UIViewController *{ return lyricsTranslationPage(); }),
            SGHubRow(@"Sources", nil, @"text.magnifyingglass", ^UIViewController *{ return lyricsSourcesPage(); }),
            SGHubRow(@"Тайминг", nil, @"waveform", ^UIViewController *{ return AULyricTimingPage(); }),
            SGWithSymbol(SGLyricsMeaningsRow(), @"text.bubble"),
        ]),
    ]);
    page.pinnedLeast = 150;
    page.pagePinned = AULyricStageView();
    return page;
}

#pragma mark - the player

static SGModRow *blockedRow(void) {
    SGModRow *blocked = SGPageRow(@"Blocked artists", ^UIViewController *{ return SGArtistBlockSettingsPage(); });
    blocked.searchAliases = @[@"Block artist", @"Unblock artist"];
    return reading(SGWithSymbol(blocked, @"person.crop.circle.badge.xmark"), ^NSString *{
        return SGFlag(SGKeyArtistBlock, NO) ? @(SGBlockedArtists().count).stringValue : @"Off";
    });
}

static SGModRow *rememberRow(void) {
    SGModRow *remember = SGSwitchRow(@"Remember Speed & Pitch", @"Restore the last slider values when Spotify is relaunched", SGKeyRememberSpeedPitch);
    remember.changed = ^(BOOL on) { SGPlayerRememberSpeedPitchChanged(on); };
    return remember;
}

// What is on the player, each thing by a switch that is on while it shows.
UIViewController *SGPlayerControlsPage(void) {
    SGModRow *litDevice = SGSwitchRow(@"Color the device button", @"On headphones, a speaker or another device", SGRKeyPlayerLitDevice);
    litDevice.changed = ^(BOOL on) { SGRPlayerRefreshConnect(); };
    return plain(@"Кнопки плеера", @[
        SGNotedSection(nil, @[
            SGSwitchRow(@"Volume", @"A slider under the controls", SGRKeyPlayerVolume),
            SGShownRow(@"Shuffle", nil, SGRKeyPlayerHideShuffle),
            SGShownRow(@"Repeat", nil, SGRKeyPlayerHideRepeat),
            SGShownRow(@"Switch to video", @"For a song with a music video", SGKeyHideVideoSwitch),
            SGShownRow(@"Full screen cover", @"What a tap on the cover opens", SGKeyHideFullScreenCover),
        ], SGRestartNote),
        SGSection(nil, @[
            litDevice,
            SGOptionRow(@"Spotify's icons", @"Lyrics, device, queue and the AI DJ's button", SGRKeyPlayerSpotifyIcons),
            rememberRow(),
        ]),
    ]);
}

UIViewController *SGPlayerBackgroundPage(void) { return SGRPlayerBackgroundPage(AUFillSection()); }

static UIViewController *miniPlayerPage(void) { return plain(@"Mini player", @[SGSection(nil, SGRNowPlayingBarRows())]); }

static UIViewController *nativePlayerPage(void) {
    NSMutableArray<SGModSection *> *sections = [NSMutableArray arrayWithArray:@[
        SGSection(nil, @[rememberRow(), blockedRow()]),
        SGSection(nil, @[
            SGIndexedPageRow(@"Now playing bar", ^UIViewController *{ return SGNowPlayingBarSettingsPage(); }),
            SGIndexedPageRow(@"Queue & devices", ^UIViewController *{ return SGQueueSettingsPage(); }),
        ]),
    ]];
    [sections addObjectsFromArray:SGNativePlayerScreenSections()];
    // The chip over the title and the cover's full screen are Spotify's own, the same under either look.
    [sections addObject:SGSection(nil, @[SGHideRow(@"Switch to video", @"The chip over the title of a song with a music video", SGKeyHideVideoSwitch),
                                         SGHideRow(@"Full screen cover", @"What a tap on the cover opens", SGKeyHideFullScreenCover)])];
    return [[SGModPage alloc] initWithTitle:@"Player" intro:SGRestartNote sections:sections footer:nil];
}

UIViewController *SGPlayerSettingsPage(void) {
    if (!SGRedesignedUIStored()) return nativePlayerPage();
    SGModRow *background = reading(SGHubRow(@"Background", nil, @"photo.on.rectangle", ^UIViewController *{ return SGPlayerBackgroundPage(); }),
                                   ^NSString *{ return SGRPlayerBackgroundNames()[(NSUInteger)SGRPlayerBackground()]; });
    // Lossless is left out of Aura: its row is gone and its key stays off (Core/SGAuraDefaults.m).
    return SGRPlayerSettingsPage(@[SGSection(nil, @[
        background,
        reading(SGHubRow(@"Живая обложка", nil, @"cube.transparent", ^UIViewController *{ return AUDepthPage(); }), ^NSString *{ return AUDepthSummary(); }),
        reading(SGHubRow(@"Цвет из обложки", nil, @"drop.halffull", ^UIViewController *{ return AUThemePage(); }), ^NSString *{ return AUThemeSummary(); }),
        SGHubRow(@"Кнопки плеера", nil, @"playpause", ^UIViewController *{ return SGPlayerControlsPage(); }),
        SGHubRow(@"Mini player", nil, @"rectangle.bottomthird.inset.filled", ^UIViewController *{ return miniPlayerPage(); }),
        blockedRow(),
    ])]);
}

#pragma mark - sound, Spotify's screens, the hand, the system

// The sound's own pages, which work under either look. Spatial voice is on Karaoke's.
UIViewController *SGSoundPage(void) {
    return hub(@"Звук", @[SGSection(nil, @[
        reading(namedRow(SGHubRow(@"Audio effects", nil, @"slider.vertical.3", ^UIViewController *{ return SGDSPSettingsPage(); }), SGDSPSettingsSearchTerms()),
                ^NSString *{ return SGDSPSummary(); }),
        reading(SGHubRow(@"Karaoke", nil, @"music.mic", ^UIViewController *{ return SGSingSettingsPage(); }), ^NSString *{ return SGSingSummary(); }),
        reading(SGHubRow(@"AutoMix", nil, @"arrow.triangle.merge", ^UIViewController *{ return SGAutoMixSettingsPage(); }), ^NSString *{ return SGAutoMixSummary(); }),
        SGHubRow(@"DJ", nil, @"person.wave.2", ^UIViewController *{ return SGDJSettingsPage(); }),
    ])]);
}

static UIViewController *searchPage(void) {
    return [[SGModPage alloc] initWithTitle:@"Search" intro:SGRestartNote sections:@[
        SGSection(nil, @[SGRSearchCodesRow(), SGRSearchResultColorRow()]),
    ] footer:nil];
}

UIViewController *SGScreensPage(void) {
    BOOL redesigned = SGRedesignedUIStored();
    return hub(@"Экраны Spotify", @[SGSection(nil, @[
        orNil(!redesigned, SGHubRow(@"Home & Library", nil, @"house", ^UIViewController *{ return SGHomeSettingsPage(); })),
        orNil(redesigned, SGHubRow(@"Home", nil, @"house", ^UIViewController *{ return SGRHomeSettingsPage(); })),
        orNil(redesigned, SGHubRow(@"Search", nil, @"magnifyingglass", ^UIViewController *{ return searchPage(); })),
        SGHubRow(@"SoundCloud", nil, @"cloud", ^UIViewController *{ return SPCSettingsPage(); }),
        orNil(redesigned, SGHubRow(@"Library", nil, @"books.vertical", ^UIViewController *{ return SGRLibrarySettingsPage(); })),
        orNil(redesigned, SGHubRow(@"Albums", nil, @"square.stack", ^UIViewController *{ return SGRAlbumSettingsPage(); })),
        orNil(redesigned, SGHubRow(@"Artists", nil, @"music.mic", ^UIViewController *{ return SGRArtistSettingsPage(); })),
        SGHubRow(@"Listening stats", nil, @"chart.bar", ^UIViewController *{ return SGListeningStatsPage(); }),
    ])]);
}

UIViewController *SGHandPage(void) {
    return hub(@"Жесты и вибрация", @[SGSection(nil, @[
        namedRow(SGHubRow(@"Касания плеера", nil, @"hand.tap", ^UIViewController *{ return SGGesturesSettingsPage(); }), @[@"Gestures", @"Double tap the player", @"Seek step"]),
        SGHubRow(@"AirPods gestures", nil, @"airpods", ^UIViewController *{ return SGHeadGesturesSettingsPage(); }),
        // Vibrations hook Spotify's own controls and its audio, so they answer under either look.
        SGHubRow(@"Vibrations", nil, @"waveform.path", ^UIViewController *{ return SGVibrationsSettingsPage(); }),
    ])]);
}

static UIViewController *menuPage(void) {
    return plain(@"Меню Aura", @[SGSection(nil, @[
        SGSwitchRow(@"Анимации меню", @"Демо, карточки и переходы в настройках", SGKeyMenuMotion),
        SGSwitchRow(@"Отклик меню", @"Лёгкая вибрация ползунков и карточек", SGKeyMenuTaps),
    ])]);
}

UIViewController *SGSystemPage(void) {
    BOOL redesigned = SGRedesignedUIStored();
    return hub(@"Система", @[
        SGSection(nil, @[
            SGHubRow(@"Обновления и отчёты", nil, @"info.circle", ^UIViewController *{ return SGAboutPage(); }),
            orNil(redesigned, SGHubRow(@"Модели и кеш", nil, @"cpu", ^UIViewController *{ return AUModelsPage(); })),
            orNil(redesigned, SGHubRow(@"Нагрузка", nil, @"gauge.with.dots.needle.67percent", ^UIViewController *{ return AUDiagnosticsPage(); })),
            SGHubRow(@"Меню Aura", nil, @"sparkles", ^UIViewController *{ return menuPage(); }),
        ]),
        SGNotedSection(nil, @[
            SGHubRow(@"Labs", nil, @"testtube.2", ^UIViewController *{ return SGLabsPage(); }),
            namedRow(SGHubRow(@"All flags", nil, @"flag", ^UIViewController *{ return SGAllFlagsPage(); }), @[@"Flag overrides", @"Remote config"]),
        ], @"Пробные функции и скрытые переключатели Spotify. Что-то из этого может работать нестабильно."),
    ]);
}

// Keep each existing preference key and default; this only moves its editor.
UIViewController *SGDJSettingsPage(void) {
    NSMutableArray *home = [NSMutableArray array];
    if (SGRedesignedUIStored()) [home addObject:SGShownRow(@"DJ card", nil, SGRKeyHomeHideDJ)];
    else [home addObjectsFromArray:@[
        SGHideRow(@"DJ card", nil, SGHideHomeDJ),
        SGKillRow(@"DJ button", @"ios-home-evopage-impl.idj_show_dj_button"),
        SGKillRow(@"DJ beta badge", @"ios-home-evopage-impl.dj_mdc_beta_badge_enabled"),
    ]];
    NSMutableArray *sections = [NSMutableArray arrayWithArray:@[SGDJSettingsSection(), SGSection(@"On Home", home)]];
    SGModSection *labs = SGDJLabsSection();
    if (labs) [sections addObject:labs];
    return [[SGModPage alloc] initWithTitle:@"DJ" intro:SGRestartNote sections:sections footer:nil];
}
