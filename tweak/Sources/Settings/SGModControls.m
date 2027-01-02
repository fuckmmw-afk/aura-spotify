// Original Aura contributions © 2026 fuckmmw. See /NOTICE for the GPL v3 §7(b) attribution term.
#import "SGModControls.h"
#import "SGPageStyle.h"
#import "Core/SGCore.h"

static const CGFloat kSide = SGRowEdge, kTop = 11, kGap = 10, kBottom = 12;

NSString *SGRowNumberText(SGModRow *row, double value) {
    return row.format ? row.format(value) : [NSString stringWithFormat:@"%g", value];
}

@implementation SGModDrag

- (instancetype)initWithTarget:(id)target action:(SEL)action {
    if (!(self = [super initWithTarget:target action:action])) return nil;
    self.delegate = self;
    self.maximumNumberOfTouches = 1;
    return self;
}

- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)drag {
    CGPoint moved = [self translationInView:self.view], at = [self locationInView:self.view];
    if (fabs(moved.x) >= fabs(moved.y)) return YES;
    return self.takesAnyWay && self.takesAnyWay(CGPointMake(at.x - moved.x, at.y - moved.y));
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)drag shouldBeRequiredToFailByGestureRecognizer:(UIGestureRecognizer *)other {
    return [other isKindOfClass:UIPanGestureRecognizer.class] && ![other.view isDescendantOfView:self.view];
}

@end

// One number of a control, for VoiceOver: swiped up and down a step at a time.
@interface SGPartElement : UIAccessibilityElement
@property (nonatomic, strong) SGModRow *part;
@property (nonatomic, copy) void (^set)(double value);
@end

@implementation SGPartElement
- (UIAccessibilityTraits)accessibilityTraits { return UIAccessibilityTraitAdjustable; }
- (NSString *)accessibilityLabel { return SGL(self.part.title); }
- (NSString *)accessibilityValue { return SGRowNumberText(self.part, self.part.number()); }
- (void)step:(double)way {
    SGModRow *part = self.part;
    double range = part.maximum - part.minimum, step = MAX(part.step, range / 20);
    if (self.set) self.set(SGRowSnapped(part, part.number() + way * step));
}
- (void)accessibilityIncrement { [self step:1]; }
- (void)accessibilityDecrement { [self step:-1]; }
@end

#pragma mark - the words over a control

// What the band, the dials and the cards share: the row's words, its numbers as they were last shown, and how
// one is set by a finger.
@interface SGModPartsCell : UITableViewCell <SGModControl>
@property (nonatomic, strong) SGModRow *row;
@property (nonatomic, strong, readonly) UILabel *name, *note, *reading;
@property (nonatomic, strong) NSMutableArray<NSNumber *> *numbers;
@property (nonatomic) BOOL held;
+ (CGFloat)controlHeight:(SGModRow *)row width:(CGFloat)width;
- (void)layOutControl:(CGRect)frame;
- (void)numbersChanged:(BOOL)animated;
- (NSString *)readingText;
- (void)setPart:(NSUInteger)index to:(double)value;
- (void)resetParts:(NSIndexSet *)parts;
- (UIView *)speaksFor;   // the view whose numbers VoiceOver reads
@end

@implementation SGModPartsCell

+ (CGFloat)heightFor:(SGModRow *)row width:(CGFloat)width {
    CGFloat words = row.title.length ? SGSliderTextHeight(SGL(row.title), SGRowSubtitle(row), width - 2 * kSide) + kGap : 0;
    return kTop + words + [self controlHeight:row width:width - 2 * kSide] + kBottom;
}

+ (CGFloat)controlHeight:(SGModRow *)row width:(CGFloat)width { return 44; }

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)identifier {
    if (!(self = [super initWithStyle:style reuseIdentifier:identifier])) return nil;
    self.selectionStyle = UITableViewCellSelectionStyleNone;
    _name = [UILabel new];
    _name.textColor = SGInk();
    _note = [UILabel new];
    _note.textColor = SGGrey();
    _reading = [UILabel new];
    _reading.textColor = SGGrey();
    for (UILabel *label in @[_name, _note, _reading]) [self.contentView addSubview:label];
    return self;
}

- (void)showRow:(SGModRow *)row {
    _row = row;
    _name.font = SGTitleFont();
    _note.font = SGSubtitleFont();
    _reading.font = SGFigures(SGTitleFont());
    _name.text = SGL(row.title);
    _note.text = SGRowSubtitle(row);
    _note.hidden = !row.subtitle.length;
    _numbers = [NSMutableArray array];
    for (SGModRow *part in row.parts) [_numbers addObject:@(SGRowSnapped(part, part.number()))];
    _reading.text = [self readingText];
    [self numbersChanged:NO];
    [self speak];
    [self setNeedsLayout];
}

- (UIView *)speaksFor { return nil; }

- (void)speak {
    UIView *view = [self speaksFor];
    if (!view) return;
    NSMutableArray *elements = [NSMutableArray array];
    __weak typeof(self) weakSelf = self;
    [self.row.parts enumerateObjectsUsingBlock:^(SGModRow *part, NSUInteger i, BOOL *stop) {
        SGPartElement *element = [[SGPartElement alloc] initWithAccessibilityContainer:view];
        element.part = part;
        element.set = ^(double value) { [weakSelf setPart:i to:value]; };
        element.accessibilityFrameInContainerSpace = CGRectMake(0, 0, 320, 44);
        [elements addObject:element];
    }];
    view.accessibilityElements = elements;
}

- (NSString *)readingText { return nil; }
- (void)numbersChanged:(BOOL)animated {}
- (void)layOutControl:(CGRect)frame {}
- (BOOL)isHeld { return self.held; }

- (void)setPart:(NSUInteger)index to:(double)value {
    SGModRow *part = self.row.parts[index];
    value = SGRowSnapped(part, value);
    if (self.numbers[index].doubleValue == value) return;
    self.numbers[index] = @(value);
    if (part.setNumber) part.setNumber(value);
    NSInteger steps = part.step > 0 ? lround((part.maximum - part.minimum) / part.step) : 0;
    if ((steps > 0 && steps <= 24) || (part.standard && fabs(part.standard.doubleValue - value) < part.step / 2)) SGMenuTick();
    [self numbersChanged:NO];
    self.reading.text = [self readingText];
    [self setNeedsLayout];
}

- (void)resetParts:(NSIndexSet *)parts {
    __block BOOL moved = NO;
    [parts enumerateIndexesUsingBlock:^(NSUInteger i, BOOL *stop) {
        SGModRow *part = self.row.parts[i];
        if (!part.standard) return;
        double value = SGRowSnapped(part, part.standard.doubleValue);
        if (self.numbers[i].doubleValue == value) return;
        self.numbers[i] = @(value);
        if (part.setNumber) part.setNumber(value);
        moved = YES;
    }];
    if (!moved) return;
    SGMenuTap();
    [self numbersChanged:YES];
    self.reading.text = [self readingText];
    [self setNeedsLayout];
}

- (void)readRow {
    if (self.held) return;
    BOOL moved = NO;
    for (NSUInteger i = 0; i < self.row.parts.count; i++) {
        double value = SGRowSnapped(self.row.parts[i], self.row.parts[i].number());
        if (value == self.numbers[i].doubleValue) continue;
        self.numbers[i] = @(value);
        moved = YES;
    }
    if (!moved) return;
    [self numbersChanged:YES];
    self.reading.text = [self readingText];
    [self setNeedsLayout];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = self.contentView.bounds.size.width, y = kTop;
    if (self.row.title.length) {
        y = SGLayOutSliderText(self.name, self.reading, self.note, kSide, kTop, width - 2 * kSide) + kGap;
    }
    [self layOutControl:CGRectMake(kSide, y, width - 2 * kSide, MAX(1, self.contentView.bounds.size.height - y - kBottom))];
}

@end

// How far along its range a number is, 0...1.
static CGFloat shareOf(SGModRow *part, double value) {
    double range = part.maximum - part.minimum;
    return range > 0 ? (CGFloat)MAX(0, MIN(1, (value - part.minimum) / range)) : 0;
}

static UIView *knob(CGFloat side) {
    UIView *view = [[UIView alloc] initWithFrame:CGRectMake(0, 0, side, side)];
    view.backgroundColor = UIColor.whiteColor;
    view.layer.cornerRadius = side / 2;
    view.layer.shadowColor = UIColor.blackColor.CGColor;
    view.layer.shadowOpacity = 0.28;
    view.layer.shadowRadius = 5;
    view.layer.shadowOffset = CGSizeMake(0, 2);
    view.userInteractionEnabled = NO;
    return view;
}

static void spring(void (^change)(void)) {
    if (!SGMenuMotion()) {
        change();
        return;
    }
    [UIView animateWithDuration:0.45 delay:0 usingSpringWithDamping:0.74 initialSpringVelocity:0
                        options:UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionBeginFromCurrentState animations:change completion:nil];
}

#pragma mark - the band

@interface SGModBandCell : SGModPartsCell
@end

@implementation SGModBandCell {
    UIView *_area, *_track;
    CAGradientLayer *_ramp;
    UIView *_ends[2], *_marks[2];
    NSUInteger _end;
    CGFloat _start;
}

static char kBandRisesKey;

+ (CGFloat)controlHeight:(SGModRow *)row width:(CGFloat)width { return 46; }

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)identifier {
    if (!(self = [super initWithStyle:style reuseIdentifier:identifier])) return nil;
    _area = [UIView new];
    _track = [UIView new];
    _track.backgroundColor = SGFieldBackground();
    _track.layer.cornerRadius = 12;
    _track.layer.cornerCurve = kCACornerCurveContinuous;
    _track.clipsToBounds = YES;
    _ramp = [CAGradientLayer layer];
    _ramp.startPoint = CGPointMake(0, 0.5);
    _ramp.endPoint = CGPointMake(1, 0.5);
    _ramp.actions = @{@"locations": NSNull.null, @"bounds": NSNull.null, @"position": NSNull.null, @"colors": NSNull.null};
    [_track.layer addSublayer:_ramp];
    [_area addSubview:_track];
    for (int i = 0; i < 2; i++) {
        _marks[i] = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 3, 3)];
        _marks[i].layer.cornerRadius = 1.5;
        _marks[i].backgroundColor = SGInkAlpha(0.4);
        [_area addSubview:_marks[i]];
        _ends[i] = knob(24);
        _ends[i].bounds = CGRectMake(0, 0, 16, 36);
        _ends[i].layer.cornerRadius = 8;
        UIView *grip = [[UIView alloc] initWithFrame:CGRectMake(7, 11, 2, 14)];
        grip.backgroundColor = [UIColor colorWithWhite:0 alpha:0.28];
        grip.layer.cornerRadius = 1;
        [_ends[i] addSubview:grip];
        [_area addSubview:_ends[i]];
    }
    [self.contentView addSubview:_area];
    SGModDrag *drag = [[SGModDrag alloc] initWithTarget:self action:@selector(dragged:)];
    [_area addGestureRecognizer:drag];
    UITapGestureRecognizer *twice = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(home)];
    twice.numberOfTapsRequired = 2;
    [_area addGestureRecognizer:twice];
    return self;
}

- (UIView *)speaksFor { return _area; }

- (NSString *)readingText {
    return [NSString stringWithFormat:@"%@ – %@", SGRowNumberText(self.row.parts[0], self.numbers[0].doubleValue),
            SGRowNumberText(self.row.parts[1], self.numbers[1].doubleValue)];
}

- (double)low { return MIN(self.row.parts[0].minimum, self.row.parts[1].minimum); }
- (double)high { return MAX(self.row.parts[0].maximum, self.row.parts[1].maximum); }

- (CGFloat)xFor:(double)value {
    CGFloat room = _area.bounds.size.width - 16;
    return 8 + room * (CGFloat)((value - [self low]) / MAX(1e-9, [self high] - [self low]));
}

- (void)place {
    CGFloat width = _area.bounds.size.width;
    if (width < 50 || self.numbers.count < 2) return;
    CGFloat middle = _area.bounds.size.height / 2, from = [self xFor:self.numbers[0].doubleValue], to = [self xFor:self.numbers[1].doubleValue];
    _ends[0].center = CGPointMake(from, middle);
    _ends[1].center = CGPointMake(to, middle);
    BOOL rises = [objc_getAssociatedObject(self.row, &kBandRisesKey) boolValue];
    UIColor *full = SGPageTone(SGAccentMark()), *none = [full colorWithAlphaComponent:0.06];
    _ramp.colors = @[(id)(rises ? none : full).CGColor, (id)(rises ? none : full).CGColor, (id)(rises ? full : none).CGColor, (id)(rises ? full : none).CGColor];
    CGFloat a = from / width, b = MAX(a + 0.001, to / width);
    _ramp.locations = @[@0, @(a), @(MIN(1, b)), @1];
}

- (void)numbersChanged:(BOOL)animated {
    if (animated) spring(^{ [self place]; });
    else [self place];
}

- (void)layOutControl:(CGRect)frame {
    _area.frame = frame;
    _track.frame = CGRectMake(0, (frame.size.height - 28) / 2, frame.size.width, 28);
    _ramp.frame = _track.bounds;
    for (int i = 0; i < 2; i++) {
        NSNumber *standard = self.row.parts[(NSUInteger)i].standard;
        _marks[i].hidden = !standard;
        if (standard) _marks[i].center = CGPointMake([self xFor:standard.doubleValue], CGRectGetMaxY(_track.frame) + 6);
    }
    [self place];
}

- (void)dragged:(SGModDrag *)drag {
    if (drag.state == UIGestureRecognizerStateBegan) {
        CGFloat x = [drag locationInView:_area].x - [drag translationInView:_area].x;
        CGFloat first = fabs(x - _ends[0].center.x), second = fabs(x - _ends[1].center.x);
        // Ends lying on each other part the way the finger goes.
        _end = fabs(first - second) < 1 ? ([drag translationInView:_area].x > 0 ? 1 : 0) : first < second ? 0 : 1;
        _start = _ends[_end].center.x;
        self.held = YES;
        spring(^{ self->_ends[self->_end].transform = CGAffineTransformMakeScale(1.15, 1.15); });
    }
    if (drag.state == UIGestureRecognizerStateBegan || drag.state == UIGestureRecognizerStateChanged) {
        CGFloat x = _start + [drag translationInView:_area].x, room = MAX(1, _area.bounds.size.width - 16);
        double value = [self low] + ([self high] - [self low]) * (x - 8) / room, gap = MAX(self.row.parts[0].step, 1e-6);
        value = _end == 0 ? MIN(value, self.numbers[1].doubleValue - gap) : MAX(value, self.numbers[0].doubleValue + gap);
        [self setPart:_end to:value];
        return;
    }
    self.held = NO;
    spring(^{ self->_ends[self->_end].transform = CGAffineTransformIdentity; });
}

- (void)home { [self resetParts:[NSIndexSet indexSetWithIndexesInRange:NSMakeRange(0, 2)]]; }

@end

SGModRow *SGBandRow(NSString *title, NSString *subtitle, SGModRow *from, SGModRow *to, BOOL rises) {
    SGModRow *row = [SGModRow new];
    row.title = title;
    row.subtitle = subtitle;
    row.parts = @[from, to];
    row.searchTerms = @[from.title, to.title];
    row.cell = SGModBandCell.class;
    objc_setAssociatedObject(row, &kBandRisesKey, @(rises), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return row;
}

#pragma mark - the dials

// Three quarters of a ring, open at the foot, filled as far as its number is along its range.
@interface SGDialView : UIView
@property (nonatomic, strong) UILabel *figure, *caption;
@property (nonatomic) CGFloat share;
- (void)setShare:(CGFloat)share animated:(BOOL)animated;
@end

@implementation SGDialView {
    CAShapeLayer *_rest, *_fill;
    UIView *_dot;
}

static const CGFloat kDialRing = 6;

static CAShapeLayer *ringLayer(CGColorRef color) {
    CAShapeLayer *ring = [CAShapeLayer layer];
    ring.fillColor = nil;
    ring.strokeColor = color;
    ring.lineWidth = kDialRing;
    ring.lineCap = kCALineCapRound;
    return ring;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    _rest = ringLayer(SGInkLayer(0.14));
    _fill = ringLayer(SGPageTone(SGAccentMark()).CGColor);
    for (CAShapeLayer *layer in @[_rest, _fill]) {
        layer.actions = @{@"path": NSNull.null, @"bounds": NSNull.null, @"position": NSNull.null};
        [self.layer addSublayer:layer];
    }
    _dot = knob(12);
    [self addSubview:_dot];
    _figure = [UILabel new];
    _figure.textAlignment = NSTextAlignmentCenter;
    _figure.textColor = SGInk();
    _figure.adjustsFontSizeToFitWidth = YES;
    _figure.minimumScaleFactor = 0.6;
    _caption = [UILabel new];
    _caption.textAlignment = NSTextAlignmentCenter;
    _caption.textColor = SGGrey();
    _caption.adjustsFontSizeToFitWidth = YES;
    _caption.minimumScaleFactor = 0.75;
    [self addSubview:_figure];
    [self addSubview:_caption];
    return self;
}

- (CGFloat)side { return MIN(self.bounds.size.width, 78); }

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat side = [self side], x = (self.bounds.size.width - side) / 2;
    CGPoint middle = CGPointMake(self.bounds.size.width / 2, side / 2);
    CGFloat radius = (side - kDialRing) / 2 - 2;
    UIBezierPath *arc = [UIBezierPath bezierPathWithArcCenter:middle radius:radius startAngle:0.75 * M_PI endAngle:2.25 * M_PI clockwise:YES];
    _rest.path = _fill.path = arc.CGPath;
    _figure.frame = CGRectMake(x + 13, side / 2 - 12, side - 26, 24);
    _caption.frame = CGRectMake(0, side + 2, self.bounds.size.width, self.bounds.size.height - side - 2);
    [self placeDot];
}

- (void)placeDot {
    CGFloat side = [self side], radius = (side - kDialRing) / 2 - 2, angle = (0.75 + 1.5 * self.share) * M_PI;
    _dot.center = CGPointMake(self.bounds.size.width / 2 + cos(angle) * radius, side / 2 + sin(angle) * radius);
}

- (void)setShare:(CGFloat)share animated:(BOOL)animated {
    _share = share;
    [CATransaction begin];
    if (!animated || !SGMenuMotion()) [CATransaction setDisableActions:YES];
    else [CATransaction setAnimationDuration:0.35];
    _fill.strokeEnd = share;
    [CATransaction commit];
    if (animated && SGMenuMotion()) [UIView animateWithDuration:0.35 animations:^{ [self placeDot]; }];
    else [self placeDot];
}

- (void)setShare:(CGFloat)share { [self setShare:share animated:NO]; }

@end

@interface SGModDialsCell : SGModPartsCell
@end

@implementation SGModDialsCell {
    UIView *_shelf;
    NSMutableArray<SGDialView *> *_dials;
    NSUInteger _turned;
    double _startShare;
}

+ (CGFloat)captionHeight { return ceil(SGCappedFont(SGSubtitleFont(), 17).lineHeight) + 4; }
+ (CGFloat)controlHeight:(SGModRow *)row width:(CGFloat)width {
    return MIN(78, (width - 12 * ((CGFloat)row.parts.count - 1)) / MAX(1, (CGFloat)row.parts.count)) + [self captionHeight];
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)identifier {
    if (!(self = [super initWithStyle:style reuseIdentifier:identifier])) return nil;
    _dials = [NSMutableArray array];
    _shelf = [UIView new];
    [self.contentView addSubview:_shelf];
    SGModDrag *drag = [[SGModDrag alloc] initWithTarget:self action:@selector(dragged:)];
    [_shelf addGestureRecognizer:drag];
    UITapGestureRecognizer *twice = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(home:)];
    twice.numberOfTapsRequired = 2;
    [_shelf addGestureRecognizer:twice];
    return self;
}

- (UIView *)speaksFor { return _shelf; }

- (void)showRow:(SGModRow *)row {
    while (_dials.count > row.parts.count) {
        [_dials.lastObject removeFromSuperview];
        [_dials removeLastObject];
    }
    while (_dials.count < row.parts.count) {
        SGDialView *dial = [SGDialView new];
        dial.userInteractionEnabled = NO;
        [_dials addObject:dial];
        [_shelf addSubview:dial];
    }
    [row.parts enumerateObjectsUsingBlock:^(SGModRow *part, NSUInteger i, BOOL *stop) {
        SGDialView *dial = self->_dials[i];
        dial.caption.font = SGCappedFont(SGSubtitleFont(), 17);
        dial.caption.text = SGL(part.title);
        dial.figure.font = SGFigures([UIFont systemFontOfSize:16 weight:UIFontWeightSemibold]);
        [dial setNeedsLayout];
    }];
    [super showRow:row];
}

- (void)numbersChanged:(BOOL)animated {
    [_dials enumerateObjectsUsingBlock:^(SGDialView *dial, NSUInteger i, BOOL *stop) {
        if (i >= self.numbers.count) return;
        double value = self.numbers[i].doubleValue;
        [dial setShare:shareOf(self.row.parts[i], value) animated:animated];
        dial.figure.text = SGRowNumberText(self.row.parts[i], value);
    }];
}

- (void)layOutControl:(CGRect)frame {
    _shelf.frame = frame;
    CGFloat gap = 12, count = MAX(1, (CGFloat)_dials.count), each = (frame.size.width - gap * (count - 1)) / count;
    [_dials enumerateObjectsUsingBlock:^(SGDialView *dial, NSUInteger i, BOOL *stop) {
        dial.frame = CGRectMake((each + gap) * (CGFloat)i, 0, each, frame.size.height);
    }];
}

- (NSUInteger)dialAt:(CGFloat)x {
    CGFloat each = _shelf.bounds.size.width / MAX(1, (CGFloat)_dials.count);
    return (NSUInteger)MAX(0, MIN((CGFloat)_dials.count - 1, floor(x / each)));
}

- (void)dragged:(SGModDrag *)drag {
    if (drag.state == UIGestureRecognizerStateBegan) {
        _turned = [self dialAt:[drag locationInView:_shelf].x - [drag translationInView:_shelf].x];
        _startShare = shareOf(self.row.parts[_turned], self.numbers[_turned].doubleValue);
        self.held = YES;
        spring(^{ self->_dials[self->_turned].transform = CGAffineTransformMakeScale(1.08, 1.08); });
    }
    if (drag.state == UIGestureRecognizerStateBegan || drag.state == UIGestureRecognizerStateChanged) {
        SGModRow *part = self.row.parts[_turned];
        // Once across the page is the whole range; up helps too, as it turns the dial the same way.
        CGPoint moved = [drag translationInView:_shelf];
        double share = _startShare + (moved.x - moved.y * 0.5) / MAX(180, _shelf.bounds.size.width * 0.75);
        [self setPart:_turned to:part.minimum + (part.maximum - part.minimum) * MAX(0, MIN(1, share))];
        return;
    }
    self.held = NO;
    spring(^{ self->_dials[self->_turned].transform = CGAffineTransformIdentity; });
}

- (void)home:(UITapGestureRecognizer *)tap { [self resetParts:[NSIndexSet indexSetWithIndex:[self dialAt:[tap locationInView:_shelf].x]]]; }

@end

SGModRow *SGDialsRow(NSString *title, NSString *subtitle, NSArray<SGModRow *> *dials) {
    SGModRow *row = [SGModRow new];
    row.title = title;
    row.subtitle = subtitle;
    row.parts = dials;
    row.searchTerms = [dials valueForKey:@"title"];
    row.cell = SGModDialsCell.class;
    return row;
}

#pragma mark - the stepper

@interface SGModStepperCell : SGModPartsCell
@end

@implementation SGModStepperCell {
    UIView *_pill;
    UIButton *_less, *_more;
    UILabel *_count;
    NSTimer *_repeat;
    NSInteger _ticks;
}

+ (CGFloat)heightFor:(SGModRow *)row width:(CGFloat)width {
    SGModRow *number = row.parts.firstObject;
    CGFloat room = width - 2 * kSide - 136;
    CGFloat text = SGTextHeight(SGL(number.title), SGTitleFont(), room) + SGTextHeight(SGRowSubtitle(number), SGSubtitleFont(), room);
    return MAX(text, 38) + 2 * kTop;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)identifier {
    if (!(self = [super initWithStyle:style reuseIdentifier:identifier])) return nil;
    _pill = [UIView new];
    _pill.backgroundColor = SGFieldBackground();
    _pill.layer.cornerRadius = 19;
    _pill.layer.cornerCurve = kCACornerCurveContinuous;
    _less = [self button:@"minus"];
    _more = [self button:@"plus"];
    _count = [UILabel new];
    _count.textAlignment = NSTextAlignmentCenter;
    _count.textColor = SGInk();
    _count.adjustsFontSizeToFitWidth = YES;
    [_pill addSubview:_count];
    [self.contentView addSubview:_pill];
    return self;
}

- (UIButton *)button:(NSString *)symbol {
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    [button setImage:[UIImage systemImageNamed:symbol withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:15 weight:UIImageSymbolWeightSemibold]] forState:UIControlStateNormal];
    button.tintColor = SGInk();
    button.isAccessibilityElement = NO;
    [button addTarget:self action:@selector(down:) forControlEvents:UIControlEventTouchDown];
    [button addTarget:self action:@selector(up) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel];
    [_pill addSubview:button];
    return button;
}

- (UIView *)speaksFor { return _pill; }

- (void)showRow:(SGModRow *)row {
    [super showRow:row];
    SGModRow *number = row.parts.firstObject;
    self.name.text = SGL(number.title);
    self.note.text = SGRowSubtitle(number);
    self.note.hidden = !number.subtitle.length;
    self.reading.hidden = YES;
    _count.font = SGFigures([UIFont systemFontOfSize:17 weight:UIFontWeightSemibold]);
}

- (void)numbersChanged:(BOOL)animated {
    SGModRow *number = self.row.parts.firstObject;
    double value = self.numbers.firstObject.doubleValue;
    NSString *text = SGRowNumberText(number, value);
    if (self.window && SGMenuMotion() && _count.text && ![_count.text isEqualToString:text]) {
        CATransition *roll = [CATransition animation];
        roll.type = kCATransitionPush;
        roll.subtype = text.doubleValue >= _count.text.doubleValue ? kCATransitionFromTop : kCATransitionFromBottom;
        roll.duration = 0.18;
        [_count.layer addAnimation:roll forKey:@"roll"];
    }
    _count.text = text;
    _less.enabled = value > number.minimum;
    _more.enabled = value < number.maximum;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGSize size = self.contentView.bounds.size;
    CGFloat pill = 124;
    _pill.frame = CGRectMake(size.width - kSide - pill, (size.height - 38) / 2, pill, 38);
    _less.frame = CGRectMake(0, 0, 40, 38);
    _more.frame = CGRectMake(pill - 40, 0, 40, 38);
    _count.frame = CGRectMake(40, 0, pill - 80, 38);
    _count.clipsToBounds = YES;
    CGFloat room = size.width - 2 * kSide - pill - 12;
    self.name.numberOfLines = 0;
    CGFloat text = ceil([self.name sizeThatFits:CGSizeMake(room, CGFLOAT_MAX)].height);
    self.note.numberOfLines = 0;
    CGFloat note = self.note.hidden ? 0 : ceil([self.note sizeThatFits:CGSizeMake(room, CGFLOAT_MAX)].height);
    CGFloat y = MAX(4, (size.height - text - note) / 2);
    self.name.frame = CGRectMake(kSide, y, room, text);
    self.note.frame = CGRectMake(kSide, y + text, room, note);
}

- (void)layOutControl:(CGRect)frame {}

- (void)down:(UIButton *)button {
    self.held = YES;
    _ticks = 0;
    double way = button == _more ? 1 : -1;
    [self stepBy:way];
    [_repeat invalidate];
    __weak typeof(self) weakSelf = self;
    _repeat = [NSTimer scheduledTimerWithTimeInterval:0.09 repeats:YES block:^(NSTimer *timer) {
        SGModStepperCell *cell = weakSelf;
        if (!cell.window) {
            [timer invalidate];
            return;
        }
        if (++cell->_ticks > 4) [cell stepBy:way];
    }];
}

- (void)stepBy:(double)way {
    SGModRow *number = self.row.parts.firstObject;
    double before = self.numbers.firstObject.doubleValue;
    [self setPart:0 to:before + way * MAX(number.step, 1e-6)];
    if (self.numbers.firstObject.doubleValue != before) SGMenuTick();
}

- (void)up {
    self.held = NO;
    [_repeat invalidate];
    _repeat = nil;
}

@end

SGModRow *SGStepperRow(SGModRow *number) {
    SGModRow *row = [SGModRow new];
    row.title = number.title;
    row.subtitle = number.subtitle;
    row.parts = @[number];
    row.cell = SGModStepperCell.class;
    return row;
}

#pragma mark - the cards

@interface SGModCardsCell : SGModPartsCell
@end

@interface SGModCardSet : NSObject
@property (nonatomic, copy) NSArray<NSString *> *names;
@property (nonatomic) NSUInteger columns;
@property (nonatomic) CGFloat aspect;
@property (nonatomic, copy) UIView *(^picture)(NSUInteger index, CGSize size);
@property (nonatomic, copy) NSInteger (^get)(void);
@property (nonatomic, copy) void (^set)(NSInteger index);
@property (nonatomic, strong) NSArray<UIControl *> *cards;
@property (nonatomic) CGSize drawn;   // what the pictures were made for
@end
@implementation SGModCardSet
@end

static const CGFloat kCardGap = 12, kCardCaptionGap = 8, kCardLine = 14;

@interface SGModCard : UIControl
@property (nonatomic, strong) UIView *picture;
@property (nonatomic, strong) UILabel *caption;
@property (nonatomic, strong) UIView *ring;
@end

@implementation SGModCard

- (void)layoutSubviews {
    [super layoutSubviews];
    CGSize size = self.picture.bounds.size;
    self.picture.center = CGPointMake(size.width / 2, size.height / 2);
    self.ring.bounds = CGRectMake(0, 0, size.width + 7, size.height + 7);
    self.ring.center = self.picture.center;
    CGFloat y = size.height + kCardCaptionGap;
    self.caption.frame = CGRectMake(0, y, self.bounds.size.width, self.bounds.size.height - y);
}

- (void)setSelected:(BOOL)selected {
    BOOL changed = selected != self.selected;
    [super setSelected:selected];
    void (^look)(void) = ^{
        self.ring.alpha = selected ? 1 : 0;
        self.ring.transform = selected ? CGAffineTransformIdentity : CGAffineTransformMakeScale(0.94, 0.94);
        self.caption.textColor = selected ? SGInk() : SGGrey();
    };
    if (changed && self.window) spring(look);
    else look();
    self.accessibilityTraits = UIAccessibilityTraitButton | (selected ? UIAccessibilityTraitSelected : 0);
}

- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    spring(^{ self.transform = highlighted ? CGAffineTransformMakeScale(0.95, 0.95) : CGAffineTransformIdentity; });
}

@end

static char kCardSetKey;

@implementation SGModCardsCell {
    UIView *_grid;
    SGModCardSet *_shown;
}

+ (CGSize)pictureIn:(SGModCardSet *)set width:(CGFloat)width {
    CGFloat columns = MAX(1, (CGFloat)set.columns), each = floor((width - kCardGap * (columns - 1)) / columns);
    return CGSizeMake(each, round(each * set.aspect));
}

// A name of one word is shrunk rather than broken; names of two go on two lines when one is too short for any of them.
+ (CGFloat)captionHeight:(SGModCardSet *)set width:(CGFloat)width {
    UIFont *font = SGCappedFont(SGSubtitleFont(), 18);
    CGFloat line = ceil(font.lineHeight), height = line;
    for (NSString *name in set.names) {
        NSString *shown = SGL(name);
        if ([shown containsString:@" "] && SGTextHeight(shown, font, width) > line * 1.5) height = line * 2;
    }
    return height;
}

+ (CGFloat)controlHeight:(SGModRow *)row width:(CGFloat)width {
    SGModCardSet *set = objc_getAssociatedObject(row, &kCardSetKey);
    CGSize size = [self pictureIn:set width:width];
    NSUInteger lines = (set.names.count + set.columns - 1) / MAX(1, set.columns);
    CGFloat each = size.height + kCardCaptionGap + [self captionHeight:set width:size.width];
    return 4 + each * (CGFloat)lines + kCardLine * ((CGFloat)lines - 1);
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)identifier {
    if (!(self = [super initWithStyle:style reuseIdentifier:identifier])) return nil;
    _grid = [UIView new];
    [self.contentView addSubview:_grid];
    return self;
}

- (void)showRow:(SGModRow *)row {
    SGModCardSet *set = objc_getAssociatedObject(row, &kCardSetKey);
    if (_shown != set) {
        for (UIView *old in _grid.subviews.copy) [old removeFromSuperview];
        _shown = set;
    }
    for (UIControl *card in set.cards) [self adopt:card];
    [super showRow:row];
    [self mark];
}

- (void)adopt:(UIControl *)card {
    if (card.superview == _grid) return;
    [_grid addSubview:card];
    [card removeTarget:nil action:NULL forControlEvents:UIControlEventTouchUpInside];
    [card addTarget:self action:@selector(picked:) forControlEvents:UIControlEventTouchUpInside];
}

- (void)makeCards:(CGSize)size {
    for (UIView *old in _shown.cards) [old removeFromSuperview];
    NSMutableArray *cards = [NSMutableArray array];
    for (NSUInteger i = 0; i < _shown.names.count; i++) {
        SGModCard *card = [SGModCard new];
        CGFloat radius = MIN(18, size.width * 0.19);
        card.picture = _shown.picture(i, size);
        card.picture.bounds = (CGRect){CGPointZero, size};
        card.picture.userInteractionEnabled = NO;
        card.picture.clipsToBounds = YES;
        card.picture.layer.cornerRadius = radius;
        card.picture.layer.cornerCurve = kCACornerCurveContinuous;
        card.ring = [UIView new];
        card.ring.userInteractionEnabled = NO;
        card.ring.layer.cornerRadius = radius + 3.5;
        card.ring.layer.cornerCurve = kCACornerCurveContinuous;
        card.ring.layer.borderWidth = 2;
        card.ring.layer.borderColor = SGPageTone(SGAccentMark()).CGColor;
        NSString *name = SGL(_shown.names[i]);
        card.caption = [UILabel new];
        card.caption.textAlignment = NSTextAlignmentCenter;
        card.caption.numberOfLines = [name containsString:@" "] ? 2 : 1;
        card.caption.adjustsFontSizeToFitWidth = YES;
        card.caption.minimumScaleFactor = 0.8;
        card.caption.font = SGCappedFont(SGSubtitleFont(), 18);
        card.caption.text = name;
        for (UIView *view in @[card.picture, card.ring, card.caption]) [card addSubview:view];
        card.isAccessibilityElement = YES;
        card.accessibilityLabel = name;
        card.tag = (NSInteger)i;
        [cards addObject:card];
    }
    _shown.cards = cards;
    _shown.drawn = size;
    for (UIControl *card in cards) [self adopt:card];
    [self mark];
}

- (void)mark {
    NSInteger on = _shown.get ? _shown.get() : 0;
    for (UIControl *card in _shown.cards) card.selected = card.tag == on;
}

- (void)readRow { [self mark]; }

- (void)picked:(UIControl *)card {
    if (_shown.get && _shown.get() == card.tag) return;
    SGMenuTap();
    if (_shown.set) _shown.set(card.tag);
    [self mark];
    if (self.row.chosen) self.row.chosen(card.tag);
    SGModPageRefreshAround(self);
}

- (void)layOutControl:(CGRect)frame {
    if (!_shown || frame.size.width < 50) return;
    CGSize size = [SGModCardsCell pictureIn:_shown width:frame.size.width];
    if (!CGSizeEqualToSize(size, _shown.drawn)) [self makeCards:size];
    _grid.frame = frame;
    CGFloat each = size.height + kCardCaptionGap + [SGModCardsCell captionHeight:_shown width:size.width];
    // The cards fill the width, so the first and the last stand on the page's edges; whole points between them.
    CGFloat gap = _shown.columns > 1 ? (frame.size.width - size.width * (CGFloat)_shown.columns) / ((CGFloat)_shown.columns - 1) : 0;
    for (UIControl *card in _shown.cards) {
        NSUInteger column = (NSUInteger)card.tag % _shown.columns, line = (NSUInteger)card.tag / _shown.columns;
        card.bounds = CGRectMake(0, 0, size.width, each);
        card.center = CGPointMake((size.width + gap) * (CGFloat)column + size.width / 2, 4 + (each + kCardLine) * (CGFloat)line + each / 2);
    }
}

@end

SGModRow *SGCardsRow(NSString *title, NSString *subtitle, NSArray<NSString *> *names, NSUInteger columns, CGFloat aspect,
                     UIView *(^picture)(NSUInteger index, CGSize size), NSInteger (^get)(void), void (^set)(NSInteger index)) {
    SGModRow *row = [SGModRow new];
    row.title = title;
    row.subtitle = subtitle;
    row.searchTerms = names;
    row.cell = SGModCardsCell.class;
    SGModCardSet *cards = [SGModCardSet new];
    cards.names = names;
    cards.columns = MAX(1, columns);
    cards.aspect = aspect;
    cards.picture = picture;
    cards.get = get;
    cards.set = set;
    objc_setAssociatedObject(row, &kCardSetKey, cards, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return row;
}

#pragma mark - the colours

@interface SGModColorsCell : SGModPartsCell
@end

@interface SGModColorSet : NSObject
@property (nonatomic, copy) NSArray<NSNumber *> *colors;
@property (nonatomic, copy) NSArray<NSString *> *names;
@property (nonatomic, copy) NSInteger (^get)(void);
@property (nonatomic, copy) void (^set)(NSInteger rgb);
@end
@implementation SGModColorSet
@end

@interface SGModDot : UIControl
@property (nonatomic, strong) UIImageView *fill;
@property (nonatomic, strong) UIView *ring;
@end

@implementation SGModDot

- (void)layoutSubviews {
    [super layoutSubviews];
    CGPoint middle = CGPointMake(CGRectGetMidX(self.bounds), CGRectGetMidY(self.bounds));
    self.fill.center = self.ring.center = middle;
}

- (void)setSelected:(BOOL)selected {
    [super setSelected:selected];
    void (^look)(void) = ^{
        self.ring.alpha = selected ? 1 : 0;
        self.ring.transform = selected ? CGAffineTransformIdentity : CGAffineTransformMakeScale(0.8, 0.8);
    };
    if (self.window) spring(look);
    else look();
    self.accessibilityTraits = UIAccessibilityTraitButton | (selected ? UIAccessibilityTraitSelected : 0);
}

@end

static char kColorSetKey;
static const CGFloat kDot = 32;

// Drawn into an image, past the accent hooks on backgrounds (SGColorRGB).
static UIImage *dotImage(NSInteger rgb) {
    return [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(kDot, kDot)] imageWithActions:^(UIGraphicsImageRendererContext *context) {
        UIBezierPath *round = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(0, 0, kDot, kDot)];
        [round addClip];
        if (rgb >= 0) {
            [SGColorRGB(rgb) setFill];
            [round fill];
            return;
        }
        for (int i = 0; i < 48; i++) {
            UIBezierPath *slice = [UIBezierPath bezierPath];
            CGPoint middle = CGPointMake(kDot / 2, kDot / 2);
            [slice moveToPoint:middle];
            [slice addArcWithCenter:middle radius:kDot startAngle:i * M_PI / 24 endAngle:(i + 1.2) * M_PI / 24 clockwise:YES];
            [slice closePath];
            [[UIColor colorWithHue:i / 48.0 saturation:0.75 brightness:1 alpha:1] setFill];
            [slice fill];
        }
    }];
}

@implementation SGModColorsCell {
    UIView *_line;
    NSArray<SGModDot *> *_dots;
    SGModColorSet *_shown;
}

- (void)showRow:(SGModRow *)row {
    SGModColorSet *set = objc_getAssociatedObject(row, &kColorSetKey);
    if (!_line) {
        _line = [UIView new];
        [self.contentView addSubview:_line];
    }
    if (_shown != set) {
        for (UIView *old in _dots) [old removeFromSuperview];
        _shown = set;
        NSMutableArray *dots = [NSMutableArray array];
        for (NSUInteger i = 0; i <= set.colors.count; i++) {   // the last is any other colour
            SGModDot *dot = [SGModDot new];
            dot.tag = (NSInteger)i;
            dot.fill = [[UIImageView alloc] initWithFrame:CGRectMake(0, 0, kDot, kDot)];
            dot.fill.image = dotImage(i < set.colors.count ? set.colors[i].integerValue : -1);
            dot.ring = [[UIView alloc] initWithFrame:CGRectMake(0, 0, kDot + 8, kDot + 8)];
            dot.ring.userInteractionEnabled = NO;
            dot.ring.layer.cornerRadius = kDot / 2 + 4;
            dot.ring.layer.borderWidth = 2;
            dot.ring.layer.borderColor = SGInkLayer(0.9);
            [dot addSubview:dot.fill];
            [dot addSubview:dot.ring];
            dot.isAccessibilityElement = YES;
            dot.accessibilityLabel = SGL(i < set.names.count ? set.names[i] : @"Custom");
            [dot addTarget:self action:@selector(picked:) forControlEvents:UIControlEventTouchUpInside];
            [_line addSubview:dot];
            [dots addObject:dot];
        }
        _dots = dots;
    }
    [super showRow:row];
    [self mark];
}

- (NSInteger)index {
    NSInteger rgb = _shown.get();
    NSUInteger at = [_shown.colors indexOfObject:@(rgb)];
    return at == NSNotFound ? (NSInteger)_shown.colors.count : (NSInteger)at;
}

- (NSString *)readingText {
    NSInteger index = [self index];
    return index < (NSInteger)_shown.names.count ? SGL(_shown.names[(NSUInteger)index]) : [NSString stringWithFormat:@"#%06lX", (long)_shown.get()];
}

- (void)mark {
    NSInteger on = [self index];
    for (SGModDot *dot in _dots) if (dot.selected != (dot.tag == on) || !self.window) dot.selected = dot.tag == on;
    self.reading.text = [self readingText];
    [self setNeedsLayout];
}

- (void)readRow { [self mark]; }

- (void)picked:(SGModDot *)dot {
    SGMenuTap();
    SGModColorSet *set = _shown;
    if (dot.tag < (NSInteger)set.colors.count) {
        set.set(set.colors[(NSUInteger)dot.tag].integerValue);
        [self mark];
        return;
    }
    __weak typeof(self) weakSelf = self;
    SGPickColor(SGL(self.row.title), set.get(), ^(NSInteger rgb) {
        set.set(rgb);
        [weakSelf mark];
    });
}

- (void)layOutControl:(CGRect)frame {
    _line.frame = frame;
    CGFloat count = MAX(2, (CGFloat)_dots.count), step = (frame.size.width - kDot) / (count - 1);
    for (SGModDot *dot in _dots) {
        dot.bounds = CGRectMake(0, 0, MIN(step, 44), 44);
        dot.center = CGPointMake(kDot / 2 + step * (CGFloat)dot.tag, frame.size.height / 2);
    }
}

@end

SGModRow *SGColorsRow(NSString *title, NSArray<NSNumber *> *colors, NSArray<NSString *> *names, NSInteger (^get)(void), void (^set)(NSInteger rgb)) {
    SGModRow *row = [SGModRow new];
    row.title = title;
    row.searchTerms = [names arrayByAddingObject:@"Custom"];
    row.cell = SGModColorsCell.class;
    SGModColorSet *dots = [SGModColorSet new];
    dots.colors = colors;
    dots.names = names;
    dots.get = get;
    dots.set = set;
    objc_setAssociatedObject(row, &kColorSetKey, dots, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return row;
}

#pragma mark - before and after

@interface SGWipeView : UIView
@property (nonatomic, strong) UIImageView *before, *after;
@property (nonatomic, strong) UILabel *beforeName, *afterName;
@property (nonatomic, copy) UIImage *(^beforeImage)(void), *(^afterImage)(void);
@end

@implementation SGWipeView {
    UIView *_line, *_grip;
    CALayer *_cut;
    CGFloat _share, _start;
    BOOL _shownOnce;
}

static UILabel *tag(NSString *text) {
    UILabel *label = [UILabel new];
    label.text = [NSString stringWithFormat:@"  %@  ", SGL(text)];
    label.font = [UIFont systemFontOfSize:12 weight:UIFontWeightSemibold];
    label.textColor = UIColor.whiteColor;
    label.backgroundColor = [UIColor colorWithWhite:0 alpha:0.45];
    label.layer.cornerRadius = 11;
    label.clipsToBounds = YES;
    [label sizeToFit];
    return label;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    _share = 0.5;
    self.layer.cornerRadius = 22;
    self.layer.cornerCurve = kCACornerCurveContinuous;
    self.clipsToBounds = YES;
    self.backgroundColor = SGFieldBackground();
    _after = [UIImageView new];
    _before = [UIImageView new];
    for (UIImageView *view in @[_after, _before]) {
        view.contentMode = UIViewContentModeScaleAspectFill;
        view.clipsToBounds = YES;
        [self addSubview:view];
    }
    _cut = [CALayer layer];
    _cut.backgroundColor = UIColor.blackColor.CGColor;
    _cut.actions = @{@"bounds": NSNull.null, @"position": NSNull.null};
    _before.layer.mask = _cut;
    _line = [UIView new];
    _line.backgroundColor = UIColor.whiteColor;
    [self addSubview:_line];
    _grip = knob(34);
    UIImageView *arrows = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"arrow.left.and.right" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:13 weight:UIImageSymbolWeightBold]]];
    arrows.tintColor = UIColor.blackColor;
    arrows.contentMode = UIViewContentModeCenter;
    arrows.frame = _grip.bounds;
    [_grip addSubview:arrows];
    [self addSubview:_grip];
    SGModDrag *drag = [[SGModDrag alloc] initWithTarget:self action:@selector(dragged:)];
    [self addGestureRecognizer:drag];
    return self;
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (!self.window) return;
    self.before.image = self.beforeImage ? self.beforeImage() : nil;
    self.after.image = self.afterImage ? self.afterImage() : nil;
    if (_shownOnce || !SGMenuMotion()) return;
    _shownOnce = YES;
    // It parts the two once by itself, so it is seen to be something to drag.
    _share = 0.9;
    [self place];
    [UIView animateWithDuration:1.1 delay:0.35 usingSpringWithDamping:0.75 initialSpringVelocity:0 options:UIViewAnimationOptionAllowUserInteraction animations:^{
        self->_share = 0.5;
        [self place];
    } completion:nil];
}

- (void)place {
    CGFloat width = self.bounds.size.width, height = self.bounds.size.height, x = width * _share;
    _cut.frame = CGRectMake(0, 0, x, height);
    _line.frame = CGRectMake(x - 1, 0, 2, height);
    _grip.center = CGPointMake(x, height / 2);
    _beforeName.alpha = x > _beforeName.bounds.size.width + 30 ? 1 : 0;
    _afterName.alpha = width - x > _afterName.bounds.size.width + 30 ? 1 : 0;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    _before.frame = _after.frame = self.bounds;
    CGFloat foot = self.bounds.size.height - 34;
    _beforeName.frame = CGRectMake(12, foot, _beforeName.bounds.size.width, 22);
    _afterName.frame = CGRectMake(self.bounds.size.width - 12 - _afterName.bounds.size.width, foot, _afterName.bounds.size.width, 22);
    [self place];
}

- (void)dragged:(SGModDrag *)drag {
    if (drag.state == UIGestureRecognizerStateBegan) _start = _share;
    _share = MAX(0, MIN(1, _start + [drag translationInView:self].x / MAX(1, self.bounds.size.width)));
    [self place];
}

@end

SGModRow *SGWipeRow(CGFloat height, NSString *beforeName, NSString *afterName, UIImage *(^before)(void), UIImage *(^after)(void)) {
    return SGViewRow(height, ^UIView *{
        SGWipeView *view = [SGWipeView new];
        view.beforeImage = before;
        view.afterImage = after;
        view.beforeName = tag(beforeName);
        view.afterName = tag(afterName);
        [view addSubview:view.beforeName];
        [view addSubview:view.afterName];
        view.isAccessibilityElement = YES;
        view.accessibilityLabel = [NSString stringWithFormat:@"%@, %@", SGL(beforeName), SGL(afterName)];
        return view;
    });
}
