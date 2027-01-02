// Original Aura contributions © 2026 fuckmmw. See /NOTICE for the GPL v3 §7(b) attribution term.
#import "AUSceneDemo.h"
#import <CoreMotion/CoreMotion.h>
#import "AUSceneRenderer.h"
#import "Aura/Core/AUCore.h"
#import "Aura/Core/AUHost.h"
#import "Aura/Core/AUTune.h"
#import "Aura/Features/AUPipeline.h"
#import "Aura/Features/AUScene3D.h"
#import "Settings/SGModControls.h"
#import "Settings/SGPageStyle.h"

#pragma mark - the drawn cover

// A dusk in flat shapes: a sky, a sun, three ridges and a tree close by. `depth` paints how near each is instead of its
// color; `behind` leaves out what stands in front, which is what opens behind its edges as the scene turns.
static void paint(CGContextRef c, CGFloat s, CGFloat top, CGFloat high, BOOL depth, BOOL behind) {
    CGContextSetShouldAntialias(c, !depth);
    void (^ink)(NSInteger, CGFloat) = ^(NSInteger rgb, CGFloat near) {
        if (depth) CGContextSetGrayFillColor(c, near, 1);
        else CGContextSetFillColorWithColor(c, [UIColor colorWithRed:((rgb >> 16) & 255) / 255.0 green:((rgb >> 8) & 255) / 255.0
                                                               blue:(rgb & 255) / 255.0 alpha:1].CGColor);
    };
    if (depth) {
        ink(0, 0.06);
        CGContextFillRect(c, CGRectMake(0, 0, s, high));
    } else {
        CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
        CGFloat colors[16] = {0.07, 0.06, 0.20, 1, 0.34, 0.15, 0.44, 1, 0.91, 0.42, 0.38, 1, 1, 0.79, 0.52, 1};
        CGFloat stops[4] = {0, 0.45, 0.82, 1};
        CGGradientRef sky = CGGradientCreateWithColorComponents(space, colors, stops, 4);
        CGContextDrawLinearGradient(c, sky, CGPointMake(0, top - 0.2 * s), CGPointMake(0, top + 0.68 * s),
                                    kCGGradientDrawsBeforeStartLocation | kCGGradientDrawsAfterEndLocation);
        CGGradientRelease(sky);
        CGColorSpaceRelease(space);
        for (int i = 0; i < 46; i++) {
            double x = fmod(i * 0.6180339, 1), y = fmod(i * 0.3819 + 0.11 * (i % 5), 1);
            CGContextSetGrayFillColor(c, 1, 0.25 + 0.5 * fmod(i * 0.27, 1) * (1 - y));
            CGFloat r = s * (0.0016 + 0.0016 * (i % 3));
            CGContextFillEllipseInRect(c, CGRectMake(x * s, y * (top + 0.32 * s), r * 2, r * 2));
        }
    }
    ink(0xFFE3AE, 0.13);
    CGFloat r = 0.165 * s;
    CGContextFillEllipseInRect(c, CGRectMake(0.63 * s - r, top + 0.42 * s - r, 2 * r, 2 * r));
    void (^ridge)(double, double, double, double) = ^(double base, double amp, double f, double p) {
        CGContextBeginPath(c);
        CGContextMoveToPoint(c, 0, high);
        for (int i = 0; i <= 64; i++) {
            double x = i / 64.0;
            double y = base + amp * (sin(x * f + p) + 0.45 * sin(x * f * 2.3 + p * 1.7));
            CGContextAddLineToPoint(c, x * s, top + y * s);
        }
        CGContextAddLineToPoint(c, s, high);
        CGContextClosePath(c);
        CGContextFillPath(c);
    };
    ink(0xB24B7C, 0.28);
    ridge(0.63, 0.045, 7.2, 0.6);
    ink(0x6A2E74, 0.45);
    ridge(0.74, 0.05, 5.1, 2.3);
    ink(0x351A50, 0.62);
    ridge(0.86, 0.035, 6.0, 4.0);
    if (behind) return;
    ink(0x150B2A, 0.92);
    ridge(1.0, 0.03, 4.0, 1.2);
    CGContextFillRect(c, CGRectMake(0.185 * s, top + 0.5 * s, 0.035 * s, 0.52 * s));
    for (NSValue *v in @[@(CGPointMake(0.20, 0.42)), @(CGPointMake(0.11, 0.50)), @(CGPointMake(0.30, 0.50)), @(CGPointMake(0.19, 0.54))]) {
        CGPoint at = v.CGPointValue;
        CGFloat round = at.y < 0.45 ? 0.145 : 0.10;
        CGContextFillEllipseInRect(c, CGRectMake((at.x - round) * s, top + (at.y - round) * s, 2 * round * s, 2 * round * s));
    }
}

static UIImage *painted(CGFloat side, CGFloat top, CGFloat high, BOOL depth, BOOL behind) {
    UIGraphicsImageRendererFormat *format = [UIGraphicsImageRendererFormat new];
    format.scale = 1;
    format.opaque = YES;
    format.preferredRange = UIGraphicsImageRendererFormatRangeStandard;
    return [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(side, high) format:format] imageWithActions:^(UIGraphicsImageRendererContext *context) {
        paint(context.CGContext, side, top, high, depth, behind);
    }];
}

UIImage *AUSampleCover(CGFloat side) {
    return painted(side, 0, side, NO, NO);
}

UIImage *AUDemoPicture(void) {
    return AUPipeline.shared.current.source ?: AUHostArtwork(NULL, NULL, NULL) ?: AUSampleCover(600);
}

// The drawn cover taken apart as the pipeline takes a real one (Features/AUVision): one surface at its own depth over
// what is behind it, with the rooms above and below.
static AUScene *sampleScene(void) {
    static __weak AUScene *kept;
    AUScene *scene = kept;
    if (scene) return scene;
    const CGFloat side = 512, top = 230, high = 1126;
    scene = [AUScene new];
    scene.background = painted(side, 0, side, NO, YES);
    scene.tall = painted(side, top, high, NO, YES);
    scene.tallness = high / side;
    scene.tallTop = top / side;
    scene.plateDepth = painted(128, top / 4, round(high / 4), YES, YES);
    scene.front = painted(side, top, high, NO, NO);
    scene.frontDepth = painted(side, top, high, YES, NO);
    scene.square = CGRectMake(0, 0, side, side);
    scene.layers = @[];
    scene.backgroundDepth = 0.24;
    scene.nearDepth = 0.92;
    scene.tearJump = 0.10;
    scene.inpainted = scene.extended = scene.segmented = YES;
    kept = scene;
    return scene;
}

#pragma mark - the little phone's screen

static const CGFloat kScreenWidth = 390, kScreenHeight = 844;

static UILabel *words(NSString *text, UIFont *font, CGFloat alpha, CGRect frame, NSTextAlignment alignment) {
    UILabel *label = [[UILabel alloc] initWithFrame:frame];
    label.text = text;
    label.font = font;
    label.textColor = [UIColor colorWithWhite:1 alpha:alpha];
    label.textAlignment = alignment;
    label.adjustsFontSizeToFitWidth = NO;
    return label;
}

static UIImageView *glyph(NSString *name, CGFloat size, CGFloat alpha, CGPoint center) {
    UIImageView *view = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:name withConfiguration:
        [UIImageSymbolConfiguration configurationWithPointSize:size weight:UIImageSymbolWeightMedium]]];
    view.tintColor = [UIColor colorWithWhite:1 alpha:alpha];
    [view sizeToFit];
    view.center = center;
    return view;
}

static UIView *bar(CGRect frame, CGFloat alpha) {
    UIView *view = [[UIView alloc] initWithFrame:frame];
    view.backgroundColor = [UIColor colorWithWhite:1 alpha:alpha];
    view.layer.cornerRadius = frame.size.height / 2;
    return view;
}

// The title, the slider and the buttons, `inset` from the sides with the title's top at `y`.
static void addControls(UIView *screen, CGFloat inset, CGFloat y, CGFloat size) {
    CGFloat width = kScreenWidth - 2 * inset;
    NSString *title = AUHostTrackTitle();
    [screen addSubview:words(title.length ? title : @"Название трека", [UIFont systemFontOfSize:size weight:UIFontWeightBold], 1,
                             CGRectMake(inset, y, width, size * 1.3), NSTextAlignmentLeft)];
    [screen addSubview:words(@"Исполнитель", [UIFont systemFontOfSize:size * 0.82], 0.62,
                             CGRectMake(inset, y + size * 1.3, width, size * 1.1), NSTextAlignmentLeft)];
    CGFloat line = y + size * 3.2;
    [screen addSubview:bar(CGRectMake(inset, line, width, 7), 0.28)];
    [screen addSubview:bar(CGRectMake(inset, line, width * 0.38, 7), 0.9)];
    CGFloat buttons = line + size * 2.6;
    [screen addSubview:glyph(@"backward.fill", size * 1.25, 1, CGPointMake(kScreenWidth / 2 - width * 0.28, buttons))];
    [screen addSubview:glyph(@"pause.fill", size * 1.7, 1, CGPointMake(kScreenWidth / 2, buttons))];
    [screen addSubview:glyph(@"forward.fill", size * 1.25, 1, CGPointMake(kScreenWidth / 2 + width * 0.28, buttons))];
}

static UIView *screenOf(AUDemoMode mode) {
    UIView *screen = [[UIView alloc] initWithFrame:CGRectMake(0, 0, kScreenWidth, kScreenHeight)];
    screen.userInteractionEnabled = NO;
    if (mode == AUDemoFill) {
        [screen addSubview:bar(CGRectMake(kScreenWidth / 2 - 20, 58, 40, 6), 0.4)];
        addControls(screen, 28, 560, 25);
        CGFloat x = 74;
        for (NSString *name in @[@"quote.bubble", @"airplayaudio", @"list.bullet"]) {
            [screen addSubview:glyph(name, 24, 0.6, CGPointMake(x, 776))];
            x += (kScreenWidth - 148) / 2;
        }
    } else if (mode == AUDemoLock) {
        NSDateFormatter *format = [NSDateFormatter new];
        format.locale = [NSLocale localeWithLocaleIdentifier:@"ru_RU"];
        format.dateFormat = @"EEEE, d MMMM";
        [screen addSubview:words([format stringFromDate:NSDate.date], [UIFont systemFontOfSize:21 weight:UIFontWeightSemibold], 0.9,
                                 CGRectMake(0, 74, kScreenWidth, 28), NSTextAlignmentCenter)];
        [screen addSubview:words(@"9:41", [UIFont systemFontOfSize:96 weight:UIFontWeightSemibold], 0.95,
                                 CGRectMake(0, 98, kScreenWidth, 108), NSTextAlignmentCenter)];
        UIView *card = bar(CGRectMake(14, 592, kScreenWidth - 28, 178), 0.16);
        card.layer.cornerRadius = 34;
        card.layer.borderWidth = 1;
        card.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.22].CGColor;
        [screen addSubview:card];
        addControls(screen, 36, 608, 20);
        [screen addSubview:bar(CGRectMake(kScreenWidth / 2 - 68, 826, 136, 5), 0.85)];
    }
    return screen;
}

#pragma mark - the demo

static NSString *nameOf(AUDemoMode mode) {
    return mode == AUDemoCover ? @"Обложка" : mode == AUDemoFill ? @"Fill" : @"Блокировка";
}

static const CGFloat kColumn = 132, kModeHeight = 36, kPhoneAspect = kScreenWidth / kScreenHeight;

@interface AUDemoTurn : NSObject   // what a display link holds, so the demo itself is not kept by it
@property (nonatomic, weak) AUSceneDemo *demo;
@end

@interface AUSceneDemo ()
- (void)turn:(CADisplayLink *)link;
@end

@implementation AUDemoTurn
- (void)turn:(CADisplayLink *)link {
    if (self.demo) [self.demo turn:link];
    else [link invalidate];
}
@end

@implementation AUSceneDemo {
    NSArray<NSNumber *> *_modes;
    NSArray<UIButton *> *_buttons;
    UIView *_lit;                     // the capsule behind the picked mode
    UILabel *_name, *_value, *_hint;
    UIView *_shadow, *_stage, *_picture, *_screen;
    CALayer *_ground, *_still, *_small;
    UILabel *_line;
    NSInteger _typed;
    CAGradientLayer *_shade, *_edges;
    CALayer *_band;
    CAShapeLayer *_lines;
    UIView *_making;
    AUSceneRenderer *_renderer;
    AUScene *_scene;
    BOOL _sample, _tall, _set;        // the drawn scene; the renderer holds the picture with its rooms; holds one at all
    CMMotionManager *_motion;
    CADisplayLink *_link;
    CGPoint _tilt, _held;
    double _refX, _refY, _gyroX, _gyroY, _idle, _phase, _clock;
    CFTimeInterval _gyroMoved, _last;
    BOOL _refSet, _dragging, _dirty;
    NSString *_marked;                // the number whose place on the screen is shown
    CFTimeInterval _markedAt, _makingSince;
    CGSize _laidFor;
}

- (instancetype)initWithModes:(NSArray<NSNumber *> *)modes height:(CGFloat)height {
    if (!(self = [super initWithFrame:CGRectMake(0, 0, 390, height)])) return nil;
    _modes = [modes copy];
    _mode = modes.firstObject.integerValue;
    self.backgroundColor = SGPageBackground();
    self.clipsToBounds = NO;

    _shadow = [UIView new];
    _shadow.layer.shadowColor = UIColor.blackColor.CGColor;
    _shadow.layer.shadowOpacity = SGPageLight() ? 0.22 : 0.5;
    _shadow.layer.shadowRadius = 14;
    _shadow.layer.shadowOffset = CGSizeMake(0, 8);
    [self addSubview:_shadow];
    _stage = [UIView new];
    _stage.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    _stage.backgroundColor = UIColor.blackColor;
    _stage.clipsToBounds = YES;
    _stage.layer.cornerCurve = kCACornerCurveContinuous;
    _stage.isAccessibilityElement = YES;
    _stage.accessibilityLabel = @"Демо живой обложки";
    _stage.accessibilityTraits = UIAccessibilityTraitImage;
    [_shadow addSubview:_stage];
    _ground = [CALayer layer];
    _ground.contentsGravity = kCAGravityResizeAspectFill;
    [_stage.layer addSublayer:_ground];
    _picture = [UIView new];
    _picture.userInteractionEnabled = NO;
    [_stage addSubview:_picture];
    _still = [CALayer layer];
    _still.contentsGravity = kCAGravityResizeAspectFill;
    [_picture.layer addSublayer:_still];
    _small = [CALayer layer];
    _small.contentsGravity = kCAGravityResizeAspectFill;
    _small.masksToBounds = YES;
    _small.hidden = YES;
    [_stage.layer addSublayer:_small];
    _edges = [CAGradientLayer layer];
    _shade = [CAGradientLayer layer];
    [_stage.layer addSublayer:_shade];
    _band = [CALayer layer];
    _band.backgroundColor = [UIColor colorWithWhite:1 alpha:0.20].CGColor;
    _band.opacity = 0;
    _lines = [CAShapeLayer layer];
    _lines.fillColor = nil;
    _lines.strokeColor = UIColor.whiteColor.CGColor;
    _lines.lineWidth = 1.5;
    _lines.lineDashPattern = @[@5, @4];
    _lines.opacity = 0;
    if ([AUSceneRenderer supported]) {
        _renderer = [AUSceneRenderer new];
        _renderer.withObjects = YES;
        _renderer.zoom = 1;
        [_picture.layer addSublayer:_renderer.layer];
    }

    _name = [UILabel new];
    _name.numberOfLines = 3;
    _name.textColor = SGInk();
    _value = [UILabel new];
    _value.textColor = SGInk();
    _value.adjustsFontSizeToFitWidth = YES;
    _value.minimumScaleFactor = 0.6;
    _hint = [UILabel new];
    _hint.numberOfLines = 0;
    _hint.textColor = SGGrey();
    for (UILabel *label in @[_name, _value, _hint]) [self addSubview:label];
    if (modes.count > 1) {
        _lit = [UIView new];
        _lit.backgroundColor = SGFieldBackground();
        _lit.layer.cornerRadius = kModeHeight / 2;
        _lit.layer.cornerCurve = kCACornerCurveContinuous;
        [self addSubview:_lit];
        NSMutableArray *buttons = [NSMutableArray array];
        for (NSNumber *mode in modes) {
            UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
            button.tag = mode.integerValue;
            [button setTitle:nameOf(mode.integerValue) forState:UIControlStateNormal];
            button.titleLabel.adjustsFontSizeToFitWidth = YES;
            button.titleLabel.minimumScaleFactor = 0.8;
            button.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
            button.titleEdgeInsets = UIEdgeInsetsMake(0, 14, 0, 10);
            [button addTarget:self action:@selector(modeTapped:) forControlEvents:UIControlEventTouchUpInside];
            [self addSubview:button];
            [buttons addObject:button];
        }
        _buttons = buttons;
    }

    SGModDrag *drag = [[SGModDrag alloc] initWithTarget:self action:@selector(dragged:)];
    drag.takesAnyWay = ^BOOL(CGPoint start) { return YES; };
    [_shadow addGestureRecognizer:drag];
    NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
    [center addObserver:self selector:@selector(readScene) name:AUArtworkDidChangeNotification object:nil];
    [center addObserver:self selector:@selector(readScene) name:AUHostArtworkNotification() object:nil];
    [center addObserver:self selector:@selector(readScene) name:AUSettingsDidChangeNotification object:nil];
    [self makeScreen];
    [self readScene];
    [self markMode];
    [self showHint];
    return self;
}

- (void)dealloc {
    [_link invalidate];
    [_motion stopDeviceMotionUpdates];
}

#pragma mark what is shown

// The cover shrunk to a few pixels: stretched over the stage, a blur that costs nothing.
static UIImage *tiny(UIImage *image) {
    UIGraphicsImageRendererFormat *format = [UIGraphicsImageRendererFormat new];
    format.scale = 1;
    format.opaque = YES;
    return [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(6, 6) format:format] imageWithActions:^(UIGraphicsImageRendererContext *context) {
        [image drawInRect:CGRectMake(0, 0, 6, 6)];
        [[UIColor colorWithWhite:0 alpha:0.42] setFill];
        UIRectFillUsingBlendMode(CGRectMake(0, 0, 6, 6), kCGBlendModeNormal);
    }];
}

- (void)readScene {
    AUScene *real = AUPipeline.shared.current.scene;
    BOOL sample = !real.background;
    AUScene *scene = sample ? sampleScene() : real;
    if (_makingSince > 0 && !sample && [scene.tune isEqualToString:AUTuneSignature(AUTuneScene)]) [self setMakingShown:NO];
    _dirty = YES;
    if (scene == _scene) return;
    _scene = scene;
    _sample = sample;
    _set = NO;
    UIImage *picture = sample ? scene.front : AUPipeline.shared.current.source ?: scene.background;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _ground.contents = (__bridge id)tiny(sample ? AUSampleCover(64) : picture).CGImage;
    _still.contents = _small.contents = (__bridge id)(sample ? AUSampleCover(600) : picture).CGImage;
    [CATransaction commit];
    if (!_marked) [self showHint];
}

- (void)makeScreen {
    [_screen removeFromSuperview];
    _screen = _mode == AUDemoCover ? nil : screenOf(_mode);
    if (_screen) [_stage addSubview:_screen];
    _line = nil;
    if (_mode == AUDemoLock && _lockWords) {
        BOOL typed = _lockWords == 1;
        _line = words(typed ? @"" : @"Строка песни,\nкоторая звучит\nсейчас", [UIFont systemFontOfSize:typed ? 52 : 36 weight:UIFontWeightHeavy], 1,
                      CGRectMake(28, 300, kScreenWidth - 56, 230), typed ? NSTextAlignmentCenter : NSTextAlignmentLeft);
        _line.numberOfLines = 3;
        [_screen addSubview:_line];
        _typed = -1;
    }
    [_stage.layer addSublayer:_band];
    [_stage.layer addSublayer:_lines];
    if (_making) [_stage bringSubviewToFront:_making];
}

- (void)setMode:(AUDemoMode)mode {
    if (_mode == mode) return;
    _mode = mode;
    _phase = 0;
    BOOL motion = SGMenuMotion() && self.window;
    if (motion) {
        UIView *old = [_stage snapshotViewAfterScreenUpdates:NO];
        if (old) {
            old.frame = _shadow.frame;
            [self addSubview:old];
            [UIView animateWithDuration:0.28 animations:^{
                old.alpha = 0;
                old.transform = CGAffineTransformMakeScale(0.94, 0.94);
            } completion:^(BOOL finished) { [old removeFromSuperview]; }];
        }
        _shadow.alpha = 0;
        _shadow.transform = CGAffineTransformMakeScale(0.9, 0.9);
    }
    _laidFor = CGSizeZero;
    [self makeScreen];
    [self setNeedsLayout];
    void (^place)(void) = ^{ [self markMode]; [self layoutIfNeeded]; };
    if (!motion) { place(); return; }
    [UIView performWithoutAnimation:^{ [self layoutIfNeeded]; }];
    [UIView animateWithDuration:0.45 delay:0 usingSpringWithDamping:0.8 initialSpringVelocity:0
                        options:UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionBeginFromCurrentState animations:^{
        self->_shadow.alpha = 1;
        self->_shadow.transform = CGAffineTransformIdentity;
        place();
    } completion:nil];
}

- (void)setLockGround:(NSInteger)ground {
    if (_lockGround == ground) return;
    _lockGround = ground;
    _dirty = YES;
    [self fadeStage];
}

- (void)setLockWords:(NSInteger)words {
    if (_lockWords == words) return;
    _lockWords = words;
    [self fadeStage];
    [self makeScreen];
    [self setNeedsLayout];
}

- (void)fadeStage {
    if (self.window && SGMenuMotion()) [UIView transitionWithView:_stage duration:0.35 options:UIViewAnimationOptionTransitionCrossDissolve | UIViewAnimationOptionAllowUserInteraction animations:^{} completion:nil];
}

// The line typed a letter at a time, held, and begun again, its cursor blinking.
- (void)type {
    if (_lockWords != 1 || !_line) return;
    NSString *whole = @"Печатаю каждую букву";
    NSInteger count = (NSInteger)whole.length, step = (NSInteger)(_clock / 0.085) % (count + 26), shown = MIN(step, count);
    BOOL cursor = shown < count || ((NSInteger)(_clock * 2.2) % 2) == 0;
    NSInteger state = shown * 2 + (cursor ? 1 : 0);
    if (state == _typed) return;
    _typed = state;
    _line.text = [[whole substringToIndex:(NSUInteger)shown] stringByAppendingString:cursor ? @"|" : @" "];
}

- (void)modeTapped:(UIButton *)button {
    if (button.tag == _mode) return;
    SGMenuTap();
    self.mode = button.tag;
    if (self.picked) self.picked(_mode);
}

- (void)markMode {
    for (UIButton *button in _buttons) {
        BOOL on = button.tag == _mode;
        button.titleLabel.font = [UIFont systemFontOfSize:15 weight:on ? UIFontWeightSemibold : UIFontWeightRegular];
        [button setTitleColor:on ? SGInk() : SGGrey() forState:UIControlStateNormal];
        button.accessibilityTraits = UIAccessibilityTraitButton | (on ? UIAccessibilityTraitSelected : 0);
        if (on) _lit.frame = button.frame;
    }
}

#pragma mark the words beside it

- (void)showHint {
    _marked = nil;
    _name.text = nil;
    _value.text = nil;
    NSString *how = @"Наклоняй телефон или веди пальцем по сцене";
    if (_mode == AUDemoLock && _modes.count == 1) how = @"Так это выглядит на экране блокировки";
    _hint.text = _sample ? [how stringByAppendingString:@". Включи трек — здесь будет его обложка"] : how;
    [self setNeedsLayout];
}

- (void)showTitle:(NSString *)title value:(NSString *)value {
    _name.text = title;
    _value.text = value;
    _hint.text = nil;
    _marked = @"";
    _markedAt = CACurrentMediaTime();
    _dirty = YES;
    [self setNeedsLayout];
}

static AUTuneItem *itemNamed(NSString *name) {
    for (AUTuneSection *section in AUTuneSections()) for (AUTuneItem *item in section.items) if ([item.name isEqualToString:name]) return item;
    return nil;
}

- (void)showTune:(NSString *)name {
    AUTuneItem *item = itemNamed(name);
    if (!item) return;
    [self showTitle:item.title value:AUTuneText(item, AUTune(name))];
    _marked = name;
    if (item.effect == AUTuneScene && !_sample && AUEnabled(AUKeyDepth) && !AUInteger(AUKeyMotionMode, 0)) [self setMakingShown:YES];
}

// The scene is being taken apart again with the new numbers: the one shown is still the old one.
- (void)setMakingShown:(BOOL)shown {
    _makingSince = shown ? CACurrentMediaTime() : 0;
    if (shown && !_making) {
        UIVisualEffectView *pill = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemThinMaterialDark]];
        pill.layer.cornerRadius = 15;
        pill.clipsToBounds = YES;
        UIActivityIndicatorView *spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
        spinner.color = UIColor.whiteColor;
        spinner.transform = CGAffineTransformMakeScale(0.7, 0.7);
        spinner.center = CGPointMake(17, 15);
        [spinner startAnimating];
        UILabel *text = words(@"Собираю заново", [UIFont systemFontOfSize:12 weight:UIFontWeightMedium], 1, CGRectZero, NSTextAlignmentLeft);
        [text sizeToFit];
        text.frame = CGRectMake(32, 0, text.bounds.size.width, 30);
        pill.bounds = CGRectMake(0, 0, CGRectGetMaxX(text.frame) + 12, 30);
        [pill.contentView addSubview:spinner];
        [pill.contentView addSubview:text];
        pill.alpha = 0;
        _making = pill;
        [_stage addSubview:pill];
        _making.center = CGPointMake(CGRectGetMidX(_stage.bounds), _stage.bounds.size.height - 26);
    }
    UIView *pill = _making;
    if (!shown) _making = nil;
    [UIView animateWithDuration:0.25 animations:^{ pill.alpha = shown ? 1 : 0; } completion:^(BOOL finished) {
        if (!shown) [pill removeFromSuperview];
    }];
}

#pragma mark layout

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = self.bounds.size.width, height = self.bounds.size.height, side = 20;
    BOOL alone = _modes.count < 2;
    CGFloat stageHigh = MAX(40, height - 8), room = alone ? width - 2 * side : width - 2 * side - kColumn - 16;
    if (alone) stageHigh -= 26;   // the hint under it
    CGSize stage = _mode == AUDemoCover ? CGSizeMake(MIN(stageHigh, room), MIN(stageHigh, room)) : CGSizeMake(stageHigh * kPhoneAspect, stageHigh);
    CGRect frame = CGRectMake(side + (room - stage.width) / 2, 2 + (stageHigh - stage.height) / 2, stage.width, stage.height);
    _shadow.bounds = (CGRect){CGPointZero, stage};
    _shadow.center = CGPointMake(CGRectGetMidX(frame), CGRectGetMidY(frame));
    _stage.frame = _shadow.bounds;
    _stage.layer.cornerRadius = _mode == AUDemoCover ? 14 : stage.width * 0.13;
    _shadow.layer.shadowPath = [UIBezierPath bezierPathWithRoundedRect:_shadow.bounds cornerRadius:_stage.layer.cornerRadius].CGPath;
    _stage.layer.borderWidth = _mode == AUDemoCover ? 0 : 1;
    _stage.layer.borderColor = [UIColor colorWithWhite:0.5 alpha:0.45].CGColor;
    _making.center = CGPointMake(stage.width / 2, stage.height - 26);
    if (_screen) {
        CGFloat scale = stage.width / kScreenWidth;
        _screen.transform = CGAffineTransformMakeScale(scale, scale);
        _screen.center = CGPointMake(stage.width / 2, stage.height / 2);
    }

    if (alone) {
        UILabel *one = _hint.text.length ? _hint : _name;
        _hint.hidden = one != _hint;
        _name.hidden = one != _name;
        _value.hidden = YES;
        if (one == _name && _value.text.length && ![_name.text hasSuffix:_value.text]) _name.text = [NSString stringWithFormat:@"%@ · %@", _name.text, _value.text];
        one.font = [UIFont systemFontOfSize:12 weight:one == _name ? UIFontWeightSemibold : UIFontWeightRegular];
        one.numberOfLines = 2;
        one.textAlignment = NSTextAlignmentCenter;
        one.frame = CGRectMake(side, height - 28, width - 2 * side, 30);
    } else {
        CGFloat x = width - side - kColumn, y = 4;
        for (UIButton *button in _buttons) {
            button.frame = CGRectMake(x, y, kColumn, kModeHeight);
            y += kModeHeight + 2;
            if (button.tag == _mode) _lit.frame = button.frame;
        }
        // The words sit at the foot of the stage, and go up as far as they need.
        CGFloat foot = height - 8;
        _hint.font = [UIFont systemFontOfSize:12];
        _name.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
        _value.font = SGFigures([UIFont systemFontOfSize:26 weight:UIFontWeightBold]);
        CGFloat inner = kColumn - 12, most = MAX(0, foot - y - 4);
        CGFloat hint = _hint.text.length ? MIN(most, ceil([_hint sizeThatFits:CGSizeMake(inner, CGFLOAT_MAX)].height)) : 0;
        CGFloat value = _value.text.length ? 32 : 0;
        CGFloat name = _name.text.length ? MIN(MAX(0, most - value), ceil([_name sizeThatFits:CGSizeMake(inner, CGFLOAT_MAX)].height)) : 0;
        _hint.frame = CGRectMake(x + 12, foot - hint, inner, hint);
        _value.frame = CGRectMake(x + 12, foot - value, inner, value);
        _name.frame = CGRectMake(x + 12, foot - value - name, inner, name);
    }
    if (!CGSizeEqualToSize(_laidFor, stage)) {
        _laidFor = stage;
        _dirty = YES;
        [self draw];
    }
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    [_link invalidate];
    _link = nil;
    if (!self.window) {
        [_motion stopDeviceMotionUpdates];
        _motion = nil;
        return;
    }
    _refSet = NO;
    _last = 0;
    _motion = [CMMotionManager new];
    _motion.deviceMotionUpdateInterval = 1.0 / 60;
    if (_motion.deviceMotionAvailable) [_motion startDeviceMotionUpdates];
    AUDemoTurn *turn = [AUDemoTurn new];
    turn.demo = self;
    _link = [CADisplayLink displayLinkWithTarget:turn selector:@selector(turn:)];
    [_link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
    [self readScene];
}

#pragma mark motion

- (void)dragged:(UIPanGestureRecognizer *)drag {
    CGPoint moved = [drag translationInView:self];
    CGFloat reach = MAX(60, _stage.bounds.size.width * 0.5);
    if (drag.state == UIGestureRecognizerStateBegan) _dragging = YES;
    if (drag.state == UIGestureRecognizerStateEnded || drag.state == UIGestureRecognizerStateCancelled || drag.state == UIGestureRecognizerStateFailed) {
        _dragging = NO;
        _refSet = NO;
        _idle = 0;
    }
    _held = CGPointMake(MAX(-1, MIN(1, moved.x / reach)), MAX(-1, MIN(1, moved.y / reach)));
}

// As UI/AUCoverEffects turns the phone's lean into the scene's, with the same numbers.
- (CGPoint)lean:(double)dt now:(CFTimeInterval)now {
    CMDeviceMotion *motion = _motion.deviceMotion;
    if (!motion) return CGPointZero;
    double gx = motion.gravity.x, gy = motion.gravity.y;
    if (!_refSet) {
        _refX = _gyroX = gx;
        _refY = _gyroY = gy;
        _refSet = YES;
    }
    if (hypot(gx - _gyroX, gy - _gyroY) > 0.035) {   // a hand that holds still, and not only the desk
        _gyroMoved = now;
        _gyroX = gx;
        _gyroY = gy;
    }
    double follow = 1 - exp(-dt / AUTune(@"follow"));
    _refX += (gx - _refX) * follow;
    _refY += (gy - _refY) * follow;
    double full = AUTune(@"tiltFull");
    return CGPointMake(MAX(-1.0, MIN(1.0, (gx - _refX) / full)) * (AUTuneOn(@"invertX") ? -1 : 1),
                       MAX(-1.0, MIN(1.0, -(gy - _refY) / full)) * (AUTuneOn(@"invertY") ? -1 : 1));
}

- (void)turn:(CADisplayLink *)link {
    CFTimeInterval now = CACurrentMediaTime();
    double dt = _last > 0 ? MIN(0.1, MAX(0.001, now - _last)) : 1.0 / 60;
    BOOL lock = _mode == AUDemoLock;
    // At the rate the real one is drawn at, so the number that sets it shows here as well.
    double fps = lock ? AUTune(@"fps") : AUTune(@"appFps");
    if (NSProcessInfo.processInfo.thermalState >= NSProcessInfoThermalStateSerious) fps = MIN(fps, 30);
    if (_last > 0 && now - _last < 1 / fps - 0.004) return;
    _last = now;
    if (UIApplication.sharedApplication.applicationState != UIApplicationStateActive) return;
    _clock += dt;
    if (_makingSince > 0 && now - _makingSince > 90) [self setMakingShown:NO];
    if (_marked && now - _markedAt > 3.2) [self showHint];
    BOOL still = UIAccessibilityIsReduceMotionEnabled();
    CGPoint next;
    if (_dragging) {
        double catch = 1 - exp(-dt / 0.06);
        next = CGPointMake(_tilt.x + (_held.x - _tilt.x) * catch, _tilt.y + (_held.y - _tilt.y) * catch);
    } else if (lock) {
        still |= _lockGround != 0;
        if (!still) _phase = fmod(_phase + dt / MAX(0.5, AUTune(@"loop")), 1);
        CGPoint round = CGPointMake(AUTune(@"orbitX") * sin(2 * M_PI * _phase), AUTune(@"orbitY") * cos(2 * M_PI * _phase));
        double catch = 1 - exp(-dt / 0.05);
        next = still ? CGPointZero : CGPointMake(_tilt.x + (round.x - _tilt.x) * catch, _tilt.y + (round.y - _tilt.y) * catch);
    } else {
        CGPoint lean = [self lean:dt now:now];
        // A phone that lies still shows the scene by itself, a slow sway that gives way to a real turn.
        BOOL resting = !still && now - _gyroMoved > 1.4;
        _idle += ((resting ? 1 : 0) - _idle) * (1 - exp(-dt / (resting ? 0.9 : 0.2)));
        CGPoint sway = CGPointMake(0.85 * sin(_clock * 1.15), 0.5 * sin(_clock * 0.8 + 1));
        CGPoint target = CGPointMake(lean.x * (1 - _idle) + sway.x * _idle, lean.y * (1 - _idle) + sway.y * _idle);
        double smooth = 1 - exp(-dt / AUTune(@"smooth"));
        next = CGPointMake(_tilt.x + (target.x - _tilt.x) * smooth, _tilt.y + (target.y - _tilt.y) * smooth);
    }
    if (lock) [self type];
    BOOL moved = hypot(next.x - _tilt.x, next.y - _tilt.y) > 0.0006;
    _tilt = next;
    if (!moved && !_dirty && !_marked) return;
    [self draw];
}

#pragma mark drawing

static double eased(double t) {
    t = MAX(0.0, MIN(1.0, t));
    return t * t * t * (t * (t * 6 - 15) + 10);
}

- (void)draw {
    CGSize size = _stage.bounds.size;
    if (size.width < 2 || size.height < 2 || !_scene || !self.window) return;
    _dirty = NO;
    BOOL cover = _mode == AUDemoCover, lock = _mode == AUDemoLock;
    double strength = AUNumber(AUKeyDepthStrength, 1.0) * (lock ? AUTune(@"lockBoost") : 1);
    double zoom = AUSceneZoom(strength);
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    BOOL tall = !cover;
    if (_renderer && (!_set || tall != _tall)) {
        [_renderer setScene:_scene tall:tall];
        _tall = tall;
        _set = YES;
    }
    double high = _renderer ? _renderer.frameTall : 1, above = _renderer ? _renderer.frameTop : 0;
    double side = cover ? size.width * zoom : lock ? size.width * zoom : size.width * AUTune(@"fillCrop") * zoom;
    double middle = cover ? size.height / 2 : size.height * (lock ? AUTune(@"lockCenter") : AUTune(@"fillCenter"));
    CGRect picture = CGRectMake((size.width - side) / 2, middle - side / 2 - above * side, side, side * high);
    _picture.frame = (CGRect){CGPointZero, size};
    _ground.frame = (CGRect){CGPointZero, size};
    // Without the scene the real cover stands still; «Одним слоем» slides it whole.
    BOOL off = !AUEnabled(AUKeyDepth), flat = !_renderer || (!lock && (off || AUInteger(AUKeyMotionMode, 0) == 1));
    NSInteger ground = lock ? _lockGround : 0;
    _picture.hidden = ground >= 2;
    _small.hidden = ground != 2 && ground != 3;
    if (ground >= 2) {
        CGFloat each = size.width * (ground == 2 ? 0.74 : 0.30);
        _small.frame = CGRectMake((size.width - each) / 2, size.height * (ground == 2 ? 0.48 : 0.60) - each / 2, each, each);
        _small.cornerRadius = each * 0.05;
    }
    _still.hidden = !flat;
    if (_renderer) _renderer.layer.frame = picture;
    if (flat) {
        double slide = off ? 0 : AUSceneMotion * AUNumber(AUKeyDepthStrength, 1.0) * side * 0.5;
        _still.frame = CGRectOffset(CGRectMake((size.width - side) / 2, middle - side / 2, side, side), _tilt.x * slide, _tilt.y * slide);
    }
    [self placeEdges:picture side:side size:size];
    [self placeShade:size];
    [self placeMarks:CGRectMake((size.width - side) / 2, middle - side / 2, side, side) size:size];
    if (flat || ground >= 2) {
        _renderer.layer.hidden = YES;   // drawing it shows it again
    } else {
        double h = picture.size.height, y = picture.origin.y, H = size.height, top = above * side;
        if (cover) {
            [_renderer clearBlur];
        } else if (lock) {
            double from = AUTune(@"lockBlurFrom"), to = MAX(from + 0.05, AUTune(@"lockBlurTo")), blur = AUTune(@"lockBlur"), span = to - from;
            [_renderer setBlurRamp1:CGPointMake((from * H - y) / h, ((from + span * 0.5) * H - y) / h) size1:0.010 * blur
                              ramp2:CGPointMake(((from + span * 0.3) * H - y) / h, (to * H - y) / h) size2:0.030 * blur];
            if (top > 1) [_renderer setTopBlurFrom:(top + side * 0.10) / h to:(top - side * 0.5) / h size:0.030 * blur];
        } else {
            double f1 = AUTune(@"blur1From"), t1 = MAX(f1 + 0.01, AUTune(@"blur1To")), f2 = AUTune(@"blur2From"), t2 = MAX(f2 + 0.01, AUTune(@"blur2To"));
            [_renderer setBlurRamp1:CGPointMake((f1 * H - y) / h, (t1 * H - y) / h) size1:AUTune(@"blur1Size") / 100
                              ramp2:CGPointMake((f2 * H - y) / h, (t2 * H - y) / h) size2:AUTune(@"blur2Size") / 100];
            double reach = AUTune(@"topBlurReach");
            if (top > 1 && reach > 0.001) [_renderer setTopBlurFrom:top / h to:(top - side * reach) / h size:AUTune(@"blur2Size") / 100];
        }
        _renderer.strength = strength;
        _renderer.tilt = _tilt;
        [_renderer layoutForScale:self.window.screen.scale];
        [_renderer render];
    }
    [CATransaction commit];
}

// Fill melts into the player's color lower down; a cover with no room painted round it dissolves at its own edges.
- (void)placeEdges:(CGRect)picture side:(double)side size:(CGSize)size {
    if (_mode == AUDemoCover) {
        _picture.layer.mask = nil;
        return;
    }
    BOOL fill = _mode == AUDemoFill;
    double from = AUTune(@"fadeFrom"), to = MAX(from + 0.01, AUTune(@"fadeTo"));
    double top = CGRectGetMinY(picture), foot = CGRectGetMaxY(picture);
    NSMutableArray *locations = [NSMutableArray array], *colors = [NSMutableArray array];
    for (int i = 0; i <= 40; i++) {
        double share = i / 40.0, y = share * size.height, alpha = fill ? 1 - eased((share - from) / (to - from)) : 1;
        if (top > 0.5) alpha *= eased((y - top) / (side * 0.14));
        if (foot < size.height - 0.5) alpha *= eased((foot - y) / (side * 0.30));
        [locations addObject:@(share)];
        [colors addObject:(id)[UIColor colorWithWhite:1 alpha:alpha].CGColor];
    }
    _edges.frame = (CGRect){CGPointZero, size};
    _edges.locations = locations;
    _edges.colors = colors;
    if (_picture.layer.mask != _edges) _picture.layer.mask = _edges;
}

- (void)placeShade:(CGSize)size {
    id (^black)(double) = ^id(double alpha) { return (id)[UIColor colorWithWhite:0 alpha:alpha].CGColor; };
    _shade.hidden = _mode == AUDemoCover;
    _shade.frame = (CGRect){CGPointZero, size};
    if (_mode == AUDemoFill) {
        double dark = AUTune(@"fillShade");
        _shade.colors = @[black(dark), black(dark * 0.6), black(0), black(0), black(dark), black(dark)];
        _shade.locations = @[@0, @0.10, @0.20, @0.50, @0.74, @1];
    } else if (_mode == AUDemoLock) {
        double high = AUTune(@"lockShadeHeight");
        _shade.colors = @[black(0), black(0), black(AUTune(@"lockShade"))];
        _shade.locations = @[@0, @(1 - high), @1];
    }
}

// Where the number being changed is on the screen: a stretch between two dashed lines, or the cover's own frame.
- (void)placeMarks:(CGRect)cover size:(CGSize)size {
    double a = -1, b = -1;
    BOOL frame = NO;
    NSString *name = _marked ?: @"";
    if (_mode == AUDemoFill) {
        NSDictionary<NSString *, NSArray *> *bands = @{@"blur1": @[@"blur1From", @"blur1To"], @"blur2": @[@"blur2From", @"blur2To"], @"fade": @[@"fadeFrom", @"fadeTo"]};
        for (NSString *kind in bands) if ([name hasPrefix:kind]) {
            a = AUTune(bands[kind][0]);
            b = MAX(a + 0.01, AUTune(bands[kind][1]));
        }
        if ([name isEqualToString:@"fillCenter"] || [name isEqualToString:@"fillCrop"]) frame = YES;
        if ([name isEqualToString:@"topBlurReach"]) {
            b = CGRectGetMinY(cover) / size.height;
            a = b - AUTune(name) * cover.size.width / size.height;
        }
    } else if (_mode == AUDemoLock) {
        if ([name isEqualToString:@"lockBlur"] || [name isEqualToString:@"lockBlurFrom"] || [name isEqualToString:@"lockBlurTo"]) {
            a = AUTune(@"lockBlurFrom");
            b = MAX(a + 0.01, AUTune(@"lockBlurTo"));
        }
        if ([name isEqualToString:@"lockShade"] || [name isEqualToString:@"lockShadeHeight"]) {
            a = 1 - AUTune(@"lockShadeHeight");
            b = 1;
        }
        if ([name isEqualToString:@"lockCenter"]) frame = YES;
    }
    BOOL shown = frame || b > a;
    double age = CACurrentMediaTime() - _markedAt;
    float opacity = shown ? (float)MAX(0, MIN(1, (2.2 - age) / 0.5)) : 0;
    _band.opacity = frame ? 0 : opacity;
    _lines.opacity = opacity;
    if (!shown) return;
    UIBezierPath *path = [UIBezierPath bezierPath];
    if (frame) {
        path = [UIBezierPath bezierPathWithRoundedRect:CGRectInset(cover, 1, 1) cornerRadius:4];
        [path moveToPoint:CGPointMake(0, CGRectGetMidY(cover))];
        [path addLineToPoint:CGPointMake(size.width, CGRectGetMidY(cover))];
    } else {
        double y1 = MAX(0, a * size.height), y2 = MIN(size.height, b * size.height);
        _band.frame = CGRectMake(0, y1, size.width, MAX(0, y2 - y1));
        for (NSNumber *y in @[@(y1), @(y2)]) {
            [path moveToPoint:CGPointMake(0, y.doubleValue)];
            [path addLineToPoint:CGPointMake(size.width, y.doubleValue)];
        }
    }
    _lines.frame = (CGRect){CGPointZero, size};
    _lines.path = path.CGPath;
}

@end
