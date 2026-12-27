// Music-style genre tiles use the artwork already loaded by each Spotify cell.
// Tree (trees/clean/search/01.txt:332-339): Control<Box> id=Components.UI.CategoryCardBrowse 177x108 >
// Encore.Box 177x108 clips > UIView r=4 clips (the Box's content view) > Encore.ImageView (the cover, turned 25 degrees
// at the trailing edge) and SPTEncoreLabel {8, 8} 120x18 (the title). The color is in no view: Box's layoutSubviews sets
// the path and the fill color of its animationLayer, a CAShapeLayer among its layer's sublayers, from the card's color
// set on every pass (Encore_LayoutKit.Box's fields, and -[Box layoutSubviews] calling setPath: and setFillColor:,
// 2026-09-17). So the color is read off that layer, and the layer is hidden rather than cleared, since Spotify fills it again.
#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Search.h"

static const CGFloat kFarBrightness = 0.62;
static const CGFloat kTitleInset = 12;
static const CGFloat kPressScale = 0.96;

static char kPartsKey, kRoundedKey;

@interface UIView (SGREncoreBox)
- (BOOL)isHighlighted;
@end

@interface SGRSearchCardPlate : UIView
@end

@implementation SGRSearchCardPlate
+ (Class)layerClass {
    return CAGradientLayer.class;
}
@end

@interface SGRSearchCardParts : NSObject
@property (nonatomic) SGRSearchCardPlate *plate;
@property (nonatomic) UIImageView *art;
@property (nonatomic) SGRSearchCardPlate *shade;
@property (nonatomic, weak) UIImageView *source;
@property (nonatomic) UILabel *caption;
@property (nonatomic) UIColor *color;
@end

@implementation SGRSearchCardParts
@end

static void logOnce(NSString *what) {
    static NSMutableSet<NSString *> *logged;
    if (!logged) logged = [NSMutableSet set];
    if ([logged containsObject:what]) return;
    [logged addObject:what];
    SGLog(@"redesign search: %@", what);
}

static BOOL isCategoryCard(UIView *box) {
    return [box.superview.accessibilityIdentifier isEqualToString:@"Components.UI.CategoryCardBrowse"];
}

// The Box's animationLayer: a shape layer no view owns.
static CAShapeLayer *fillLayerOf(UIView *box) {
    for (CALayer *layer in box.layer.sublayers) {
        if ([layer isKindOfClass:CAShapeLayer.class] && ![layer.delegate isKindOfClass:UIView.class]) return (CAShapeLayer *)layer;
    }
    return nil;
}

// Any other shape layer of the Box's that paints goes too: the glass is the card's only surface.
static void hideFills(UIView *box) {
    for (CALayer *layer in box.layer.sublayers) {
        if (![layer isKindOfClass:CAShapeLayer.class] || [layer.delegate isKindOfClass:UIView.class] || layer.hidden) continue;
        if (((CAShapeLayer *)layer).fillColor) layer.hidden = YES;
    }
}

// The Box's content view: its one subview of its own size that clips.
static UIView *contentOf(UIView *box) {
    for (UIView *sub in box.subviews) {
        if (sub.clipsToBounds && CGSizeEqualToSize(sub.bounds.size, box.bounds.size)) return sub;
    }
    return nil;
}

static void roundCorners(UIView *view, CGFloat radius) {
    CALayer *layer = view.layer;
    if (layer.cornerRadius != radius) layer.cornerRadius = radius;
    if (layer.cornerCurve != kCACornerCurveContinuous) layer.cornerCurve = kCACornerCurveContinuous;
}

static UIColor *darker(UIColor *color) {
    CGFloat hue = 0, saturation = 0, brightness = 0, alpha = 1;
    if (![color getHue:&hue saturation:&saturation brightness:&brightness alpha:&alpha]) return color;
    return [UIColor colorWithHue:hue saturation:saturation brightness:brightness * kFarBrightness alpha:alpha];
}

static SGRSearchCardParts *partsIn(UIView *box, UIView *content) {
    SGRSearchCardParts *parts = objc_getAssociatedObject(box, &kPartsKey);
    if (!parts) {
        parts = [SGRSearchCardParts new];
        SGRSearchCardPlate *plate = [SGRSearchCardPlate new];
        plate.userInteractionEnabled = NO;
        plate.accessibilityElementsHidden = YES;
        plate.layer.zPosition = -2;
        CAGradientLayer *gradient = (CAGradientLayer *)plate.layer;
        gradient.startPoint = CGPointMake(0, 0);
        gradient.endPoint = CGPointMake(1, 1);
        parts.plate = plate;
        objc_setAssociatedObject(box, &kPartsKey, parts, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (!parts.art) {
        parts.art = [UIImageView new];
        parts.art.contentMode = UIViewContentModeScaleAspectFill;
        parts.art.clipsToBounds = YES;
        parts.art.alpha = 0.60;
        parts.shade = [SGRSearchCardPlate new];
        CAGradientLayer *shade = (CAGradientLayer *)parts.shade.layer;
        shade.colors = @[(id)[UIColor colorWithWhite:0 alpha:0].CGColor, (id)[UIColor colorWithWhite:0 alpha:0.56].CGColor];
        shade.locations = @[@0.18, @1];
        parts.caption = [UILabel new];
        parts.caption.font = SGRFont(UIFontTextStyleBody, UIFontWeightSemibold, UIContentSizeCategoryLarge);
        parts.caption.textColor = UIColor.whiteColor;
        parts.caption.numberOfLines = 2;
        parts.caption.adjustsFontSizeToFitWidth = YES;
        parts.caption.minimumScaleFactor = 0.76;
        parts.caption.lineBreakMode = NSLineBreakByTruncatingTail;
        parts.art.layer.zPosition = -1;
        parts.shade.layer.zPosition = 1;
        parts.caption.layer.zPosition = 2;
    }
    for (UIView *part in @[parts.plate, parts.art, parts.shade, parts.caption]) {
        if (part.superview == content) continue;
        part.userInteractionEnabled = NO;
        part.accessibilityElementsHidden = YES;
        [content addSubview:part];
    }
    return parts;
}

static void paint(SGRSearchCardParts *parts, UIColor *color) {
    if ([parts.color isEqual:color]) return;
    parts.color = color;
    ((CAGradientLayer *)parts.plate.layer).colors = @[(id)color.CGColor, (id)darker(color).CGColor];
}

static void composeTile(SGRSearchCardParts *parts, UIView *content) {
    UILabel *title = nil;
    UIView *cover = nil;
    for (UIView *sub in content.subviews) {
        if (sub != parts.caption && [sub isKindOfClass:UILabel.class]) title = (UILabel *)sub;
        if ([sub.accessibilityIdentifier isEqualToString:@"Encore.ImageView"]) cover = sub;
    }
    UIImageView *source = (UIImageView *)SGFirstView(cover, ^BOOL(UIView *view) {
        return [view isKindOfClass:UIImageView.class];
    });
    if (parts.source != source) {
        parts.source = source;
        __weak SGRSearchCardParts *weak = parts;
        if (source) SGRObserveImage(source, ^(UIImageView *changed) {
            SGRSearchCardParts *tile = weak;
            if (tile.source == changed) tile.art.image = changed.image;
        });
    }
    if (parts.art.image != source.image) parts.art.image = source.image;
    if (source && cover.layer.opacity != 0) cover.layer.opacity = 0;
    CGRect bounds = content.bounds;
    for (UIView *view in @[parts.plate, parts.art, parts.shade])
        if (!CGRectEqualToRect(view.frame, bounds)) view.frame = bounds;
    if (![parts.caption.text isEqual:title.text]) parts.caption.text = title.text;
    if (!title.text.length) return;
    CGFloat width = MAX(1, bounds.size.width - 2 * kTitleInset);
    CGFloat height = MIN(MAX(0, bounds.size.height - 14), ceil([parts.caption sizeThatFits:CGSizeMake(width, CGFLOAT_MAX)].height));
    CGRect frame = CGRectMake(kTitleInset, bounds.size.height - height - 10, width, height);
    if (!CGRectEqualToRect(parts.caption.frame, frame)) parts.caption.frame = frame;
    if (title.layer.opacity != 0) title.layer.opacity = 0;
}

static void style(UIView *box) {
    if (!isCategoryCard(box)) return;
    UIView *content = contentOf(box);
    CAShapeLayer *fill = fillLayerOf(box);
    if (!content || !fill) {
        logOnce([NSString stringWithFormat:@"a category card without its %@, left as Spotify's", content ? @"fill layer" : @"content view"]);
        return;
    }
    // A pressed card's fill is Spotify's pressed shade; the color is taken while it is not pressed.
    CGColorRef fillColor = fill.fillColor;
    SGRSearchCardParts *parts = partsIn(box, content);
    if (fillColor && CGColorGetAlpha(fillColor) > 0 && ![box isHighlighted]) paint(parts, [UIColor colorWithCGColor:fillColor]);
    if (!parts.color) return;
    hideFills(box);

    // The card is cut at the card radius by the Box, which clips already and which Spotify gives no radius. Spotify puts
    // its own 4pt back on the content view between layout passes, and the color and the cover then showed past the glass
    // at the corners (on the phone, 2026-09-17); the content view keeps the card radius only for as long as it lasts.
    if (content.layer.cornerRadius != SGRRadiusCard && objc_getAssociatedObject(box, &kRoundedKey)) {
        logOnce([NSString stringWithFormat:@"Spotify set a card's content radius back to %.0f; the Box's corner holds", content.layer.cornerRadius]);
    }
    objc_setAssociatedObject(box, &kRoundedKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    roundCorners(box, SGRRadiusCard);
    if (!box.layer.masksToBounds) box.layer.masksToBounds = YES;
    roundCorners(content, SGRRadiusCard);
    composeTile(parts, content);
    logOnce(@"genre artwork with a lower leading title");
}

%hook _TtCE16Encore_LayoutKitO16EncoreFoundation6Encore3Box
- (void)layoutSubviews {
    %orig;
    style((UIView *)self);
}

- (void)setHighlighted:(BOOL)highlighted {
    UIView *box = (UIView *)self;
    BOOL was = [box isHighlighted];
    %orig;
    if (was == highlighted || !isCategoryCard(box)) return;
    SGRAnimate(SGRMotionPress, ^{
        box.transform = highlighted ? CGAffineTransformMakeScale(kPressScale, kPressScale) : CGAffineTransformIdentity;
    }, nil);
}
%end

%ctor {
    if (!SGRedesignedUI()) return;
    %init;
    SGRequireClasses(@[@"_TtCE16Encore_LayoutKitO16EncoreFoundation6Encore3Box"]);
}
