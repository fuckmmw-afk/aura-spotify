#import "Core/SGCore.h"
#import "Settings/SGModPage.h"
#import "Settings/SGModControls.h"
#import "Settings/SGPageStyle.h"
#import "SGRAccent.h"
#import "SGRGlassLook.h"
#import "SGRHeaderInfo.h"
#import "SGRMusic.h"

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
    SGModRow *row = SGSwitchRow(@"Apple icons", @"In place of Spotify's, everywhere in the app", SGRKeyAppleIcons);
    row.changed = ^(BOOL on) {
        SGOfferRestart(on ? @"Apple's icons come in when Spotify starts again. Spotify closes now; open it again to see them."
                          : @"Spotify's icons come back when Spotify starts again. Spotify closes now; open it again to see them.");
    };
    return row;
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

// The accent from a line of colours. Spotify's own is stored as -1 (SGRAccent.h), Apple Music's as its red; any other is
// the colour itself, so one set from the picker, or before there were others here, reads as the last of them.
static SGModRow *accentRow(void) {
    const NSInteger spotify = 0x1ED760;
    return SGColorsRow(@"Accent color", @[@(SGAppleMusicRed), @(spotify), @0x0A84FF, @0x5E5CE6, @0xBF5AF2, @0xFF9F0A],
                       @[@"Apple Music", @"Spotify", @"Blue", @"Indigo", @"Purple", @"Orange"], ^NSInteger {
        NSInteger rgb = SGInt(SGRKeyAccent, SGRDefaultAccent);
        return rgb < 0 || rgb > 0xFFFFFF ? spotify : rgb;
    }, ^(NSInteger rgb) { SGSetInt(SGRKeyAccent, rgb == spotify ? -1 : rgb); });
}

// The redesign's rows of the Appearance page (App/Pages.m). AMOLED has no row: the redesign is always black.
NSArray<SGModSection *> *SGRAppearanceSections(void) {
    SGModRow *theme = SGCardsRow(@"Тема", nil, @[@"Как на iPhone", @"Светлая", @"Тёмная"], 3, 1.15, ^UIView *(NSUInteger index, CGSize size) {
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
        appleIconsRow(),
        SGOptionRow(@"Plain checkmark", @"A saved song's tick without its circle", SGRKeyPlainCheck),
        SGSwitchRow(@"Full bleed covers", @"Album and playlist covers across the top", SGRKeyFullBleedCovers),
    ] mutableCopy];
    // From iOS 26 the system draws the glass itself, so the switch gets no row.
    if (!SG_AURA_CLASSIC && SGBelowiOS26()) [rows addObject:legacyGlassRow()];
    return @[SGSection(nil, @[theme, accentRow()]), SGNotedSection(nil, rows, @"Color, icons and covers change after you restart Spotify.")];
}

SGModSection *SGRGlassSection(void) {
    if (SGBelowiOS26()) return nil;
    NSArray<NSString *> *styles = @[@"Regular", @"Clear"];
    return SGNotedSection(@"Liquid Glass", @[
        SGMenuRow(@"Glass", styles, ^NSString *{ return styles[SGRGlassStyle()]; }, ^(NSInteger index) { SGSetInt(SGRKeyGlassStyle, index); }),
        SGOptionRow(@"Tint glass", @"A light tint of the accent color", SGRKeyGlassTint),
        SGOptionRow(@"Glass reacts to touch", @"The skip and Add to Queue notices swell and shimmer under a finger", SGRKeyGlassTouch),
    ], @"Clear lets more of the page through. It can make text harder to read. The tab bar keeps the system's glass. These apply after Spotify is restarted.");
}
