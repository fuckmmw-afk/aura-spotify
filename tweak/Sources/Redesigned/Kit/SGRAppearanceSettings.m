#import "Core/SGCore.h"
#import "Settings/SGModPage.h"
#import "Settings/SGModControls.h"
#import "Settings/SGPageStyle.h"
#import "SGRAccent.h"
#import "SGRGlassLook.h"
#import "SGRHeaderInfo.h"
#import "SGRMusic.h"

// The preset is read off the color stored, so the hooks keep the one key they read and a color set before
// presets existed stays in effect: Apple Music's red reads as Apple Music, Spotify's own (-1) as Spotify, and
// any other color as Custom, the redesign's own green when nothing is stored among them. The custom color
// is put aside while a preset is in place, so Custom brings it back.
static NSArray<NSString *> *presets(void) {
    return @[@"Spotify", @"Apple Music", @"Custom"];
}

// A switch where the device has the private APIs legacy glass leans on (SGLegacyGlassAvailable()); where
// it has not, a row that says so, and panes stay a plain blur.
static SGModRow *legacyGlassRow(void) {
    if (SGLegacyGlassAvailable()) {
        NSString *subtitle = [NSString stringWithFormat:SGL(@"An approximation of iOS 26's glass for the navbar and round buttons, on iOS %@."),
                              UIDevice.currentDevice.systemVersion];
        SGModRow *row = SGOptionRow(@"Legacy Liquid Glass", subtitle, SGKeyLegacyGlass);
        row.subtitleTranslated = YES;
        // Every pane is made one way or the other at launch (SGUseLegacyGlass), so a change waits for the restart, as
        // Redesigned UI's does.
        row.changed = ^(BOOL on) {
            SGOfferRestart(on ? @"The glass takes over when Spotify starts again. Spotify closes now; open it again to see it."
                              : @"The plain blur comes back when Spotify starts again. Spotify closes now; open it again to see it.");
        };
        return SGWithSymbol(row, @"cube.transparent");
    }
    NSString *reason = [NSString stringWithFormat:SGL(@"This phone (iOS %@) doesn't have the private APIs it leans on, so glass panes stay a plain blur."), UIDevice.currentDevice.systemVersion];
    SGModRow *row = SGStatActionRow(@"Legacy Liquid Glass", nil, ^NSString *{ return @"Unavailable"; }, ^{
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:SGL(@"Legacy Liquid Glass") message:reason preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:SGL(@"OK") style:UIAlertActionStyleCancel handler:nil]];
        [SGTopController() presentViewController:alert animated:YES completion:nil];
    });
    return SGWithSymbol(row, @"cube.transparent");
}

// Read once at launch (SGRAppleIconsOn), so a change waits for the restart.
static SGModRow *appleIconsRow(void) {
    SGModRow *row = SGSwitchRow(@"Apple icons", @"SF Symbols in place of Spotify's icons everywhere: tabs, buttons, menus, the player", SGRKeyAppleIcons);
    row.changed = ^(BOOL on) {
        SGOfferRestart(on ? @"Apple's icons come in when Spotify starts again. Spotify closes now; open it again to see them."
                          : @"Spotify's icons come back when Spotify starts again. Spotify closes now; open it again to see them.");
    };
    return row;
}

static NSInteger preset(void) {
    NSInteger rgb = SGInt(SGRKeyAccent, SGRDefaultAccent);
    if (rgb < 0 || rgb > 0xFFFFFF) return 0;
    return rgb == SGAppleMusicRed ? 1 : 2;
}

static void choosePreset(NSInteger index) {
    if (preset() == 2) SGSetInt(SGRKeyAccentCustom, SGRAccentRGB());
    NSInteger custom = SGInt(SGRKeyAccentCustom, SGRDefaultAccent);
    if (custom < 0 || custom > 0xFFFFFF) custom = SGRDefaultAccent;
    SGSetInt(SGRKeyAccent, index == 0 ? -1 : index == 1 ? SGAppleMusicRed : custom);
}

// A page of the app as a theme draws it, with the accent in effect; «Как на iPhone» is half of each.
static UIView *pageOf(BOOL light, CGSize size) {
    UIView *page = [[UIView alloc] initWithFrame:(CGRect){CGPointZero, size}];
    page.backgroundColor = light ? UIColor.whiteColor : [UIColor colorWithWhite:0.07 alpha:1];
    page.clipsToBounds = YES;
    page.layer.borderWidth = 1;
    page.layer.borderColor = [UIColor colorWithWhite:0.5 alpha:0.35].CGColor;
    page.layer.cornerRadius = 16;
    page.layer.cornerCurve = kCACornerCurveContinuous;
    UIColor *ink = light ? UIColor.blackColor : UIColor.whiteColor;
    void (^add)(CGRect, UIColor *, CGFloat) = ^(CGRect frame, UIColor *color, CGFloat radius) {
        UIView *view = [[UIView alloc] initWithFrame:frame];
        view.backgroundColor = color;
        view.layer.cornerRadius = radius;
        [page addSubview:view];
    };
    CGFloat width = size.width;
    add(CGRectMake(10, 14, width * 0.46, 8), ink, 4);
    for (int i = 0; i < 2; i++) add(CGRectMake(10 + (width - 14) / 2 * i, 30, (width - 26) / 2, (width - 26) / 2), [UIColor colorWithHue:i ? 0.58 : 0.96 saturation:0.5 brightness:0.85 alpha:1], 6);
    for (int i = 0; i < 2; i++) add(CGRectMake(10, 72 + 9 * i, width * (i ? 0.34 : 0.58), 4), [ink colorWithAlphaComponent:i ? 0.3 : 0.7], 2);
    UIColor *accent = SGColorRGB(SGRAccentRGB());
    for (int i = 0; i < 4; i++) add(CGRectMake(14 + (width - 36) / 3 * i, size.height - 15, 8, 8), i ? [ink colorWithAlphaComponent:0.3] : accent, 4);
    return page;
}

static UIView *themePicture(NSUInteger index, CGSize size) {
    if (index) return pageOf(index == 1, size);
    UIView *both = pageOf(YES, size), *dark = pageOf(NO, size);
    CAShapeLayer *half = [CAShapeLayer layer];
    UIBezierPath *path = [UIBezierPath bezierPath];
    [path moveToPoint:CGPointMake(size.width, 0)];
    [path addLineToPoint:CGPointMake(size.width, size.height)];
    [path addLineToPoint:CGPointMake(0, size.height)];
    [path closePath];
    half.path = path.CGPath;
    dark.layer.mask = half;
    [both addSubview:dark];
    return both;
}

// The redesign's rows of the Appearance page (App/Pages.m): the preset from a menu, then the color in effect,
// which opens the picker; a color stored from there is Custom. AMOLED has no row: the redesign is always black.
NSArray<SGModRow *> *SGRAppearanceRows(void) {
    SGModRow *menu = SGMenuRow(@"Accent color preset", presets(), ^NSString *{ return presets()[(NSUInteger)preset()]; },
                               ^(NSInteger index) { choosePreset(index); });
    SGModRow *colour = SGStatActionRow(@"Accent color", nil, ^NSString *{ return [NSString stringWithFormat:@"#%06lX", (long)SGRAccentRGB()]; }, ^{
        SGPickColor(SGL(@"Accent color"), SGRAccentRGB(), ^(NSInteger rgb) {
            SGSetInt(SGRKeyAccent, rgb);
            SGSetInt(SGRKeyAccentCustom, rgb);
        });
    });
    colour.swatch = ^UIColor *{ return SGColorRGB(SGRAccentRGB()); };
    SGModRow *theme = SGCardsRow(@"Тема", nil, @[@"Как на iPhone", @"Светлая", @"Тёмная"], CGSizeMake(88, 112), ^UIView *(NSUInteger index, CGSize size) {
        return themePicture(index, size);
    }, ^NSInteger {
        NSInteger index = SGInt(SGRKeyMusicTheme, 0);
        return index >= 0 && index < 3 ? index : 0;
    }, ^(NSInteger index) {
        SGSetInt(SGRKeyMusicTheme, index);
        SGOfferRestart(@"The new appearance applies when Spotify starts again.");
    });
    theme.searchAliases = @[@"Library theme"];
    NSMutableArray<SGModRow *> *rows = [@[
        theme,
        SGWithSymbol(menu, @"paintpalette"),
        SGWithSymbol(colour, @"eyedropper"),
        SGWithSymbol(appleIconsRow(), @"apple.logo"),
        SGWithSymbol(SGOptionRow(@"Plain checkmark", @"A saved song's tick without its circle, in the accent", SGRKeyPlainCheck), @"checkmark"),
        SGWithSymbol(SGSwitchRow(@"Full bleed covers", @"Album and playlist covers across the top. Off, a square cover; "
                                 @"an animated cover still fills the top", SGRKeyFullBleedCovers), @"photo"),
    ] mutableCopy];
    // From iOS 26 the system draws the glass itself, so the switch gets no row.
    if (!SG_AURA_CLASSIC && SGBelowiOS26()) [rows addObject:legacyGlassRow()];
    return rows;
}

SGModSection *SGRGlassSection(void) {
    if (SGBelowiOS26()) return nil;
    NSArray<NSString *> *styles = @[@"Regular", @"Clear"];
    SGModRow *style = SGMenuRow(@"Glass", styles, ^NSString *{ return styles[SGRGlassStyle()]; },
                                ^(NSInteger index) { SGSetInt(SGRKeyGlassStyle, index); });
    return SGNotedSection(@"Liquid Glass", @[
        SGWithSymbol(style, @"circle.lefthalf.filled"),
        SGWithSymbol(SGOptionRow(@"Tint glass", @"A light tint of the accent color", SGRKeyGlassTint), @"drop"),
        SGWithSymbol(SGOptionRow(@"Glass reacts to touch", @"The skip and Add to Queue notices swell and shimmer under a finger", SGRKeyGlassTouch), @"hand.tap"),
    ], @"Clear lets more of the page through. It can make text harder to read. The tab bar keeps the system's glass. These apply after Spotify is restarted.");
}
