// Original Aura contributions © 2026 fuckmmw. See /NOTICE for the GPL v3 §7(b) attribution term.
#import "AUPlayerFill.h"
#import "AUCoverEffects.h"
#import "Aura/Core/AUCore.h"
#import "Aura/Core/AUHost.h"
#import "Aura/Core/AUTune.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Redesigned/Player/Player.h"
#import <Accelerate/Accelerate.h>

// How much of the still cover dissolves at its top and at its foot, as shares of its side.
static const CGFloat kFeatherTop = 0.14, kFeatherFoot = 0.30;
// The dark over the blurred copy behind the lyrics, so white text reads on any cover.
static const CGFloat kLyricsShade = 0.42;

static NSDictionary *noActions(void) {
    id off = NSNull.null;
    return @{@"bounds": off, @"position": off, @"frame": off, @"contents": off, @"opacity": off, @"hidden": off,
             @"mask": off, @"colors": off, @"locations": off};
}

static CALayer *layerOf(Class kind) {
    CALayer *layer = [kind layer];
    layer.actions = noActions();
    return layer;
}

// A small copy of the cover, blurred till nothing of its drawing is left but its colours.
static UIImage *blurredCopy(UIImage *image) {
    CGImageRef cg = image.CGImage;
    if (!cg) return nil;
    const size_t side = 96;
    CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGContextRef c = CGBitmapContextCreate(NULL, side, side, 8, 0, space, (CGBitmapInfo)kCGImageAlphaNoneSkipLast | kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(space);
    if (!c) return nil;
    CGContextSetInterpolationQuality(c, kCGInterpolationMedium);
    CGContextDrawImage(c, CGRectMake(0, 0, side, side), cg);
    vImage_Buffer a = {CGBitmapContextGetData(c), side, side, CGBitmapContextGetBytesPerRow(c)};
    NSMutableData *scratch = [NSMutableData dataWithLength:a.rowBytes * side];
    vImage_Buffer b = {scratch.mutableBytes, side, side, a.rowBytes};
    for (int i = 0; i < 2; i++) {
        vImageTentConvolve_ARGB8888(&a, &b, NULL, 0, 0, 15, 15, NULL, kvImageEdgeExtend);
        vImageTentConvolve_ARGB8888(&b, &a, NULL, 0, 0, 15, 15, NULL, kvImageEdgeExtend);
    }
    CGImageRef made = CGBitmapContextCreateImage(c);
    CGContextRelease(c);
    UIImage *blurred = made ? [UIImage imageWithCGImage:made] : nil;
    CGImageRelease(made);
    return blurred;
}

static UIImage *composed(UIImage *image, UIImage *blurred, CGSize size, CGFloat side, CGFloat middle) {
    UIGraphicsImageRendererFormat *format = [UIGraphicsImageRendererFormat new];
    format.opaque = YES;
    format.scale = 2;
    return [[[UIGraphicsImageRenderer alloc] initWithSize:size format:format] imageWithActions:^(UIGraphicsImageRendererContext *context) {
        CGContextRef c = context.CGContext;
        CGFloat whole = MAX(size.width, size.height);
        [blurred drawInRect:CGRectMake((size.width - whole) / 2, (size.height - whole) / 2, whole, whole)];
        CGRect cover = CGRectMake((size.width - side) / 2, middle - side / 2, side, side);
        CGColorSpaceRef gray = CGColorSpaceCreateDeviceGray();
        CGGradientRef ramp = CGGradientCreateWithColorComponents(gray, (CGFloat[]){1, 0, 1, 1, 1, 1, 1, 0},
                                                                 (CGFloat[]){0, kFeatherTop, 1 - kFeatherFoot, 1}, 4);
        CGColorSpaceRelease(gray);
        CGContextBeginTransparencyLayerWithRect(c, cover, NULL);
        [image drawInRect:cover];
        CGContextSetBlendMode(c, kCGBlendModeDestinationIn);
        CGContextDrawLinearGradient(c, ramp, CGPointMake(0, CGRectGetMinY(cover)), CGPointMake(0, CGRectGetMaxY(cover)), 0);
        CGContextEndTransparencyLayer(c);
        CGGradientRelease(ramp);
    }];
}

@implementation AUPlayerFillView {
    CAGradientLayer *_fade, *_shade;
    CALayer *_veil, *_veilShade;
    UIImage *_picture, *_blurred;
    NSString *_composedAs;
    NSUInteger _turn;
    BOOL _veiled;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.userInteractionEnabled = NO;
    self.accessibilityElementsHidden = YES;
    self.clipsToBounds = YES;
    _fill = layerOf(CALayer.class);
    _fill.contentsGravity = kCAGravityResize;
    _fill.masksToBounds = YES;
    _fade = (CAGradientLayer *)layerOf(CAGradientLayer.class);
    _fill.mask = _fade;
    _shade = (CAGradientLayer *)layerOf(CAGradientLayer.class);
    _veil = layerOf(CALayer.class);
    _veil.contentsGravity = kCAGravityResizeAspectFill;
    _veil.masksToBounds = YES;
    _veil.opacity = 0;
    _veilShade = layerOf(CALayer.class);
    _veilShade.backgroundColor = [UIColor colorWithWhite:0 alpha:kLyricsShade].CGColor;
    [_veil addSublayer:_veilShade];
    for (CALayer *layer in @[_fill, _shade, _veil]) [self.layer addSublayer:layer];
    NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
    [center addObserver:self selector:@selector(readArtwork) name:AUHostArtworkNotification() object:nil];
    [center addObserver:self selector:@selector(setNeedsLayout) name:AUSettingsDidChangeNotification object:nil];
    [self readArtwork];
    return self;
}

- (void)readArtwork {
    UIImage *image = AUHostArtwork(NULL, NULL, NULL);
    if (!image || image == _picture) return;
    _picture = image;
    _blurred = nil;
    _composedAs = nil;
    [self compose];
}

- (void)compose {
    CGSize size = self.bounds.size;
    if (!_picture.CGImage || size.width < 1 || size.height < 1) return;
    CGFloat side = size.width * AUTune(@"fillCrop"), middle = size.height * AUTune(@"fillCenter");
    NSString *as = [NSString stringWithFormat:@"%.0fx%.0f %.1f %.1f", size.width, size.height, side, middle];
    if ([as isEqualToString:_composedAs]) return;
    _composedAs = as;
    NSUInteger turn = ++_turn;
    UIImage *picture = _picture, *known = _blurred;
    __weak AUPlayerFillView *weakSelf = self;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        UIImage *blurred = known ?: blurredCopy(picture);
        UIImage *made = composed(picture, blurred, size, side, middle);
        dispatch_async(dispatch_get_main_queue(), ^{
            AUPlayerFillView *view = weakSelf;
            if (!view || turn != view->_turn) return;
            view->_blurred = blurred;
            [view show:made on:view->_fill];
            [view show:blurred on:view->_veil];
        });
    });
}

- (void)show:(UIImage *)image on:(CALayer *)layer {
    if (layer.contents && self.window) {
        CATransition *fade = [CATransition animation];
        fade.type = kCATransitionFade;
        fade.duration = 0.25;
        [layer addAnimation:fade forKey:@"picture"];
    }
    layer.contents = (__bridge id)image.CGImage;
}

// Behind the lyrics: the blurred copy over everything. The scene under it holds still (UI/AUCoverEffects).
- (void)setVeiled:(BOOL)veiled animated:(BOOL)animated {
    if (veiled == _veiled) return;
    _veiled = veiled;
    float to = veiled ? 1 : 0;
    if (animated) {
        CABasicAnimation *fade = [CABasicAnimation animationWithKeyPath:@"opacity"];
        fade.fromValue = @((_veil.presentationLayer ?: _veil).opacity);
        fade.toValue = @(to);
        fade.duration = SGRCrossfade;
        fade.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
        [_veil addAnimation:fade forKey:@"veil"];
    }
    _veil.opacity = to;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect bounds = self.bounds;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _fill.frame = bounds;
    _fade.frame = bounds;
    _shade.frame = bounds;
    _veil.frame = bounds;
    _veilShade.frame = bounds;
    // Into the player's colour, smoothly: no edge where it begins or ends.
    CGFloat from = AUTune(@"fadeFrom"), to = MAX(from + 0.01, AUTune(@"fadeTo"));
    NSMutableArray *locations = [NSMutableArray arrayWithObject:@0];
    NSMutableArray *colors = [NSMutableArray arrayWithObject:(id)UIColor.whiteColor.CGColor];
    for (int i = 0; i <= 12; i++) {
        CGFloat t = i / 12.0, smooth = t * t * t * (t * (t * 6 - 15) + 10);
        [locations addObject:@(MIN(1, from + (to - from) * t))];
        [colors addObject:(id)[UIColor colorWithWhite:1 alpha:1 - smooth].CGColor];
    }
    _fade.locations = locations;
    _fade.colors = colors;
    // A touch of shade under the status bar and the header, and under the title and the controls.
    CGFloat dark = AUTune(@"fillShade");
    UIColor *(^black)(CGFloat) = ^(CGFloat alpha) { return [UIColor colorWithWhite:0 alpha:alpha]; };
    _shade.colors = @[(id)black(dark).CGColor, (id)black(dark * 0.6).CGColor, (id)black(0).CGColor, (id)black(0).CGColor,
                      (id)black(dark).CGColor, (id)black(dark).CGColor];
    _shade.locations = @[@0, @0.10, @0.20, @0.50, @0.74, @1];
    [CATransaction commit];
    [self compose];
    AUCoverEffectsFieldLaidOut(self);
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (self.window) [self readArtwork];
    AUCoverEffectsFieldLaidOut(self);
}

@end

#pragma mark - in the player (Redesigned/Player/Player.h)

static AUPlayerFillView *sg_fill;

BOOL SGRPlayerFillShowing(void) {
    return SGRPlayerBackground() == SGRPlayerBackgroundFill && !SGRPlayerVideoShowing();
}

BOOL SGRPlayerFillWantsMotion(void) {
    return AUFlag(AUKeyFillAnimated);
}

AUPlayerFillView *AUPlayerFillShown(void) {
    return sg_fill.window && !SGRPlayerMotionShowing() ? sg_fill : nil;
}

void SGRPlayerFillUpdate(void) {
    SGRArtworkField *field = SGRPlayerField();
    if (!SGRPlayerFillShowing() || !field) {
        AUPlayerFillView *old = sg_fill;
        sg_fill = nil;
        if (!old) return;
        [old removeFromSuperview];
        AUCoverEffectsFieldLaidOut(old);
        return;
    }
    BOOL made = !sg_fill;
    if (made) {
        sg_fill = [[AUPlayerFillView alloc] initWithFrame:CGRectZero];
        AULog(@"fill: the cover over the player");
    }
    if (sg_fill.superview != field) {
        // Under an animated artwork's clip, should one be there first.
        UIView *over = field.subviews.firstObject;
        if (over) [field insertSubview:sg_fill belowSubview:over];
        else [field addSubview:sg_fill];
    }
    CGSize size = field.bounds.size;
    CGRect frame = CGRectMake(0, 0, size.width, field.window.bounds.size.height ?: UIScreen.mainScreen.bounds.size.height);
    if (!CGRectEqualToRect(sg_fill.frame, frame)) sg_fill.frame = frame;
    if (made) [sg_fill setVeiled:SGRPlayerLyricsOpen() animated:NO];
}

void SGRPlayerFillLyricsChanged(void) {
    [sg_fill setVeiled:SGRPlayerLyricsOpen() animated:sg_fill.window != nil];
    AUCoverEffectsCoverChanged();
}
