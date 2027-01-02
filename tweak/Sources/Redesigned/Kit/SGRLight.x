// Original Aura contributions © 2026 fuckmmw. See /NOTICE for the GPL v3 §7(b) attribution term.
// Light pages. Spotify paints for black only, and paints whenever it likes: a row gets its #121212 back as the list
// starts to scroll, its white text as it is reused, a pin's white glyph after its model lands. Recolouring from a
// page's layout passes was always one paint behind (black rows with black text, white pins on white), so the colours
// are turned where they are set.
//
// A page is marked once (SGRLightPage) with a trait of the mod's own, which UIKit hands down to everything in it and
// to nothing else: the player, the sheets and a page nobody marked stay as they are, though the system is light there
// too. Below iOS 17 there are no such traits, and the mark is looked for up the superviews.
#import <objc/runtime.h>
#import "Core/SGCore.h"
#import "Settings/SGPage.h"
#import "SGRKit.h"
#import "Shared/Player/PlayerEvents.h"

@interface SGRLightTrait : NSObject <UINSIntegerTraitDefinition>
@end
@implementation SGRLightTrait
+ (NSInteger)defaultValue { return 0; }
+ (BOOL)affectsColorAppearance { return YES; }
+ (NSString *)name { return @"AuraLightPage"; }
+ (NSString *)identifier { return @"space.fuckmmw.aura.lightPage"; }
@end

static char kPageKey, kPairKey, kInkedKey, kPaneKey;
static NSHashTable<UIView *> *sg_pages;
// The mod's own settings pages while they are light: drawn for white by themselves, so nothing in them is repainted, and
// only the clock over them is turned.
static NSHashTable<UIView *> *sg_own;
static BOOL sg_marked;   // a page or a control has been marked this launch

// 0 outside of a light page, 1 in a page, 2 in a sheet: its own pane is the ground there, so its bands go clear.
static NSInteger lightKind(UIView *view) {
    if (!view || !sg_marked) return 0;
    if (@available(iOS 17.0, *)) return [view.traitCollection valueForNSIntegerTrait:SGRLightTrait.class];
    for (UIView *v = view; v; v = v.superview) {
        NSNumber *kind = objc_getAssociatedObject(v, &kPageKey);
        if (kind) return kind.integerValue;
    }
    return 0;
}

BOOL SGRLightIn(UIView *view) { return lightKind(view) != 0; }

static void turnPainted(UIView *view, int depth);

static void lightPage(UIView *page, NSInteger kind) {
    if (!page || !SGRMusicLight() || objc_getAssociatedObject(page, &kPageKey)) return;
    objc_setAssociatedObject(page, &kPageKey, @(kind), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (!sg_pages) sg_pages = [NSHashTable weakObjectsHashTable];
    [sg_pages addObject:page];
    sg_marked = YES;
    page.overrideUserInterfaceStyle = UIUserInterfaceStyleLight;
    if (@available(iOS 17.0, *)) [page.traitOverrides setNSIntegerValue:kind forTrait:SGRLightTrait.class];
    static BOOL logged;
    if (!logged) SGLog(@"light: first page %@", page.class);
    logged = YES;
    // What was painted before the mark, now and once the pass that marked it is over.
    turnPainted(page, 0);
    __weak UIView *weak = page;
    dispatch_async(dispatch_get_main_queue(), ^{ if (weak) turnPainted(weak, 0); });
}

void SGRLightControl(UIView *control) {
    if (!control || !SGRMusicLight() || objc_getAssociatedObject(control, &kPageKey)) return;
    objc_setAssociatedObject(control, &kPageKey, @1, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    sg_marked = YES;
    control.overrideUserInterfaceStyle = UIUserInterfaceStyleLight;
    if (@available(iOS 17.0, *)) [control.traitOverrides setNSIntegerValue:1 forTrait:SGRLightTrait.class];
    [control setNeedsLayout];
}

void SGPageLightStatus(UIView *page) {
    if (!page || !SGRMusicLight()) return;
    if (!sg_own) sg_own = [NSHashTable weakObjectsHashTable];
    [sg_own addObject:page];
}

void SGRLightPage(UIView *page) { lightPage(page, 1); }
void SGRLightSheet(UIView *pane) { lightPage(pane, 2); }

UIColor *SGRLightPair(UIColor *light, UIColor *dark) {
    if (!SGRMusicLight()) return dark;
    if (@available(iOS 17.0, *)) {
        UIColor *pair = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *traits) {
            return [traits valueForNSIntegerTrait:SGRLightTrait.class] != 0 ? light : dark;
        }];
        objc_setAssociatedObject(pair, &kPairKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return pair;
    }
    return dark;
}

#pragma mark - text and glyphs

static BOOL neutral(UIColor *color, CGFloat *shade, CGFloat *alpha) {
    CGFloat r, g, b, a;
    if (![color getRed:&r green:&g blue:&b alpha:&a] || a <= 0.01) return NO;
    if (MAX(MAX(r, g), b) - MIN(MIN(r, g), b) > 0.045) return NO;
    *shade = g;
    *alpha = a;
    return YES;
}

// White text keeps its white over a picture or a coloured card: the genre tiles, a cover's caption, a badge.
static BOOL onPicture(UIView *view) {
    UIView *below = view;
    NSUInteger steps = 0;
    for (UIView *up = view.superview; up && steps++ < 9; below = up, up = up.superview) {
        CGPoint middle = [view convertPoint:CGPointMake(CGRectGetMidX(view.bounds), CGRectGetMidY(view.bounds)) toView:up];
        for (UIView *sub in up.subviews) {
            if (sub == below) break;
            if (sub.hidden || sub.alpha < 0.1 || !CGRectContainsPoint(sub.frame, middle)) continue;
            if (sub.bounds.size.width < 40 || sub.bounds.size.height < 40) continue;
            if (SGClassNamed(sub.class, @"ImageView") && !SGClassNamed(sub.class, @"IconView")) return YES;
        }
        CGFloat shade, alpha;
        UIColor *ground = up.backgroundColor;
        if (ground && CGColorGetAlpha(ground.CGColor) > 0.85 && !neutral(ground, &shade, &alpha)) return YES;
        if ([up isKindOfClass:UICollectionViewCell.class] || [up isKindOfClass:UITableViewCell.class] ||
            [up isKindOfClass:UIScrollView.class] || objc_getAssociatedObject(up, &kPageKey)) return NO;
    }
    return NO;
}

static UIColor *inkFor(UIColor *color) {
    CGFloat shade, alpha;
    if (!color || !neutral(color, &shade, &alpha) || shade <= 0.55) return nil;
    return shade >= 0.92 && alpha >= 0.86 ? SGRMusicInk() : SGRMusicDetail();
}

UIColor *SGRLightInk(UIColor *color, UIView *view) {
    if (!SGRMusicLight() || !color || objc_getAssociatedObject(color, &kPairKey)) return color;
    UIColor *ink = inkFor(color);
    return ink && SGRLightIn(view) && !onPicture(view) ? ink : color;
}

static NSAttributedString *inked(NSAttributedString *text) {
    __block NSMutableAttributedString *made = nil;
    [text enumerateAttribute:NSForegroundColorAttributeName inRange:NSMakeRange(0, text.length) options:0
                  usingBlock:^(UIColor *color, NSRange range, BOOL *stop) {
        if (!color || objc_getAssociatedObject(color, &kPairKey)) return;
        UIColor *ink = inkFor(color);
        if (!ink) return;
        if (!made) made = [text mutableCopy];
        [made addAttribute:NSForegroundColorAttributeName value:ink range:range];
    }];
    return made;
}

// A label given its text before it had a place: judged as it comes into the window, and once more after a layout, when
// its frame says whether it lies on a picture. The colour it had is kept for that.
static void inkLabel(UILabel *label) {
    if (!label.window || !SGRLightIn(label)) return;
    id before = objc_getAssociatedObject(label, &kInkedKey);
    if (before) {
        if (label.bounds.size.width > 1 && onPicture(label)) {
            objc_setAssociatedObject(label, &kInkedKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            if ([before isKindOfClass:UIColor.class]) label.textColor = before;
            else if ([[before string] isEqualToString:label.attributedText.string]) label.attributedText = before;
        }
        return;
    }
    NSAttributedString *text = label.attributedText;
    if (!text.length || onPicture(label)) {
        // Empty for now: the colour its text will come in.
        UIColor *ink = text.length || objc_getAssociatedObject(label.textColor, &kPairKey) ? nil : inkFor(label.textColor);
        if (ink && !onPicture(label)) label.textColor = ink;
        return;
    }
    NSAttributedString *made = inked(text);
    if (!made) return;
    // One colour all through is set as the label's own, so a text given later comes in it too.
    NSRange run;
    UIColor *whole = [text attribute:NSForegroundColorAttributeName atIndex:0 longestEffectiveRange:&run inRange:NSMakeRange(0, text.length)];
    BOOL uniform = whole && run.length == text.length;
    objc_setAssociatedObject(label, &kInkedKey, uniform ? (id)whole : text, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (uniform) label.textColor = inkFor(whole);
    else label.attributedText = made;
}

%hook UILabel
- (void)setTextColor:(UIColor *)color {
    if (!sg_pages.count) {
        %orig;
        return;
    }
    UIColor *ink = ((UIView *)self).window ? SGRLightInk(color, (UIView *)self) : color;
    // What it came in, for a label that turns out to lie on a picture. Off screen it is judged as it comes back.
    if (ink != color || !((UIView *)self).window) objc_setAssociatedObject(self, &kInkedKey, ink != color ? color : nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    %orig(ink);
}
- (void)setAttributedText:(NSAttributedString *)text {
    UIView *label = (UIView *)self;
    if (!sg_pages.count || !text.length || !label.window || !SGRLightIn(label)) {
        if (sg_pages.count && !label.window) objc_setAssociatedObject(self, &kInkedKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        %orig;
        return;
    }
    NSAttributedString *made = onPicture(label) ? nil : inked(text);
    if (made) objc_setAssociatedObject(self, &kInkedKey, text, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    %orig(made ?: text);
}
- (void)didMoveToWindow {
    %orig;
    if (sg_pages.count) inkLabel((UILabel *)self);
}
- (void)layoutSubviews {
    %orig;
    if (sg_pages.count) inkLabel((UILabel *)self);
}
%end

%hook UIImageView
- (void)setTintColor:(UIColor *)color {
    %orig(sg_pages.count && ((UIView *)self).window ? SGRLightInk(color, (UIView *)self) : color);
}
%end

#pragma mark - grounds

// Core Graphics alone: read for every colour any layer is given.
static BOOL darkNeutral(CGColorRef color, CGFloat *shade) {
    if (!color || CFGetTypeID(color) != CGColorGetTypeID() || CGColorGetAlpha(color) < 0.92) return NO;
    const CGFloat *c = CGColorGetComponents(color);
    size_t n = CGColorGetNumberOfComponents(color);
    if (n == 2) { *shade = c[0]; return c[0] <= 0.24; }
    if (n != 4) return NO;
    *shade = c[1];
    return c[1] <= 0.24 && fabs(c[0] - c[1]) < 0.03 && fabs(c[1] - c[2]) < 0.03;
}

// The thin white film Spotify lays a pill or a card out with: nothing at all on white, so it is the same film in black.
static BOOL faintWhite(CGColorRef color, CGFloat *alpha) {
    if (!color || CFGetTypeID(color) != CGColorGetTypeID()) return NO;
    *alpha = CGColorGetAlpha(color);
    return *alpha >= 0.04 && SGIsFaintWhite(color);
}

static BOOL onGlass(UIView *view) {
    for (int i = 0; view && i < 3; i++, view = view.superview) if ([view isKindOfClass:UIVisualEffectView.class]) return YES;
    return NO;
}

static UIColor *groundFor(CGFloat shade, UIView *view) {
    if (lightKind(view) == 2 && (view.bounds.size.width < 1 || view.bounds.size.width > 200)) return UIColor.clearColor;
    return shade < 0.105 ? SGRMusicBase() : SGRMusicFill();
}

%hook CALayer
- (void)setBackgroundColor:(CGColorRef)color {
    CGFloat shade = 0, film = 0;
    if (!sg_pages.count || (!darkNeutral(color, &shade) && !faintWhite(color, &film)) || !NSThread.isMainThread) {
        %orig;
        return;
    }
    UIView *view = (UIView *)self.delegate;
    if (![view isKindOfClass:UIView.class] || view.layer != self || [view isKindOfClass:UIImageView.class] || !SGRLightIn(view)) {
        %orig;
        return;
    }
    if (film > 0 && (onGlass(view) || onPicture(view))) {
        %orig;
        return;
    }
    UIColor *ground = film > 0 ? [UIColor colorWithWhite:0 alpha:MIN(0.12, film * 0.6)] : groundFor(shade, view);
    %orig(ground.CGColor);
}
%end

%hook CAGradientLayer
- (void)setColors:(NSArray *)colors {
    UIView *view = sg_pages.count && NSThread.isMainThread ? (UIView *)self.delegate : nil;
    if (![view isKindOfClass:UIView.class] || !SGRLightIn(view)) {
        %orig;
        return;
    }
    // A fade into the page's own surface, told from a scrim over a picture by its end being solid.
    CGFloat shade;
    if (!darkNeutral((__bridge CGColorRef)colors.lastObject, &shade) && !darkNeutral((__bridge CGColorRef)colors.firstObject, &shade)) {
        %orig;
        return;
    }
    NSMutableArray *mapped = [NSMutableArray array];
    for (id entry in colors) {
        CGFloat value, alpha;
        UIColor *color = [UIColor colorWithCGColor:(__bridge CGColorRef)entry];
        BOOL dark = neutral(color, &value, &alpha) ? value <= 0.24 : CGColorGetAlpha((__bridge CGColorRef)entry) <= 0.01;
        [mapped addObject:dark ? (id)[SGRMusicBase() colorWithAlphaComponent:CGColorGetAlpha((__bridge CGColorRef)entry)].CGColor : entry];
    }
    %orig(mapped);
}
%end

static void turnPainted(UIView *view, int depth) {
    if (depth > 28 || [view isKindOfClass:UIVisualEffectView.class]) return;
    if ([view isKindOfClass:UILabel.class]) inkLabel((UILabel *)view);
    CGFloat shade;
    CGColorRef paint = view.layer.backgroundColor;
    CGFloat film;
    if (faintWhite(paint, &film) && !onGlass(view)) view.layer.backgroundColor = paint;   // through the hook
    else if (darkNeutral(paint, &shade) && ![view isKindOfClass:UIImageView.class]) view.backgroundColor = groundFor(shade, view);
    for (UIView *sub in view.subviews) turnPainted(sub, depth + 1);
}

BOOL SGRIsPageGround(CGColorRef color) {
    if (SGIsBaseSurface(color)) return YES;
    if (!sg_pages.count || !color || CFGetTypeID(color) != CGColorGetTypeID() || CGColorGetAlpha(color) < 0.95) return NO;
    const CGFloat *c = CGColorGetComponents(color);
    size_t n = CGColorGetNumberOfComponents(color);
    for (size_t i = 0; i + 1 < n; i++) if (c[i] < 0.995) return NO;
    return n == 2 || n == 4;
}

// A blur made for black, turned into the plain gray iOS 18's Music sets its round buttons and pills on.
BOOL SGRLightPane(UIView *pane) {
    if (!SGRLightIn(pane)) return NO;
    if ([pane isKindOfClass:UIVisualEffectView.class] && !objc_getAssociatedObject(pane, &kPaneKey)) {
        objc_setAssociatedObject(pane, &kPaneKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        UIVisualEffectView *blur = (UIVisualEffectView *)pane;
        blur.overrideUserInterfaceStyle = UIUserInterfaceStyleLight;
        // An effect of nil is a pane shown later by its effect (SGRShowGlass).
        if (blur.effect) blur.effect = [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemThinMaterialLight];
        blur.contentView.backgroundColor = [SGRMusicFill() colorWithAlphaComponent:0.82];
    }
    return YES;
}

#pragma mark - status bar

// The clock is white all over Spotify. Black while a light page is the one under it.
static NSArray<UIView *> *litPages(void) {
    return sg_own.count ? [sg_own.allObjects arrayByAddingObjectsFromArray:sg_pages.allObjects ?: @[]] : sg_pages.allObjects;
}

static BOOL anyLit(void) { return sg_pages.count || sg_own.count; }

static BOOL lightPageUnder(UIView *root) {
    if (!root.window || SGPlayerIsOpen()) return NO;
    for (UIView *page in litPages()) {
        if (!page.window || page.window != root.window || ![page isDescendantOfView:root]) continue;
        CGRect frame = [page convertRect:page.bounds toView:nil];
        CGPoint clock = CGPointMake(CGRectGetMidX(root.window.bounds), 20);
        if (!CGRectContainsPoint(frame, clock) || !SGShownUnder(page, nil)) continue;
        return YES;
    }
    return NO;
}

static void answerFor(UIViewController *controller) {
    static NSMutableSet<Class> *answered;
    if (!answered) answered = [NSMutableSet set];
    Class cls = controller.class;
    if (!controller || [answered containsObject:cls]) return;
    for (Class up = cls; up; up = class_getSuperclass(up)) if ([answered containsObject:up]) return;
    [answered addObject:cls];
    SEL sel = @selector(preferredStatusBarStyle);
    Method method = class_getInstanceMethod(cls, sel);
    IMP own = method_getImplementation(method);
    IMP mine = imp_implementationWithBlock(^UIStatusBarStyle(UIViewController *self_) {
        if (anyLit() && lightPageUnder(self_.viewIfLoaded)) return UIStatusBarStyleDarkContent;
        return ((UIStatusBarStyle (*)(id, SEL))own)(self_, sel);
    });
    if (!class_addMethod(cls, sel, mine, method_getTypeEncoding(method))) method_setImplementation(method, mine);
}

// The controller UIKit asks: the one childViewControllerForStatusBarStyle leads to from the front of the window.
static void refreshStatusBar(void) {
    for (UIView *page in litPages()) {
        UIViewController *controller = page.window.rootViewController;
        if (!controller) continue;
        for (NSUInteger i = 0; i < 24 && controller; i++) {
            answerFor(controller);
            UIViewController *next = controller.childViewControllerForStatusBarStyle;
            if (!next || next == controller) break;
            controller = next;
        }
        [page.window.rootViewController setNeedsStatusBarAppearanceUpdate];
        [controller setNeedsStatusBarAppearanceUpdate];
        return;
    }
}

%hook UINavigationController
- (void)viewDidLayoutSubviews {
    %orig;
    if (anyLit()) refreshStatusBar();
}
%end

%hook UIViewController
- (void)viewDidAppear:(BOOL)animated {
    %orig;
    if (anyLit()) dispatch_async(dispatch_get_main_queue(), ^{ refreshStatusBar(); });
}
- (void)viewDidDisappear:(BOOL)animated {
    %orig;
    if (anyLit()) dispatch_async(dispatch_get_main_queue(), ^{ refreshStatusBar(); });
}
%end

%ctor {
    // Asked again by SGRMusicLight once the screen is there; the hooks cost one count while no page is marked.
    if (!SGRedesignedUI() || SGInt(SGRKeyMusicTheme, 0) == 2) return;
    %init;
}
