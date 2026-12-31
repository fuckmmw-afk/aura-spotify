// Original Aura contributions © 2026 fuckmmw. See /NOTICE for the GPL v3 §7(b) attribution term.
// Apple icons (Appearance): every one of Spotify's glyphs that has an SF Symbol of the same meaning is drawn as that
// symbol, in the color Spotify gives the glyph, all over the app: the tab bar, the rows' buttons, the pages' headers,
// menus and the player. A glyph without a counterpart in the table below (brand logos, playback speeds) stays Spotify's.
//
// All of Spotify's glyphs are SPTEncoreIconView (SpotifyShared.framework, a Swift class): it keeps the glyph as a Swift
// Encore.Icon in its `icon` ivar (offset 8 in 9.1.90) and draws it into its own layer's contents in layoutSubviews,
// in foregroundColor, or activeForegroundColor while isActive. Encore.Icon has no name Objective-C can read, but there
// is one object per glyph, and +[SPTEncoreIcon <name>] (581 class methods in 9.1.90) wraps that same object in its own
// `icon` ivar: so the glyph a view shows is told by identity against the wrappers of the table's names.
//
// The view keeps drawing as it does; its layer takes no contents while a template symbol
// image stands in, centred, tinted with the color Spotify would have drawn in. A view that already holds a stand-in of
// another part of the tweak (SGRGlyphView, the player's footer) is left to it.
//
// Read once at launch (SGRAppleIconsOn); the switch offers a restart.
#import <objc/runtime.h>
#import <objc/message.h>
#import "Core/SGCore.h"
#import "SGRMusic.h"
#import "Core/SGUIMode.h"
#import "Headers/SPTEncoreIconView.h"
#import "SGRKit.h"
#import "SGRGlyph.h"
#import "SGRAccent.h"
#import "Redesigned/Navbar/Navbar.h"

@interface SGRAppleIconImage : UIImageView
@end
@implementation SGRAppleIconImage
@end

static char kOverlayKey, kShownNameKey, kInTabKey, kCaptionKey, kLinkedSelection;

// A tab can change its glyph state without a layout pass or a label update.
static UIColor *tabInk(SPTEncoreIconView *icon) {
    NSNumber *linked = objc_getAssociatedObject(icon, &kLinkedSelection);
    // Never isActive, which Spotify leaves on Home whichever tab is open.
    BOOL selected = linked ? linked.boolValue : SGRTabGlyphFilled(icon);
    UIColor *ink = selected ? (SGFlag(SGRKeyTabAccent, YES) ? SGRAccent() : SGRMusicInk())
                            : [UIColor colorWithWhite:0.55 alpha:1];
    UILabel *caption = objc_getAssociatedObject(icon, &kCaptionKey);
    if (caption && ![caption.textColor isEqual:ink]) caption.textColor = ink;
    return ink;
}

void SGRBindTabCaption(UIView *icon, UILabel *caption, NSNumber *selection) {
    if (![icon isKindOfClass:NSClassFromString(@"SPTEncoreIconView")]) return;
    if (objc_getAssociatedObject(icon, &kCaptionKey) != caption)
        objc_setAssociatedObject(icon, &kCaptionKey, caption, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (objc_getAssociatedObject(icon, &kLinkedSelection) != selection)
        objc_setAssociatedObject(icon, &kLinkedSelection, selection, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    UIColor *ink = tabInk((SPTEncoreIconView *)icon);
    UIImageView *overlay = objc_getAssociatedObject(icon, &kOverlayKey);
    if (overlay && ![overlay.tintColor isEqual:ink]) overlay.tintColor = ink;
}

// Spotify's glyph name -> the SF Symbol drawn at rest, and the filled one for the glyph's -Active variant (Spotify's
// filled glyph, the open tab or a liked song). One name means the same symbol in both.
static NSDictionary<NSString *, NSArray<NSString *> *> *symbolTable(void) {
    static NSDictionary *table;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        table = @{
            // tabs and navigation
            @"home": @[@"house", @"house.fill"],
            @"search": @[@"magnifyingglass"],
            @"searchAudio": @[@"magnifyingglass"],
            @"collection": @[@"square.stack", @"square.stack.fill"],
            @"browse": @[@"square.grid.2x2", @"square.grid.2x2.fill"],
            @"gridView": @[@"square.grid.2x2", @"square.grid.2x2.fill"],
            @"gridApps": @[@"square.grid.3x3", @"square.grid.3x3.fill"],
            @"listView": @[@"list.bullet"],
            @"listText": @[@"text.alignleft"],
            @"listDetail": @[@"list.bullet.below.rectangle"],
            @"listNumerical": @[@"list.number"],
            @"menu": @[@"line.3.horizontal"],
            @"chevronDown": @[@"chevron.down"], @"chevronDownAlt": @[@"chevron.down"],
            @"chevronUp": @[@"chevron.up"], @"chevronUpAlt": @[@"chevron.up"],
            @"chevronLeft": @[@"chevron.left"], @"chevronLeftAlt": @[@"chevron.left"],
            @"chevronRight": @[@"chevron.right"], @"chevronRightAlt": @[@"chevron.right"],
            @"arrowDown": @[@"arrow.down"], @"arrowUp": @[@"arrow.up"],
            @"arrowLeft": @[@"arrow.left"], @"arrowRight": @[@"arrow.right"],
            @"arrowUpDown": @[@"arrow.up.arrow.down"],
            @"arrowTopRight": @[@"arrow.up.right"], @"arrowTopLeft": @[@"arrow.up.left"],
            @"arrowBottomRight": @[@"arrow.down.right"], @"arrowDownLeft": @[@"arrow.down.left"],
            @"externalLink": @[@"arrow.up.right.square"],
            @"fullscreen": @[@"arrow.up.left.and.arrow.down.right"],
            @"minimize": @[@"arrow.down.right.and.arrow.up.left"],
            @"cinemaModeExpand": @[@"arrow.up.left.and.arrow.down.right"],
            @"cinemaModeMinimize": @[@"arrow.down.right.and.arrow.up.left"],
            @"pictureInPicture": @[@"pip"],
            @"leave": @[@"rectangle.portrait.and.arrow.right"],
            // actions
            @"plus": @[@"plus"], @"plusAlt": @[@"plus.circle", @"plus.circle.fill"],
            @"minus": @[@"minus"], @"minusAlt": @[@"minus.circle", @"minus.circle.fill"],
            @"x": @[@"xmark"], @"xAlt": @[@"xmark.circle", @"xmark.circle.fill"],
            @"check": @[@"checkmark"],
            @"checkAlt": @[@"checkmark.circle", @"checkmark.circle.fill"],
            @"checkAltFill": @[@"checkmark.circle.fill"],
            @"more": @[@"ellipsis"], @"moreAlt": @[@"ellipsis"], @"moreAndroid": @[@"ellipsis"],
            @"heart": @[@"heart", @"heart.fill"],
            @"star": @[@"star", @"star.fill"], @"starAlt": @[@"star.fill"],
            @"bookmark": @[@"bookmark", @"bookmark.fill"],
            @"flag": @[@"flag", @"flag.fill"],
            @"pin": @[@"pin", @"pin.fill"],
            @"destinationPin": @[@"mappin"],
            @"tag": @[@"tag", @"tag.fill"],
            @"edit": @[@"pencil"],
            @"compose": @[@"square.and.pencil"],
            @"delete": @[@"trash", @"trash.fill"],
            @"shareIos": @[@"square.and.arrow.up"], @"shareAndroid": @[@"square.and.arrow.up"],
            @"uploadAlt": @[@"square.and.arrow.up"],
            @"import": @[@"square.and.arrow.down"],
            @"copyAlt": @[@"doc.on.doc", @"doc.on.doc.fill"],
            @"attach": @[@"paperclip"],
            @"chain": @[@"link"],
            @"filter": @[@"line.3.horizontal.decrease"],
            @"sort": @[@"arrow.up.arrow.down"], @"sortBy": @[@"arrow.up.arrow.down"],
            @"sortDown": @[@"arrow.down"], @"sortUp": @[@"arrow.up"],
            @"tune": @[@"slider.horizontal.3"],
            @"gears": @[@"gearshape", @"gearshape.fill"],
            @"refresh": @[@"arrow.clockwise"],
            @"undo": @[@"arrow.uturn.backward"], @"redo": @[@"arrow.uturn.forward"],
            @"ban": @[@"nosign"],
            @"hidden": @[@"eye.slash", @"eye.slash.fill"],
            @"locked": @[@"lock", @"lock.fill"], @"unlocked": @[@"lock.open", @"lock.open.fill"],
            @"download": @[@"arrow.down.circle", @"arrow.down.circle.fill"],
            @"downloaded": @[@"arrow.down.circle.fill"],
            @"helpCircle": @[@"questionmark.circle", @"questionmark.circle.fill"],
            @"informationAlt": @[@"info.circle", @"info.circle.fill"],
            @"exclamationCircle": @[@"exclamationmark.circle", @"exclamationmark.circle.fill"],
            @"thumbsUp": @[@"hand.thumbsup", @"hand.thumbsup.fill"],
            @"thumbsDown": @[@"hand.thumbsdown", @"hand.thumbsdown.fill"],
            @"qrCode": @[@"qrcode"],
            @"gift": @[@"gift", @"gift.fill"],
            // playback
            @"play": @[@"play.fill"], @"playAlt": @[@"play.circle.fill"],
            @"pause": @[@"pause.fill"], @"pauseAlt": @[@"pause.circle.fill"],
            @"stop": @[@"stop.fill"], @"stopAlt": @[@"stop.circle", @"stop.circle.fill"],
            @"skipBack": @[@"backward.end.fill"], @"skipBackAlt": @[@"backward.end.fill"],
            @"skipForward": @[@"forward.end.fill"], @"skipForwardAlt": @[@"forward.end.fill"],
            @"skipNext": @[@"forward.end.fill"],
            @"skipBack15": @[@"gobackward.15"], @"skipForward15": @[@"goforward.15"],
            @"replay": @[@"arrow.counterclockwise"],
            @"shuffle": @[@"shuffle"], @"shuffleSmart": @[@"shuffle"],
            @"repeat": @[@"repeat"], @"repeatOnce": @[@"repeat.1"],
            @"queue": @[@"list.bullet"], @"queueUp": @[@"text.line.first.and.arrowtriangle.forward"],
            @"addToQueue": @[@"text.badge.plus"], @"addedToQueue": @[@"text.badge.checkmark"],
            @"removeFromQueue": @[@"text.badge.minus"],
            @"addToPlaylist": @[@"text.badge.plus"],
            @"nowPlaying": @[@"waveform"], @"soundwave": @[@"waveform"],
            @"volume": @[@"speaker.wave.2", @"speaker.wave.2.fill"],
            @"volumeUp": @[@"speaker.wave.3", @"speaker.wave.3.fill"],
            @"volumeDown": @[@"speaker.wave.1", @"speaker.wave.1.fill"],
            @"volumeOff": @[@"speaker.slash", @"speaker.slash.fill"],
            @"showText": @[@"quote.bubble", @"quote.bubble.fill"],
            @"quote": @[@"quote.bubble", @"quote.bubble.fill"],
            @"subtitles": @[@"captions.bubble", @"captions.bubble.fill"],
            @"translation": @[@"character.bubble", @"character.bubble.fill"],
            @"enhance": @[@"sparkles"],
            @"radio": @[@"dot.radiowaves.left.and.right"], @"newRadio": @[@"dot.radiowaves.left.and.right"],
            @"stations": @[@"dot.radiowaves.left.and.right"],
            // what things are
            @"playlist": @[@"music.note.list"],
            @"album": @[@"square.stack", @"square.stack.fill"],
            @"artist": @[@"music.mic"],
            @"track": @[@"music.note"], @"trackAlt": @[@"music.note"],
            @"podcasts": @[@"mic", @"mic.fill"],
            @"audiobook": @[@"book.closed", @"book.closed.fill"],
            @"video": @[@"video", @"video.fill"], @"videoVertical": @[@"video", @"video.fill"],
            @"image": @[@"photo", @"photo.fill"], @"imageAlt": @[@"photo", @"photo.fill"],
            @"camera": @[@"camera", @"camera.fill"],
            @"folder": @[@"folder", @"folder.fill"], @"folderPlus": @[@"folder.badge.plus"],
            @"user": @[@"person", @"person.fill"],
            @"userCircle": @[@"person.crop.circle", @"person.crop.circle.fill"],
            @"meAlt": @[@"person.crop.circle", @"person.crop.circle.fill"],
            @"group": @[@"person.2", @"person.2.fill"],
            @"collaborativePlaylist": @[@"person.2", @"person.2.fill"],
            @"follow": @[@"person.badge.plus"], @"invite": @[@"person.badge.plus"],
            @"history": @[@"clock.arrow.circlepath"], @"recentlyPlayed": @[@"clock.arrow.circlepath"],
            @"time": @[@"clock", @"clock.fill"],
            @"hourglass": @[@"hourglass"], @"stopwatch": @[@"stopwatch", @"stopwatch.fill"],
            @"events": @[@"calendar"], @"addCalendar": @[@"calendar.badge.plus"],
            @"notifications": @[@"bell", @"bell.fill"],
            @"notificationsOff": @[@"bell.slash", @"bell.slash.fill"],
            @"notificationNew": @[@"bell.badge", @"bell.badge.fill"],
            @"email": @[@"envelope", @"envelope.fill"],
            @"messages": @[@"message", @"message.fill"],
            @"speechBubble": @[@"bubble.left", @"bubble.left.fill"],
            @"comments": @[@"bubble.left.and.bubble.right", @"bubble.left.and.bubble.right.fill"],
            @"paperPlane": @[@"paperplane", @"paperplane.fill"],
            @"inbox": @[@"tray", @"tray.fill"], @"archive": @[@"archivebox", @"archivebox.fill"],
            @"trending": @[@"chart.line.uptrend.xyaxis"], @"chartBar": @[@"chart.bar", @"chart.bar.fill"],
            @"verified": @[@"checkmark.seal.fill"], @"verifiedCheck": @[@"checkmark.seal.fill"],
            @"public": @[@"globe"],
            @"lightBulb": @[@"lightbulb", @"lightbulb.fill"],
            @"lightning": @[@"bolt", @"bolt.fill"],
            @"moon": @[@"moon", @"moon.fill"],
            @"power": @[@"power"],
            @"keyboard": @[@"keyboard", @"keyboard.fill"],
            @"layers": @[@"square.3.layers.3d"],
            @"payment": @[@"creditcard", @"creditcard.fill"],
            @"wifi": @[@"wifi"],
            @"airplane": @[@"airplane"],
            // devices
            @"airPlay": @[@"airplay.audio"], @"airplayAudio": @[@"airplay.audio"],
            @"connectToDevices": @[@"hifispeaker.2", @"hifispeaker.2.fill"],
            @"spotifyConnect": @[@"hifispeaker.2", @"hifispeaker.2.fill"],
            @"devices": @[@"hifispeaker.2", @"hifispeaker.2.fill"],
            @"devicesAlt": @[@"hifispeaker.2", @"hifispeaker.2.fill"],
            @"deviceSpeaker": @[@"hifispeaker", @"hifispeaker.fill"],
            @"deviceMultispeaker": @[@"hifispeaker.2", @"hifispeaker.2.fill"],
            @"deviceMobile": @[@"iphone"], @"deviceComputer": @[@"desktopcomputer"],
            @"mac": @[@"laptopcomputer"], @"deviceTablet": @[@"ipad"],
            @"deviceTv": @[@"tv", @"tv.fill"], @"deviceCar": @[@"car", @"car.fill"],
            @"carPlay": @[@"carplay"], @"watch": @[@"applewatch"],
            @"headphones": @[@"headphones"], @"headset": @[@"headphones"],
            @"mic": @[@"mic", @"mic.fill"], @"microphone": @[@"mic", @"mic.fill"],
            @"micOff": @[@"mic.slash", @"mic.slash.fill"],
        };
    });
    return table;
}

BOOL SGRAppleIconsOn(void) {
    static BOOL on;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ on = SGRedesignedUI() && SGEnabled(SGRKeyAppleIcons); });
    return on;
}

#pragma mark - which glyph a view shows

static ptrdiff_t sg_viewIconOffset = -1;

// Encore.Icon object -> "name" or "nameActive". The wrappers are kept, so the objects they hold are too.
static NSMapTable *glyphsByObject(void) {
    static NSMapTable *map;
    static NSMutableArray *keep;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        map = [[NSMapTable alloc] initWithKeyOptions:NSPointerFunctionsOpaqueMemory | NSPointerFunctionsOpaquePersonality
                                        valueOptions:NSPointerFunctionsStrongMemory capacity:512];
        keep = [NSMutableArray array];
        Class wrapper = NSClassFromString(@"SPTEncoreIcon");
        Ivar inner = wrapper ? class_getInstanceVariable(wrapper, "icon") : NULL;
        if (!inner) { SGLog(@"apple icons: SPTEncoreIcon has no icon ivar, nothing swapped"); return; }
        ptrdiff_t offset = ivar_getOffset(inner);
        NSUInteger found = 0;
        for (NSString *glyph in symbolTable()) {
            for (NSString *name in @[glyph, [glyph stringByAppendingString:@"Active"]]) {
                SEL selector = NSSelectorFromString(name);
                if (![wrapper respondsToSelector:selector]) continue;
                id icon = ((id (*)(id, SEL))objc_msgSend)(wrapper, selector);
                if (![icon isKindOfClass:wrapper]) continue;
                void *object = *(void **)((uint8_t *)(__bridge void *)icon + offset);
                if (!object) continue;
                [keep addObject:icon];
                if (![map objectForKey:(__bridge id)object]) [map setObject:name forKey:(__bridge id)object];
                found++;
            }
        }
        SGLog(@"apple icons: %lu of Spotify's glyphs have a symbol", (unsigned long)found);
    });
    return map;
}

static NSString *glyphShown(UIView *view) {
    if (sg_viewIconOffset < 0) {
        Ivar ivar = class_getInstanceVariable(view.class, "icon");
        sg_viewIconOffset = ivar ? ivar_getOffset(ivar) : 0;
    }
    if (!sg_viewIconOffset) return nil;
    void *object = *(void **)((uint8_t *)(__bridge void *)view + sg_viewIconOffset);
    return object ? [glyphsByObject() objectForKey:(__bridge id)object] : nil;
}

BOOL SGRTabGlyphFilled(UIView *icon) {
    return SGRAppleIconsOn() && [glyphShown(icon) hasSuffix:@"Active"];
}

// The symbol for a glyph name; an -Active glyph takes the table's filled symbol, or "<symbol>.fill" where iOS has it.
static NSString *symbolFor(NSString *glyph) {
    if (!glyph) return nil;
    BOOL active = [glyph hasSuffix:@"Active"];
    NSString *base = active ? [glyph substringToIndex:glyph.length - 6] : glyph;
    NSArray<NSString *> *symbols = symbolTable()[base];
    if (!symbols.count) return nil;
    if (!active) return symbols.firstObject;
    if (symbols.count > 1) return symbols[1];
    NSString *filled = [symbols.firstObject stringByAppendingString:@".fill"];
    return [symbols.firstObject hasSuffix:@".fill"] || ![UIImage systemImageNamed:filled] ? symbols.firstObject : filled;
}

#pragma mark - the stand-in

static BOOL standsInForOther(UIView *view) {
    for (UIView *sub in view.subviews) if ([sub isKindOfClass:SGRGlyphView.class]) return YES;
    return NO;
}

static BOOL inTab(UIView *view) {
    NSNumber *known = objc_getAssociatedObject(view, &kInTabKey);
    if (known && view.window) return known.boolValue;
    BOOL tab = NO;
    for (UIView *v = view.superview; v; v = v.superview) {
        if (SGClassIs(v.class, @"_TtC23NavigationUI_TabBarImpl10TabBarView") || [v.accessibilityIdentifier hasPrefix:@"TabBar.Item."]) { tab = YES; break; }
    }
    if (view.window) objc_setAssociatedObject(view, &kInTabKey, @(tab), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return tab;
}

static UIImage *symbolImage(NSString *symbol, CGFloat side, BOOL tab) {
    // Spotify's glyph fills about 5/6 of its box; a symbol's point size is about its cap height, so a little under
    // the box. Tab glyphs as UIKit sizes them in a tab bar.
    CGFloat points = MAX(8, round(side * (tab ? 0.92 : 0.78)));
    UIImageSymbolWeight weight = side <= 16 ? UIImageSymbolWeightSemibold : UIImageSymbolWeightRegular;
    NSString *key = [NSString stringWithFormat:@"%@|%.0f|%ld", symbol, points, (long)weight];
    static NSCache<NSString *, UIImage *> *cache;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ cache = [NSCache new]; });
    UIImage *image = [cache objectForKey:key];
    if (image) return image;
    UIImageSymbolConfiguration *config = [UIImageSymbolConfiguration configurationWithPointSize:points weight:weight
                                                                                         scale:UIImageSymbolScaleMedium];
    image = [[UIImage systemImageNamed:symbol withConfiguration:config] imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    if (image) [cache setObject:image forKey:key];
    return image;
}

// Spotify's drawing lands in the layer's contents whenever it likes: outside the view's own passes too (a tab picked, an
// image that came late), which left both glyphs on the tab bar. So while a symbol stands in, the layer takes none: it
// is moved onto a subclass of its own class whose setContents: and display do nothing while the view is stood in for.
static char kSilentKey;

static BOOL silent(CALayer *layer) {
    return [objc_getAssociatedObject(layer, &kSilentKey) boolValue];
}

static Class silentClassOf(Class plain) {
    NSString *name = [@"SGRSilent_" stringByAppendingString:NSStringFromClass(plain)];
    Class made = NSClassFromString(name);
    if (made) return made;
    made = objc_allocateClassPair(plain, name.UTF8String, 0);
    if (!made) return Nil;
    void (^contents)(CALayer *, id) = ^(CALayer *layer, id value) {
        if (silent(layer)) return;
        struct objc_super up = {layer, plain};
        ((void (*)(struct objc_super *, SEL, id))objc_msgSendSuper)(&up, @selector(setContents:), value);
    };
    void (^display)(CALayer *) = ^(CALayer *layer) {
        if (silent(layer)) return;
        struct objc_super up = {layer, plain};
        ((void (*)(struct objc_super *, SEL))objc_msgSendSuper)(&up, @selector(display));
    };
    class_addMethod(made, @selector(setContents:), imp_implementationWithBlock(contents), "v@:@");
    class_addMethod(made, @selector(display), imp_implementationWithBlock(display), "v@:");
    objc_registerClassPair(made);
    return made;
}

static void silence(CALayer *layer, BOOL quiet) {
    if (silent(layer) == quiet) return;
    if (quiet) {
        Class now = object_getClass(layer);
        if (![NSStringFromClass(now) hasPrefix:@"SGRSilent_"]) {
            Class hushed = silentClassOf(now);
            if (hushed) object_setClass(layer, hushed);
        }
        layer.contents = nil;
    }
    objc_setAssociatedObject(layer, &kSilentKey, quiet ? @YES : nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static void restyle(SPTEncoreIconView *view) {
    SGRAppleIconImage *overlay = objc_getAssociatedObject(view, &kOverlayKey);
    NSString *symbol = standsInForOther(view) ? nil : symbolFor(glyphShown(view));
    if (inTab(view) && [symbol hasPrefix:@"square.stack"]) symbol = @"music.note.list";
    CGSize size = view.bounds.size;
    UIImage *image = symbol && size.width >= 4 ? symbolImage(symbol, MIN(size.width, size.height), inTab(view)) : nil;
    if (!image) {
        silence(view.layer, NO);
        if (overlay) {
            [overlay removeFromSuperview];
            objc_setAssociatedObject(view, &kOverlayKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            objc_setAssociatedObject(view, &kShownNameKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            [view setNeedsLayout];   // Spotify's drawing comes back on its next pass
        }
        return;
    }
    // Spotify's own drawing goes; the symbol stands in.
    silence(view.layer, YES);
    if (!overlay) {
        overlay = [SGRAppleIconImage new];
        overlay.userInteractionEnabled = NO;
        overlay.isAccessibilityElement = NO;
        overlay.contentMode = UIViewContentModeCenter;
        overlay.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        objc_setAssociatedObject(view, &kOverlayKey, overlay, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (overlay.superview != view) [view addSubview:overlay];
    if (!CGRectEqualToRect(overlay.frame, view.bounds)) overlay.frame = view.bounds;
    if (overlay.image != image) overlay.image = image;
    UIColor *color = view.isActive ? (view.activeForegroundColor ?: view.foregroundColor) : view.foregroundColor;
    color = color ?: UIColor.whiteColor;
    if (inTab(view)) color = tabInk(view);
    else color = SGRLightInk(color, view);
    if (![overlay.tintColor isEqual:color]) overlay.tintColor = color;
    NSString *before = objc_getAssociatedObject(view, &kShownNameKey);
    if (![before isEqualToString:symbol]) objc_setAssociatedObject(view, &kShownNameKey, symbol, OBJC_ASSOCIATION_COPY_NONATOMIC);
}

%hook SPTEncoreIconView
- (void)layoutSubviews {
    %orig;
    restyle(self);
}
- (void)setIcon:(id)icon {
    %orig;
    [(UIView *)self setNeedsLayout];
    // The open tab changed: the names under the glyphs are told on the bar's own pass.
    if (((UIView *)self).window && inTab((UIView *)self)) dispatch_async(dispatch_get_main_queue(), ^{ SGRRefreshTabBar(); });
}
- (void)didMoveToWindow {
    %orig;
    if (((UIView *)self).window) restyle(self);
}
- (void)setIsActive:(BOOL)active {
    %orig;
    restyle(self);
}
- (void)setForegroundColor:(UIColor *)color {
    %orig;
    restyle(self);
}
- (void)setActiveForegroundColor:(UIColor *)color {
    %orig;
    restyle(self);
}
- (void)traitCollectionDidChange:(UITraitCollection *)previous {
    %orig;
    restyle(self);
}
%end

%ctor {
    if (!SGRAppleIconsOn()) return;
    Class view = NSClassFromString(@"SPTEncoreIconView");
    if (!view) { SGLog(@"apple icons: no SPTEncoreIconView, nothing swapped"); return; }
    %init;
}
