// The redesign's Player pages in Mod Settings (App/Pages.m says what else is on the first of them).
//
// Both keep a card of the player as the now playing track shows on it under the bar: the background chosen edge to edge,
// and over its foot the cover, the title and the artist (gliding when too long) and how far the track has played. The
// progress is where the track was when the page appeared. With no track, the card shows the last one played
// (Shared/Player/SGLastTrack.h), its cover fetched and its Canvas looked up as the playing one's would be, and with none
// ever played, Not Playing over a gradient of the accent.
//
// The background is the player's own: a field of the same kind (Still, Colors, Fluid), for Animated
// the clip the player is playing (SGRPlayerMotionPreview) in place of the field, or, while the player has
// none, the playing track's clip looked up for the card while it is on screen, Fluid until it comes in and
// for a track with none, as in the player; the clip crosses over the field as it arrives, its poster first
// while its video decodes. And for Visualizer the hills over Fluid held still (SGRPlayerVisualiserPreview),
// moving with the song. It moves under the field's own conditions (in a window, Spotify in front, Reduce
// Motion and Low Power Mode off).
//
// The second page picks the background from small pictures, and shows the rows of the one chosen alone: Animated's
// downloads, the photo, Fill's own, which the caller brings, and Fluid's five sliders with their Reset, which the card and
// the player follow as they move (SGRFluid.h).
//
// Threading: main thread only.
#import "Core/SGCore.h"
#import "Settings/SGModControls.h"
#import "Settings/SGModPage.h"
#import "Settings/SGPageStyle.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Redesigned/Kit/SGRFluid.h"
#import "Redesigned/NowPlayingBar/NowPlayingBar.h"
#import "Shared/AnimatedArtwork/AnimatedArtwork.h"
#import "Shared/Player/SGLastTrack.h"
#import "Shared/Player/SpeedPitch.h"
#import "Player.h"

static const CGFloat kCardRadius = 24;
static const CGFloat kCardPadding = 16, kCoverSide = 64;

@interface SGRPlayerShowcase : UIView <SGPlayerStateObserver>
- (void)reloadTrack;
- (void)reloadBackgroundAnimated:(BOOL)animated;
@end

@implementation SGRPlayerShowcase {
    SGRArtworkField *_field;
    UIView *_motion, *_visualiser;
    UIImageView *_cover;
    SGMarqueeLabel *_title, *_artist;
    UIView *_progress, *_progressFill;
    CGFloat _position;
    NSString *_artworkOf;   // the last track whose cover the card asked for
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    self.clipsToBounds = YES;
    self.layer.cornerRadius = kCardRadius;
    self.layer.cornerCurve = kCACornerCurveContinuous;
    self.backgroundColor = SGRNeutralField();
    self.userInteractionEnabled = NO;
    self.isAccessibilityElement = YES;
    self.accessibilityTraits = UIAccessibilityTraitImage;
    self.accessibilityLabel = @"Player preview";

    _field = [[SGRArtworkField alloc] initWithFrame:frame];
    _field.showsBackdrop = YES;
    [self addSubview:_field];

    _cover = [UIImageView new];
    _cover.contentMode = UIViewContentModeScaleAspectFill;
    _cover.clipsToBounds = YES;
    _cover.layer.cornerRadius = 8;
    _cover.layer.cornerCurve = kCACornerCurveContinuous;
    _cover.tintColor = SGRTertiary();
    _cover.backgroundColor = SGRSolidGlassFill();
    _cover.preferredSymbolConfiguration = [UIImageSymbolConfiguration configurationWithPointSize:22 weight:UIImageSymbolWeightRegular];
    [self addSubview:_cover];

    // The card reads as one image; the words glide as the player's own do.
    _title = [SGMarqueeLabel new];
    _title.textColor = SGRPrimary();
    _title.font = [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold];
    _title.isAccessibilityElement = NO;
    [self addSubview:_title];
    _artist = [SGMarqueeLabel new];
    _artist.textColor = SGRSecondary();
    _artist.font = [UIFont systemFontOfSize:15];
    _artist.isAccessibilityElement = NO;
    [self addSubview:_artist];

    // The player's slider as it is drawn at rest: a track, and in it a fill up to where the song is.
    _progress = [UIView new];
    _progress.backgroundColor = [UIColor colorWithWhite:1 alpha:0.2];
    _progress.clipsToBounds = YES;
    _progressFill = [UIView new];
    _progressFill.backgroundColor = SGRPrimary();
    [_progress addSubview:_progressFill];
    [self addSubview:_progress];

    SGAddPlayerStateObserver(self);
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(artworkChanged) name:SGRNowPlayingArtworkDidChangeNotification object:nil];
    [self reloadTrack];
    [self reloadBackgroundAnimated:NO];
    return self;
}

- (void)dealloc {
    [NSNotificationCenter.defaultCenter removeObserver:self];
}

- (void)playerStateDidChange:(SPTPlayerState *)state {
    [self reloadTrack];
}

- (void)artworkChanged {
    NSString *identity = nil;
    UIImage *image = SGRNowPlayingArtwork(NULL, &identity);
    if (image) [self showArtwork:image identity:identity];
}

- (void)showArtwork:(UIImage *)image identity:(NSString *)identity {
    static UIImage *placeholder;
    static UIColor *tint;
    if (!image && (!placeholder || ![tint isEqual:SGGreen()])) {
        tint = SGGreen();
        placeholder = SGPlaceholderArtwork(tint);
    }
    _cover.image = image ?: placeholder;
    _cover.contentMode = UIViewContentModeScaleAspectFill;
    [_field setArtwork:_cover.image identity:image ? identity : @"placeholder" animated:self.window != nil];
}

- (void)reloadTrack {
    SPTPlayerState *state = SGPlayerState();
    SGShownTrack *shown = SGShownTrackNow();
    _title.text = shown.title ?: @"Not Playing";
    _artist.text = shown.artist ?: @"";
    _position = shown.current && state.duration > 0 ? MIN(1, MAX(0, state.position / state.duration)) : 0;
    // The clip covers the field, and the hills move over it, which then holds still, as in the player.
    _field.motionHeld = state.isPaused || _motion != nil || _visualiser != nil;
    if (shown.current && SGRNowPlayingArtwork(NULL, NULL)) {
        [self artworkChanged];
    } else if (!shown.current && shown.artworkURL) {
        // The last track's cover, the placeholder until it comes.
        NSString *uri = shown.uri;
        if (![_artworkOf isEqualToString:uri]) [self showArtwork:nil identity:nil];
        _artworkOf = uri;
        __weak SGRPlayerShowcase *weakSelf = self;
        SGShownTrackArtwork(shown, ^(UIImage *image) {
            SGRPlayerShowcase *showcase = weakSelf;
            SGShownTrack *now = SGShownTrackNow();
            if (image && !now.current && [now.uri isEqualToString:uri]) [showcase showArtwork:image identity:[@"last:" stringByAppendingString:uri]];
        });
    } else {
        // Nothing ever played, or the playing track's cover still coming.
        _artworkOf = nil;
        [self showArtwork:nil identity:nil];
    }
    [self setNeedsLayout];
}

// The card on screen with Animated and no clip in it: one is looked up, and shown once it is in.
- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (self.window && !_motion && SGRPlayerBackground() == SGRPlayerBackgroundAnimated) [self reloadBackgroundAnimated:NO];
}

// The background chosen, read again; a new one crosses over when animated. The clip is the one playing, or
// looked up, when this is called: a track changed while the page shows keeps the last one until the page
// appears again. A clip is looked up only while the card is in a window.
- (void)reloadBackgroundAnimated:(BOOL)animated {
    SGRPlayerBackgroundKind kind = SGRPlayerBackground();
    __weak SGRPlayerShowcase *weakSelf = self;
    void (^arrived)(void) = !self.window ? nil : ^{
        SGRPlayerShowcase *showcase = weakSelf;
        if (showcase.window && !showcase->_motion && SGRPlayerBackground() == SGRPlayerBackgroundAnimated) [showcase reloadBackgroundAnimated:YES];
    };
    void (^apply)(void) = ^{
        SGRPlayerFieldSetBackground(self->_field, kind);
        [self->_motion removeFromSuperview];
        self->_motion = kind == SGRPlayerBackgroundAnimated ? SGRPlayerMotionPreview(arrived) : nil;
        if (self->_motion) [self insertSubview:self->_motion aboveSubview:self->_field];
        [self->_visualiser removeFromSuperview];
        self->_visualiser = kind == SGRPlayerBackgroundVisualiser ? SGRPlayerVisualiserPreview() : nil;
        if (self->_visualiser) [self insertSubview:self->_visualiser aboveSubview:self->_field];
        self->_field.motionHeld = SGPlayerState().isPaused || self->_motion != nil || self->_visualiser != nil;
    };
    self.accessibilityValue = [NSString stringWithFormat:SGL(@"%@ background"), SGL(SGRPlayerBackgroundNames()[(NSUInteger)kind])];
    if (animated && self.window) {
        // A crossfade, which Reduce Motion keeps: nothing moves.
        [UIView transitionWithView:self duration:SGRCrossfade options:UIViewAnimationOptionTransitionCrossDissolve | UIViewAnimationOptionAllowAnimatedContent
                        animations:apply completion:nil];
    } else {
        apply();
    }
    [self setNeedsLayout];
}

// The clip runs from the card's top at its width, as in the player, and its blur comes in from the
// seam under the controls, which on a card this short is over its foot, under the words.
- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect bounds = self.bounds;
    CGFloat w = bounds.size.width, h = bounds.size.height;
    _field.frame = bounds;
    _field.backdropHeight = h;
    _motion.frame = bounds;
    _visualiser.frame = bounds;

    _cover.frame = CGRectMake(kCardPadding, h - kCardPadding - kCoverSide, kCoverSide, kCoverSide);
    CGFloat x = CGRectGetMaxX(_cover.frame) + 12, width = w - kCardPadding - x;
    CGFloat line = 4, titleHeight = ceil(_title.font.lineHeight), artistHeight = ceil(_artist.font.lineHeight);
    CGFloat bottom = CGRectGetMaxY(_cover.frame);
    _progress.frame = CGRectMake(x, bottom - line - 2, width, line);
    _progress.layer.cornerRadius = line / 2;
    _progressFill.frame = CGRectMake(0, 0, round(width * _position), line);
    CGFloat textBottom = CGRectGetMinY(_progress.frame) - 10;
    _artist.frame = CGRectMake(x, textBottom - artistHeight, width, artistHeight);
    _title.frame = CGRectMake(x, CGRectGetMinY(_artist.frame) - titleHeight, width, titleHeight);
}

@end

#pragma mark - the pages

// The card on the page's edges, with a little of the page's ground under it.
@interface SGRPlayerStage : UIView
@property (nonatomic, strong, readonly) SGRPlayerShowcase *showcase;
@end

@implementation SGRPlayerStage

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.backgroundColor = SGPageBackground();
    _showcase = [[SGRPlayerShowcase alloc] initWithFrame:CGRectMake(0, 0, 320, 170)];
    [self addSubview:_showcase];
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    _showcase.frame = CGRectMake(SGPageEdge, 0, self.bounds.size.width - 2 * SGPageEdge, self.bounds.size.height - 10);
}

@end

@interface SGRPlayerPage : SGModPage
@property (nonatomic, strong, readonly) SGRPlayerShowcase *showcase;
@end

@implementation SGRPlayerPage

- (void)viewDidLoad {
    SGRPlayerStage *stage = [[SGRPlayerStage alloc] initWithFrame:CGRectMake(0, 0, 390, 186)];
    _showcase = stage.showcase;
    self.pinnedLeast = 130;
    self.pagePinned = stage;
    [super viewDidLoad];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    // The player's ⋯ menu can switch Animated and Fluid while the page is away, and the background's page does.
    [self.showcase reloadTrack];
    [self.showcase reloadBackgroundAnimated:NO];
}

@end

static UIColor *tone(CGFloat hue, CGFloat saturation, CGFloat brightness) { return [UIColor colorWithHue:hue saturation:saturation brightness:brightness alpha:1]; }

static CAGradientLayer *wash(CGRect frame, NSArray<UIColor *> *colors) {
    CAGradientLayer *layer = [CAGradientLayer layer];
    layer.frame = frame;
    NSMutableArray *each = [NSMutableArray array];
    for (UIColor *color in colors) [each addObject:(id)color.CGColor];
    layer.colors = each;
    return layer;
}

static CAGradientLayer *blob(CGPoint center, CGFloat side, UIColor *color) {
    CAGradientLayer *layer = wash(CGRectMake(center.x - side / 2, center.y - side / 2, side, side), @[color, [color colorWithAlphaComponent:0]]);
    layer.type = kCAGradientLayerRadial;
    layer.startPoint = CGPointMake(0.5, 0.5);
    layer.endPoint = CGPointMake(1, 1);
    return layer;
}

static void drift(CALayer *layer, CGFloat x, CGFloat y, double period) {
    if (!SGMenuMotion()) return;
    CABasicAnimation *move = [CABasicAnimation animationWithKeyPath:@"transform.translation"];
    move.fromValue = [NSValue valueWithCGSize:CGSizeMake(-x, -y)];
    move.toValue = [NSValue valueWithCGSize:CGSizeMake(x, y)];
    move.duration = period / 2;
    move.autoreverses = YES;
    move.repeatCount = HUGE_VALF;
    move.removedOnCompletion = NO;
    move.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
    [layer addAnimation:move forKey:@"drift"];
}

// Each background in small, all of one cover's colours.
static UIView *backgroundPicture(SGRPlayerBackgroundKind kind, CGSize size) {
    UIView *view = [[UIView alloc] initWithFrame:(CGRect){CGPointZero, size}];
    view.backgroundColor = UIColor.blackColor;
    CGRect all = view.bounds;
    CGFloat w = size.width, h = size.height;
    UIColor *plum = tone(0.82, 0.62, 0.42), *coral = tone(0.01, 0.58, 0.90), *sand = tone(0.09, 0.45, 0.98), *night = tone(0.68, 0.55, 0.28);
    void (^symbol)(NSString *) = ^(NSString *name) {
        UIImageView *glyph = SGSymbolView(name, w * 0.26, UIImageSymbolWeightSemibold, w * 0.5);
        glyph.tintColor = [UIColor colorWithWhite:1 alpha:0.95];
        glyph.center = CGPointMake(w / 2, h / 2);
        [view addSubview:glyph];
    };
    switch (kind) {
        case SGRPlayerBackgroundBlack: break;
        case SGRPlayerBackgroundPhoto:
            [view.layer addSublayer:wash(all, @[tone(0.58, 0.35, 0.80), tone(0.55, 0.30, 0.55), tone(0.38, 0.35, 0.30)])];
            symbol(@"photo");
            break;
        case SGRPlayerBackgroundAnimated:
            [view.layer addSublayer:wash(all, @[coral, plum])];
            symbol(@"play.fill");
            break;
        case SGRPlayerBackgroundVisualiser: {
            [view.layer addSublayer:wash(all, @[night, plum])];
            for (int i = 0; i < 2; i++) {
                CAShapeLayer *hill = [CAShapeLayer layer];
                UIBezierPath *path = [UIBezierPath bezierPath];
                CGFloat foot = h * (0.62 + 0.16 * i), high = h * (i ? 0.16 : 0.26);
                [path moveToPoint:CGPointMake(-w, h)];
                [path addLineToPoint:CGPointMake(-w, foot)];
                for (int k = -2; k < 4; k++) {
                    CGFloat x = w / 2 * k;
                    [path addCurveToPoint:CGPointMake(x + w / 2, foot) controlPoint1:CGPointMake(x + w * 0.16, foot - (k % 2 ? 0.5 : 1.4) * high) controlPoint2:CGPointMake(x + w * 0.34, foot - (k % 2 ? 0.5 : 1.4) * high)];
                }
                [path addLineToPoint:CGPointMake(w * 2, h)];
                [path closePath];
                hill.path = path.CGPath;
                hill.fillColor = [(i ? sand : coral) colorWithAlphaComponent:0.75].CGColor;
                [view.layer addSublayer:hill];
                drift(hill, w * 0.12 * (i ? -1 : 1), 0, 4 + i);
            }
            break;
        }
        case SGRPlayerBackgroundFill: {
            CAGradientLayer *cover = wash(CGRectMake(0, 0, w, h * 0.68), @[sand, coral]);
            cover.startPoint = CGPointZero;
            cover.endPoint = CGPointMake(1, 1);
            view.backgroundColor = plum;
            [view.layer addSublayer:cover];
            CALayer *disc = [CALayer layer];
            disc.frame = CGRectMake(w * 0.32, h * 0.16, w * 0.36, w * 0.36);
            disc.cornerRadius = w * 0.18;
            disc.backgroundColor = tone(0.06, 0.2, 1).CGColor;
            [view.layer addSublayer:disc];
            [view.layer addSublayer:wash(CGRectMake(0, h * 0.34, w, h * 0.35), @[[plum colorWithAlphaComponent:0], plum])];
            break;
        }
        default: {
            // The cover's colours, the blurred cover held still, or the same turning.
            view.backgroundColor = plum;
            CALayer *a = blob(CGPointMake(w * 0.2, h * 0.25), w * 1.3, coral), *b = blob(CGPointMake(w * 0.9, h * 0.8), w * 1.2, kind == SGRPlayerBackgroundFluid ? sand : night);
            [view.layer addSublayer:a];
            [view.layer addSublayer:b];
            if (kind == SGRPlayerBackgroundStill) break;
            drift(a, w * 0.22, h * 0.10, kind == SGRPlayerBackgroundFluid ? 4 : 8);
            drift(b, -w * 0.20, -h * 0.16, kind == SGRPlayerBackgroundFluid ? 5 : 9);
        }
    }
    return view;
}

static SGModRow *fluidSlider(NSString *title, SGRFluidSetting setting, NSString *unit) {
    SGRFluidLimits l = SGRFluidLimitsOf(setting);
    return SGSliderRow(title, nil, l.least, l.most, l.step, ^double { return SGRFluidValue(setting); },
                       ^(double value) { SGRSetFluidValue(setting, lround(value)); },
                       ^NSString *(double value) { return [NSString stringWithFormat:@"%.0f%@", value, unit]; });
}

SGModRow *SGRLyricsHideRow(void) {
    SGModRow *row = SGChoiceRow(@"Hide the controls", @"A few seconds after the last touch, the lyrics take the room",
                                SGRKeyLyricsAutoHide, @[@"Off", @"Everything", @"Keep the title"], SGRLyricsHideMode());
    row.choiceNotes = @[@"The controls stay", @"The lyrics take the whole player", @"The cover, the title and the top row stay; in landscape, the title"];
    return row;
}

UIViewController *SGRPlayerBackgroundPage(SGModSection *fill) {
    __block __weak SGRPlayerPage *weakPage;
    SGModRow *kinds = SGCardsRow(nil, nil, SGRPlayerBackgroundNames(), 4, 1.0, ^UIView *(NSUInteger index, CGSize size) {
        return backgroundPicture((SGRPlayerBackgroundKind)index, size);
    }, ^NSInteger { return SGRPlayerBackground(); }, ^(NSInteger index) {
        SGSetInt(SGRKeyPlayerBackground, index);
        SGRPlayerBackgroundChanged();
        [weakPage.showcase reloadBackgroundAnimated:YES];
    });
    kinds.title = nil;
    kinds.searchAliases = SGRPlayerBackgroundNames();

    SGModRow *downloads = SGMotionDownloadsRow();
    downloads.searchChildren = NO;   // found under the lock screen's
    downloads.visible = ^BOOL { return SGRPlayerBackground() == SGRPlayerBackgroundAnimated; };
    SGModRow *reset = SGActionRow(@"Reset", nil, ^{
        SGRResetFluidSettings();
        [weakPage.tableView reloadData];   // the sliders at once, rather than at the page's next tick
    });
    reset.color = SGRed();
    NSArray<SGModRow *> *fluid = @[
        fluidSlider(@"Speed", SGRFluidSpeed, @"%"), fluidSlider(@"Warp", SGRFluidWarp, @"%"), fluidSlider(@"Blur", SGRFluidBlur, @""),
        fluidSlider(@"Saturation", SGRFluidSaturation, @"%"), fluidSlider(@"Brightness", SGRFluidBrightness, @"%"), reset,
    ];
    for (SGModRow *row in fluid) row.visible = ^BOOL { return SGRPlayerBackground() == SGRPlayerBackgroundFluid; };
    SGModRow *choosePhoto = SGActionRow(@"Choose photo", @"Shown behind the whole player", ^{
        SGRPlayerPickPhoto(^{ [weakPage.showcase reloadBackgroundAnimated:YES]; });
    });
    choosePhoto.visible = ^BOOL { return SGRPlayerBackground() == SGRPlayerBackgroundPhoto; };

    NSMutableArray<SGModSection *> *sections = [NSMutableArray arrayWithObjects:SGSection(nil, @[kinds]), SGSection(nil, @[choosePhoto, downloads]), nil];
    if (fill) [sections addObject:fill];
    [sections addObject:SGNotedSection(nil, fluid, @"Brightness above 100% can make white text harder to read.")];
    SGRPlayerPage *page = [[SGRPlayerPage alloc] initWithTitle:@"Background" intro:nil sections:sections footer:nil];
    weakPage = page;
    return page;
}

UIViewController *SGRPlayerSettingsPage(NSArray *sections) {
    SGRPlayerPage *page = [[SGRPlayerPage alloc] initWithTitle:@"Player" intro:nil sections:sections footer:nil];
    page.tiles = YES;
    return page;
}
