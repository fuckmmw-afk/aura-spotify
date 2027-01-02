#import "SGPageStyle.h"
#import "Core/SGCore.h"

// The rows' title font of Spotify's settings list ([0]) and of its side drawer ([1]).
static UIFont *sg_spotifyFont[2];

// The redesign's theme (Redesigned/Kit/SGRMusic.x), read by its key so the pages depend on no layer.
static NSString *const kThemeKey = @"spotifyglass.redesign.music.theme";

BOOL SGPageLight(void) {
    static BOOL light;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSInteger choice = SGInt(kThemeKey, 0);
        light = SGRedesignedUI() && (choice == 1 || (choice == 0 && UIScreen.mainScreen.traitCollection.userInterfaceStyle == UIUserInterfaceStyleLight));
    });
    return light;
}

// Made from components rather than from a system color: a view nobody set light or dark reads the dark one.
static UIColor *pair(UIColor *light, UIColor *dark) {
    if (!SGPageLight()) return dark;
    return [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *traits) {
        return traits.userInterfaceStyle == UIUserInterfaceStyleLight ? light : dark;
    }];
}

UIColor *SGInkAlpha(CGFloat alpha) {
    // Black film on white reads weaker than white film on black, so the faint ones come a little stronger.
    CGFloat black = alpha >= 0.9 ? alpha : MIN(0.9, alpha * 0.85 + 0.02);
    return pair([UIColor colorWithWhite:0 alpha:black], [UIColor colorWithWhite:1 alpha:alpha]);
}

UIColor *SGInk(void) {
    static UIColor *ink;
    if (!ink) ink = pair([UIColor colorWithWhite:0.06 alpha:1], UIColor.whiteColor);
    return ink;
}

static UITraitCollection *pageTraits(void) {
    return [UITraitCollection traitCollectionWithUserInterfaceStyle:SGPageLight() ? UIUserInterfaceStyleLight : UIUserInterfaceStyleDark];
}

UIColor *SGPageTone(UIColor *color) { return [color resolvedColorWithTraitCollection:pageTraits()]; }

CGColorRef SGInkLayer(CGFloat alpha) {
    return (CGColorRef)CFAutorelease(CGColorRetain(SGPageTone(alpha >= 1 ? SGInk() : SGInkAlpha(alpha)).CGColor));
}

UIColor *SGFieldBackground(void) {
    return pair([UIColor colorWithRed:0xF1 / 255.0 green:0xF1 / 255.0 blue:0xF4 / 255.0 alpha:1],
                [UIColor colorWithRed:0x2C / 255.0 green:0x2C / 255.0 blue:0x2E / 255.0 alpha:1]);
}

void SGDressPage(UIView *view) {
    view.overrideUserInterfaceStyle = SGPageLight() ? UIUserInterfaceStyleLight : UIUserInterfaceStyleDark;
}

void SGPresentPage(UIViewController *controller) {
    controller.overrideUserInterfaceStyle = SGPageLight() ? UIUserInterfaceStyleLight : UIUserInterfaceStyleDark;
    controller.presentationController.overrideTraitCollection = pageTraits();
}

BOOL SGMenuMotion(void) { return !UIAccessibilityIsReduceMotionEnabled() && SGFlag(SGKeyMenuMotion, YES); }

void SGMenuTap(void) {
    if (!SGFlag(SGKeyMenuTaps, YES)) return;
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight] impactOccurred];
}

void SGMenuTick(void) {
    if (!SGFlag(SGKeyMenuTaps, YES)) return;
    static UISelectionFeedbackGenerator *tick;
    if (!tick) tick = [UISelectionFeedbackGenerator new];
    [tick selectionChanged];
}

UIColor *SGGrey(void) {
    static UIColor *grey;
    if (!grey) grey = pair([UIColor colorWithRed:0x3C / 255.0 green:0x3C / 255.0 blue:0x43 / 255.0 alpha:0.66],
                           [UIColor colorWithRed:0xEB / 255.0 green:0xEB / 255.0 blue:0xF5 / 255.0 alpha:0.6]);
    return grey;
}

// The system's typeface, grown with Dynamic Type through the accessibility sizes, with no cap: the rows laid out by
// hand measure their text from these fonts.
static UIFont *scaled(UIFontTextStyle style, CGFloat size, UIFontWeight weight) {
    return [[UIFontMetrics metricsForTextStyle:style] scaledFontForFont:[UIFont systemFontOfSize:size weight:weight]];
}

UIFont *SGTitleFont(void) { return scaled(UIFontTextStyleBody, 17, UIFontWeightRegular); }
UIFont *SGSubtitleFont(void) { return scaled(UIFontTextStyleFootnote, 13, UIFontWeightRegular); }
UIFont *SGHeadingFont(void) { return scaled(UIFontTextStyleTitle3, 20, UIFontWeightBold); }
UIFont *SGPageTitleFont(void) { return scaled(UIFontTextStyleLargeTitle, 28, UIFontWeightBold); }
UIFont *SGCappedFont(UIFont *font, CGFloat largest) {
    return font.pointSize > largest ? [font fontWithSize:largest] : font;
}

BOOL SGAccessibilityTextSize(void) {
    return UIContentSizeCategoryIsAccessibilityCategory(UIApplication.sharedApplication.preferredContentSizeCategory);
}

CGFloat SGTextHeight(NSString *text, UIFont *font, CGFloat width) {
    if (!text.length) return 0;
    return ceil([text boundingRectWithSize:CGSizeMake(MAX(1, width), CGFLOAT_MAX) options:NSStringDrawingUsesLineFragmentOrigin
                                attributes:@{NSFontAttributeName: font} context:nil].size.height);
}

CGFloat SGSliderTextHeight(NSString *title, NSString *subtitle, CGFloat width) {
    CGFloat line = ceil(SGTitleFont().lineHeight);
    CGFloat height = SGAccessibilityTextSize() ? SGTextHeight(title, SGTitleFont(), width) + line : line;
    return height + SGTextHeight(subtitle, SGSubtitleFont(), width);
}

CGFloat SGLayOutSliderText(UILabel *title, UILabel *value, UILabel *subtitle, CGFloat x, CGFloat y, CGFloat width) {
    CGFloat line = ceil(title.font.lineHeight);
    BOOL stacked = SGAccessibilityTextSize();
    title.numberOfLines = stacked ? 0 : 1;
    title.adjustsFontSizeToFitWidth = !stacked;
    title.minimumScaleFactor = 0.8;
    value.textAlignment = stacked ? NSTextAlignmentNatural : NSTextAlignmentRight;
    if (stacked) {
        CGFloat height = SGTextHeight(title.text, title.font, width);
        title.frame = CGRectMake(x, y, width, height);
        y += height;
        value.frame = CGRectMake(x, y, width, line);
    } else {
        [value sizeToFit];
        CGFloat valueWidth = MIN(width, MAX(value.bounds.size.width, 44));
        value.frame = CGRectMake(x + width - valueWidth, y, valueWidth, line);
        title.frame = CGRectMake(x, y, MAX(1, CGRectGetMinX(value.frame) - x - 8), line);
    }
    y += line;
    if (subtitle && !subtitle.hidden && subtitle.text.length) {
        subtitle.numberOfLines = 0;
        CGFloat height = SGTextHeight(subtitle.text, subtitle.font, width);
        subtitle.frame = CGRectMake(x, y, width, height);
        y += height;
    }
    return y;
}

UIFont *SGSpotifyListFont(BOOL drawer) { return sg_spotifyFont[drawer] ?: [UIFont systemFontOfSize:13 weight:UIFontWeightBold]; }

UIImageView *SGSymbolView(NSString *name, CGFloat size, UIImageSymbolWeight weight, CGFloat box) {
    UIImage *image = [UIImage systemImageNamed:name withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:size weight:weight]];
    UIImageView *view = [[UIImageView alloc] initWithImage:image];
    view.tintColor = SGInk();
    view.contentMode = UIViewContentModeCenter;
    view.frame = CGRectMake(0, 0, box, box);
    return view;
}

UIView *SGNote(NSString *text) {
    UILabel *label = [UILabel new];
    label.text = SGL(text);
    label.font = SGSubtitleFont();
    label.adjustsFontForContentSizeCategory = YES;
    label.textColor = SGGrey();
    label.numberOfLines = 0;
    UIView *wrapper = [UIView new];
    [wrapper addSubview:label];
    return wrapper;
}

// Header and footer views keep the height they are given, so size them to their text. Only the
// size is compared: the table moves the footer's origin itself, and reassigning on that would
// loop forever.
void SGFitNote(UITableView *table, UIView *wrapper, CGFloat top, CGFloat bottom) {
    UILabel *label = wrapper.subviews.firstObject;
    label.font = SGSubtitleFont();
    CGFloat inset = SGPageEdge;
    CGFloat width = table.bounds.size.width - 2 * inset;
    CGFloat height = ceil([label sizeThatFits:CGSizeMake(width, CGFLOAT_MAX)].height);
    label.frame = CGRectMake(inset, top, width, height);
    CGSize size = CGSizeMake(table.bounds.size.width, top + height + bottom);
    if (CGSizeEqualToSize(wrapper.bounds.size, size)) return;
    wrapper.frame = (CGRect){wrapper.frame.origin, size};
    if (wrapper == table.tableHeaderView) table.tableHeaderView = wrapper;
    else table.tableFooterView = wrapper;
}

static CGFloat barsHeight(UIView *view) {
    UIWindow *window = view.window;
    __block CGFloat top = window.bounds.size.height;
    SGForEachView(window, ^(UIView *v) {
        NSString *name = NSStringFromClass(v.class);
        BOOL bar = [name containsString:@"NowPlaying_BarPageImpl"] || [name isEqualToString:@"_TtC23NavigationUI_TabBarImpl10TabBarView"];
        if (!bar || v.hidden || v.alpha == 0 || v.bounds.size.height == 0) return;
        top = MIN(top, SGFrameIn(v, window).origin.y);
    });
    return window.bounds.size.height - top;
}

// The now playing bar and the tab bar float over the content, and the safe area does not cover
// them, so the pages inset themselves by however much of the window the bars take.
void SGInsetForBars(UITableView *table) {
    CGFloat bottom = MAX(0, barsHeight(table) - table.safeAreaInsets.bottom);
    if (table.contentInset.bottom == bottom) return;
    UIEdgeInsets inset = table.contentInset;
    inset.bottom = bottom;
    table.contentInset = inset;
    table.verticalScrollIndicatorInsets = inset;
}

// The pages follow the running look's accent color, read here by its key so the page framework depends on no
// layer: the native look's (Native/Appearance) or the redesign's (Redesigned/Kit/SGRAccent.h).
static NSString *const kAccentKey = @"spotifyglass.accent";
static NSString *const kRedesignAccentKey = @"spotifyglass.redesign.accent";

static UIColor *lookAccent(void) {
    NSInteger rgb = SGInt(SGRedesignedUI() ? kRedesignAccentKey : kAccentKey, -1);
    if (rgb < 0 || rgb > 0xFFFFFF) return nil;
    return [UIColor colorWithRed:((rgb >> 16) & 0xFF) / 255.0 green:((rgb >> 8) & 0xFF) / 255.0 blue:(rgb & 0xFF) / 255.0 alpha:1];
}

UIColor *SGGreen(void) { return lookAccent() ?: [UIColor colorWithRed:0x1E / 255.0 green:0xD7 / 255.0 blue:0x60 / 255.0 alpha:1]; }
// Relative sRGB luminance, shared by filled controls and small marks on the dark cards.
static CGFloat luminance(UIColor *color) {
    CGFloat r = 0, g = 0, b = 0, a = 1;
    [color getRed:&r green:&g blue:&b alpha:&a];
    CGFloat (^linear)(CGFloat) = ^CGFloat(CGFloat c) { return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4); };
    return 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b);
}

UIColor *SGOnAccent(void) {
    CGFloat light = luminance(SGGreen());
    return (light + 0.05) / 0.05 >= 1.05 / (light + 0.05) ? UIColor.blackColor : UIColor.whiteColor;
}

UIColor *SGAccentMark(void) {
    CGFloat a = luminance(SGGreen()) + 0.05, b = luminance(SGPageTone(SGPageBackground())) + 0.05;
    CGFloat contrast = a > b ? a / b : b / a;
    return contrast >= (UIAccessibilityDarkerSystemColorsEnabled() ? 4.5 : SGPageLight() ? 2.2 : 3) ? SGGreen() : SGInk();
}

UIColor *SGRed(void) {
    return pair([UIColor colorWithRed:0xD7 / 255.0 green:0x26 / 255.0 blue:0x1C / 255.0 alpha:1],
                [UIColor colorWithRed:0xFF / 255.0 green:0x45 / 255.0 blue:0x3A / 255.0 alpha:1]);
}
// One ground for the page and everything on it: a row is not on a card.
UIColor *SGPageBackground(void) {
    static UIColor *ground;
    if (!ground) ground = pair(UIColor.whiteColor, [UIColor colorWithRed:0x1C / 255.0 green:0x1C / 255.0 blue:0x1E / 255.0 alpha:1]);
    return ground;
}
UIColor *SGCardBackground(void) { return SGPageBackground(); }

const CGFloat SGTileRowInset = SGRowEdge + 30 + 14;

NSString *SGOutlineSymbol(NSString *name) {
    NSRange fill = [name rangeOfString:@".fill"];
    if (fill.location == NSNotFound) return name;
    static NSMutableDictionary<NSString *, NSString *> *known;
    if (!known) known = [NSMutableDictionary dictionary];
    NSString *plain = known[name];
    if (!plain) {
        plain = [name stringByReplacingCharactersInRange:fill withString:@""];
        if (![UIImage systemImageNamed:plain]) plain = name;
        known[name] = plain;
    }
    return plain;
}

UIImage *SGRowSymbol(NSString *name) {
    UIImageSymbolConfiguration *config = [UIImageSymbolConfiguration configurationWithPointSize:20 weight:UIImageSymbolWeightRegular];
    return [UIImage systemImageNamed:SGOutlineSymbol(name) withConfiguration:config] ?: [UIImage systemImageNamed:@"gearshape" withConfiguration:config];
}

UIImageView *SGChevronView(void) {
    UIImageView *chevron = SGSymbolView(@"chevron.right", 13, UIImageSymbolWeightSemibold, 16);
    chevron.tintColor = SGInkAlpha(0.35);
    return chevron;
}

static const CGFloat kHeadingFoot = 8;
CGFloat SGSectionHeaderHeight(void) { return ceil(SGHeadingFont().lineHeight) + 28 + kHeadingFoot; }
const CGFloat SGSectionGap = 16;

// Every page below draws the same row: a 17pt title over a 13pt gray subtitle, with an optional outlined symbol in the
// leading slot.
void SGFillCell(UITableViewCell *cell, NSString *title, NSString *subtitle, UIColor *color, NSString *symbolName) {
    UIListContentConfiguration *content = [UIListContentConfiguration subtitleCellConfiguration];
    content.text = title;
    content.secondaryText = subtitle;
    content.textProperties.font = SGTitleFont();
    content.textProperties.color = color ?: SGInk();
    content.secondaryTextProperties.font = SGSubtitleFont();
    content.secondaryTextProperties.color = SGGrey();
    content.textToSecondaryTextVerticalPadding = 3;
    content.directionalLayoutMargins = NSDirectionalEdgeInsetsMake(11, SGRowEdge, 11, SGRowEdge);
    if (symbolName) {
        content.image = SGRowSymbol(symbolName);
        content.imageProperties.tintColor = color ?: SGInk();
        content.imageProperties.reservedLayoutSize = CGSizeMake(30, 0);
        content.imageToTextPadding = 14;
    }
    cell.contentConfiguration = content;
    cell.backgroundColor = SGCardBackground();
    cell.accessoryView = nil;
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
}

UIView *SGSectionHeader(UITableView *table, NSString *title) {
    return SGSectionHeaderAsIs(table, SGL(title));
}

UIView *SGSectionHeaderAsIs(UITableView *table, NSString *title) {
    UILabel *label = [UILabel new];
    label.text = title;
    label.font = SGHeadingFont();
    label.adjustsFontForContentSizeCategory = YES;
    label.adjustsFontSizeToFitWidth = YES;
    label.minimumScaleFactor = 0.75;
    label.accessibilityTraits = UIAccessibilityTraitHeader;
    label.textColor = SGInk();
    // On the header's foot, however tall Dynamic Type makes the line.
    CGFloat height = ceil(label.font.lineHeight);
    label.frame = CGRectMake(SGRowEdge, SGSectionHeaderHeight() - kHeadingFoot - height, table.bounds.size.width - 2 * SGRowEdge, height);
    label.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, table.bounds.size.width, SGSectionHeaderHeight())];
    [header addSubview:label];
    return header;
}

static const CGFloat kFooterTop = 8, kFooterBottom = 4;

static CGFloat footerTextHeight(UITableView *table, NSString *text) {
    // An inset grouped table narrows its footers by its side margins, and the label wraps at that width.
    CGFloat inset = table.style == UITableViewStyleInsetGrouped ? table.layoutMargins.left + table.layoutMargins.right : 0;
    CGFloat width = MAX(table.bounds.size.width - inset - 2 * SGRowEdge, 100);
    return ceil([text boundingRectWithSize:CGSizeMake(width, CGFLOAT_MAX)
                                   options:NSStringDrawingUsesLineFragmentOrigin
                                attributes:@{NSFontAttributeName: SGSubtitleFont()}
                                   context:nil].size.height);
}

UIView *SGSectionFooter(UITableView *table, NSString *text) {
    UILabel *label = [UILabel new];
    label.text = text;
    label.font = SGSubtitleFont();
    label.adjustsFontForContentSizeCategory = YES;
    label.textColor = SGGrey();
    label.numberOfLines = 0;
    label.frame = CGRectMake(SGRowEdge, kFooterTop, table.bounds.size.width - 2 * SGRowEdge, footerTextHeight(table, text));
    label.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    UIView *footer = [[UIView alloc] initWithFrame:CGRectMake(0, 0, table.bounds.size.width, SGSectionFooterHeight(table, text))];
    [footer addSubview:label];
    return footer;
}

CGFloat SGSectionFooterHeight(UITableView *table, NSString *text) {
    return kFooterTop + footerTextHeight(table, text) + kFooterBottom;
}

// What stands at a row's trailing edge stands on the page's: the system keeps it off the cell's edge by margins of its own,
// which differ between phones.
@interface SGRowCell : UITableViewCell
@end

@implementation SGRowCell {
    __weak UIView *_placed;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    UIView *accessory = self.accessoryView;
    if (!accessory || self.editing) return;
    CGRect frame = accessory.frame;
    BOOL rtl = self.effectiveUserInterfaceLayoutDirection == UIUserInterfaceLayoutDirectionRightToLeft;
    // The chevron's glyph is narrower than its box, so the box goes over the edge by what is empty of it.
    CGFloat over = [accessory isKindOfClass:UIControl.class] ? 0 : [accessory.subviews.lastObject isKindOfClass:UIImageView.class] || [accessory isKindOfClass:UIImageView.class] ? 3 : 0;
    frame.origin.x = rtl ? SGRowEdge - over : self.bounds.size.width - SGRowEdge - frame.size.width + over;
    if (!CGRectEqualToRect(accessory.frame, frame)) accessory.frame = frame;
    // The pass an accessory first comes in is not the last word on where it stands.
    if (_placed == accessory) return;
    _placed = accessory;
    __weak SGRowCell *weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{ [weakSelf setNeedsLayout]; });
}
@end

UITableViewCell *SGDequeueCell(UITableView *table, NSString *identifier) {
    return [table dequeueReusableCellWithIdentifier:identifier]
        ?: [[SGRowCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:identifier];
}

// The rows' titles are the font most of the list's labels between 13 and 18 pt have: 13 pt in 9.1.78's settings
// list (App/ModSettings.x), larger in the drawer and in 9.1.90's, where the 13 pt subtitles are as many as the
// titles, so a tie goes to the larger. The drawer's 13 pt labels count only when it has no larger one: the
// first 13 pt label, which it once took, was there a badge another tweak adds, bold, and the row read smaller and
// heavier than its neighbours (the phone, 2026-10-23).
BOOL SGAdoptFonts(UIView *list, UIView *row, BOOL drawer) {
    if (sg_spotifyFont[drawer]) return NO;
    NSCountedSet<UIFont *> *titles = [NSCountedSet set];
    __block UIFont *best = nil, *small = nil;
    SGForEachView(list, ^(UIView *v) {
        if (![v isKindOfClass:UILabel.class] || SGIsInside(v, row)) return;
        UILabel *label = (UILabel *)v;
        CGFloat size = label.font.pointSize;
        if (label.text.length < 2 || size < 13 || size > 18) return;
        if (drawer && size < 14) {
            if (!small) small = label.font;
            return;
        }
        [titles addObject:label.font];
        NSUInteger count = [titles countForObject:label.font], most = [titles countForObject:best];
        if (!best || count > most || (count == most && size > best.pointSize)) best = label.font;
    });
    sg_spotifyFont[drawer] = best ?: small;
    return sg_spotifyFont[drawer] != nil;
}

UIViewController *SGTopController(void) {
    UIViewController *top = nil;
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class]) continue;
        for (UIWindow *window in ((UIWindowScene *)scene).windows) {
            if (window.hidden) continue;
            if (!top || window.isKeyWindow) top = window.rootViewController;
        }
    }
    while (top.presentedViewController) top = top.presentedViewController;
    return top;
}

BOOL SGIsAlertController(UIViewController *controller) {
    return [controller isKindOfClass:UIAlertController.class] || [controller conformsToProtocol:@protocol(SGAlertScreen)];
}

@interface SGPopoverStyle : NSObject <UIPopoverPresentationControllerDelegate>
@end

@implementation SGPopoverStyle
- (UIModalPresentationStyle)adaptivePresentationStyleForPresentationController:(UIPresentationController *)controller
                                                               traitCollection:(UITraitCollection *)traits {
    return UIModalPresentationNone;
}
@end

void SGPresentPopover(UIViewController *panel, UIView *from) {
    if (!from.window) return;
    static SGPopoverStyle *style;
    if (!style) style = [SGPopoverStyle new];
    panel.modalPresentationStyle = UIModalPresentationPopover;
    UIPopoverPresentationController *popover = panel.popoverPresentationController;
    popover.sourceView = from;
    popover.sourceRect = from.bounds;
    popover.permittedArrowDirections = UIPopoverArrowDirectionUp | UIPopoverArrowDirectionDown;
    popover.delegate = style;
    SGPresentDark(panel);
    __block int tries = 0;
    __block void (^present)(void);
    present = ^{
        UIViewController *top = SGTopController();
        if ((top.isBeingDismissed || top.isBeingPresented || top.transitionCoordinator) && ++tries < 20) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.05 * NSEC_PER_SEC)), dispatch_get_main_queue(), present);
            return;
        }
        present = nil;
        [top presentViewController:panel animated:YES completion:nil];
    };
    dispatch_async(dispatch_get_main_queue(), present);
}

// The fork's repo. Its links stay hidden while this is nil.
NSString *const SGRepoURL = @"https://github.com/fuckmmw-afk/aura-spotify";

void SGOpenURL(NSString *url) {
    NSURL *target = url ? [NSURL URLWithString:url] : nil;
    if (!target) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        [UIApplication.sharedApplication openURL:target options:@{} completionHandler:nil];
    });
}

void SGOfferRestart(NSString *message) {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:SGL(@"Restart Spotify") message:SGL(message) preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:SGL(@"Later") style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:SGL(@"Restart now") style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) { SGRestartSpotify(); }]];
    [SGTopController() presentViewController:alert animated:YES completion:nil];
}
