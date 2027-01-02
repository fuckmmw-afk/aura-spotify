// Original Aura contributions © 2026 fuckmmw. See /NOTICE for the GPL v3 §7(b) attribution term.
#import "AUSettings.h"
#import "Aura/Core/AULite.h"
#import "Aura/Core/AUCore.h"
#import "Aura/Core/AUModelManager.h"
#import "Aura/Core/AUTune.h"
#import "Aura/Core/AUHost.h"
#import "Aura/Features/AUPipeline.h"
#import "Aura/UI/AULockScreen.h"
#import "Aura/UI/AUPlayerFill.h"
#import "Aura/UI/AUSceneDemo.h"
#import "Aura/UI/AUTuningPage.h"
#import "Aura/UI/AULyricPages.h"
#import "Aura/UI/AUTypeLyrics.h"
#import "Core/SGCore.h"
#import "Redesigned/Player/Player.h"
#import "Settings/SGModControls.h"
#import "Settings/SGPageStyle.h"
#import "Shared/AnimatedArtwork/AnimatedArtwork.h"
#import "Shared/Lyrics/Lyrics.h"

#define ADD(array, row) do { id _r = (row); if (_r) [(array) addObject:_r]; } while (0)

static SGModRow *live(SGModRow *row) {
    row.changed = ^(BOOL on) { AUSettingsChanged(); };
    return row;
}

static SGModRow *when(BOOL (^visible)(void), SGModRow *row) {
    row.visible = visible;
    return row;
}

static SGModRow *linkTo(NSString *title, NSString *subtitle, NSString *symbol, UIViewController *(^page)(void)) {
    SGModRow *row = AURowSymbol(AURowPage(title, page), symbol);
    row.subtitle = subtitle;
    row.searchChildren = NO;   // the page has a row of its own in the menu, which search reads it from
    return row;
}

// A page under a view that stays on the screen while its rows scroll.
static UIViewController *demoPage(NSString *title, UIView *demo, CGFloat least, NSArray *sections) {
    SGModPage *page = [[SGModPage alloc] initWithTitle:title intro:nil sections:sections footer:nil];
    page.pinnedLeast = least;
    page.pagePinned = demo;
    return page;
}

NSArray<SGModRow *> *AUWarningRows(void) {
    NSMutableArray *notes = [NSMutableArray array];
    if (AUHostOldAuraLoaded()) {
        SGModRow *warning = AURowAction(@"Удали старый твик Aura", @"Он подписан вместе с этим. Встроенные эффекты выключены, чтобы не рисовать всё дважды", ^{});
        warning.color = UIColor.systemOrangeColor;
        ADD(notes, AURowSymbol(warning, @"exclamationmark.triangle"));
    }
    return notes;
}

#pragma mark - pictures for the cards

static CALayer *tile(UIImage *image, CGFloat side, CGPoint center) {
    CALayer *layer = [CALayer layer];
    layer.bounds = CGRectMake(0, 0, side, side);
    layer.position = center;
    layer.cornerRadius = side * 0.12;
    layer.cornerCurve = kCACornerCurveContinuous;
    layer.masksToBounds = YES;
    layer.contentsGravity = kCAGravityResizeAspectFill;
    layer.contents = (__bridge id)image.CGImage;
    return layer;
}

static void sway(CALayer *layer, NSString *path, double far, double period) {
    if (!SGMenuMotion()) return;
    CABasicAnimation *move = [CABasicAnimation animationWithKeyPath:path];
    move.fromValue = @(-far);
    move.toValue = @(far);
    move.duration = period / 2;
    move.autoreverses = YES;
    move.repeatCount = HUGE_VALF;
    move.removedOnCompletion = NO;
    move.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
    [layer addAnimation:move forKey:path];
}

static UIView *ground(CGSize size) {
    UIView *view = [[UIView alloc] initWithFrame:(CGRect){CGPointZero, size}];
    view.backgroundColor = SGFieldBackground();
    return view;
}

// How a scene is put together: one sheet bent by its depth, the subject off the ground, the cover whole.
static UIView *buildPicture(NSUInteger index, CGSize size) {
    UIView *view = ground(size);
    CGPoint middle = CGPointMake(size.width / 2, size.height / 2);
    CGFloat side = MIN(size.width, size.height) * 0.66;
    UIImage *cover = AUSampleCover(200);
    if (index == 2) {
        CALayer *whole = tile(cover, side, middle);
        [view.layer addSublayer:whole];
        sway(whole, @"transform.translation.x", 5, 3.2);
        return view;
    }
    CATransform3D turned = CATransform3DIdentity;
    turned.m34 = -1 / 260.0;
    CALayer *room = [CALayer layer];
    room.frame = view.bounds;
    room.sublayerTransform = turned;
    [view.layer addSublayer:room];
    CALayer *back = tile(cover, side, middle);
    [room addSublayer:back];
    sway(back, @"transform.rotation.y", 0.34, 3.2);
    if (index == 0) {
        // The sheet's mesh, with the hill the subject makes in it.
        CAShapeLayer *mesh = [CAShapeLayer layer];
        UIBezierPath *path = [UIBezierPath bezierPath];
        for (int line = 1; line < 6; line++) {
            CGFloat at = side * line / 6, hill = side * 0.10 * (1 - abs(line - 3) / 3.0);
            [path moveToPoint:CGPointMake(0, at)];
            [path addCurveToPoint:CGPointMake(side, at) controlPoint1:CGPointMake(side * 0.35, at - hill * 2) controlPoint2:CGPointMake(side * 0.65, at - hill * 2)];
            [path moveToPoint:CGPointMake(at, 0)];
            [path addLineToPoint:CGPointMake(at, side)];
        }
        mesh.path = path.CGPath;
        mesh.fillColor = nil;
        mesh.strokeColor = [UIColor colorWithWhite:1 alpha:0.6].CGColor;
        mesh.lineWidth = 0.75;
        mesh.frame = back.bounds;
        [back addSublayer:mesh];
        return view;
    }
    for (int i = 0; i < 2; i++) {
        CALayer *object = [CALayer layer];
        CGFloat own = side * (i ? 0.30 : 0.44);
        object.bounds = CGRectMake(0, 0, own, own);
        object.position = CGPointMake(middle.x + (i ? side * 0.26 : -side * 0.10), middle.y + (i ? -side * 0.20 : side * 0.14));
        object.cornerRadius = own / 2;
        object.backgroundColor = (i ? [UIColor colorWithRed:1 green:0.80 blue:0.53 alpha:1] : [UIColor colorWithRed:0.93 green:0.45 blue:0.40 alpha:1]).CGColor;
        object.borderColor = [UIColor colorWithWhite:1 alpha:0.85].CGColor;
        object.borderWidth = 1.5;
        object.shadowOpacity = 0.35;
        object.shadowRadius = 4;
        object.shadowOffset = CGSizeMake(0, 3);
        [view.layer addSublayer:object];
        sway(object, @"transform.translation.x", i ? 9 : 6, 3.2);
    }
    return view;
}

static UIImage *blurred(UIImage *image) {
    UIGraphicsImageRendererFormat *format = [UIGraphicsImageRendererFormat new];
    format.scale = 1;
    return [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(5, 5) format:format] imageWithActions:^(UIGraphicsImageRendererContext *context) {
        [image drawInRect:CGRectMake(0, 0, 5, 5)];
        [[UIColor colorWithWhite:0 alpha:0.25] setFill];
        UIRectFillUsingBlendMode(CGRectMake(0, 0, 5, 5), kCGBlendModeNormal);
    }];
}

static UIView *phone(CGSize size, UIImage *cover) {
    UIView *view = ground(size);
    view.layer.contentsGravity = kCAGravityResizeAspectFill;
    view.layer.contents = (__bridge id)blurred(cover).CGImage;
    return view;
}

static void addClock(UIView *view) {
    CGSize size = view.bounds.size;
    UILabel *clock = [[UILabel alloc] initWithFrame:CGRectMake(0, size.height * 0.08, size.width, size.height * 0.18)];
    clock.text = @"9:41";
    clock.textAlignment = NSTextAlignmentCenter;
    clock.textColor = [UIColor colorWithWhite:1 alpha:0.95];
    clock.font = [UIFont systemFontOfSize:size.width * 0.25 weight:UIFontWeightSemibold];
    [view addSubview:clock];
    UIView *card = [[UIView alloc] initWithFrame:CGRectMake(7, size.height - 27, size.width - 14, 20)];
    card.backgroundColor = [UIColor colorWithWhite:1 alpha:0.24];
    card.layer.cornerRadius = 7;
    [view addSubview:card];
}

static UIView *lockGroundPicture(NSUInteger index, CGSize size) {
    UIImage *cover = AUDemoPicture();
    UIView *view = phone(size, cover);
    CGPoint middle = CGPointMake(size.width / 2, size.height * 0.52);
    if (index < 2) {
        CALayer *whole = tile(cover, size.width * 1.16, middle);
        whole.cornerRadius = 0;
        [view.layer addSublayer:whole];
        if (index == 0) {
            sway(whole, @"transform.translation.x", 5, 4.2);
            sway(whole, @"transform.translation.y", 3, 5.6);
        }
        CAGradientLayer *foot = [CAGradientLayer layer];
        foot.frame = CGRectMake(0, size.height * 0.5, size.width, size.height * 0.5);
        foot.colors = @[(id)UIColor.clearColor.CGColor, (id)[UIColor colorWithWhite:0 alpha:0.6].CGColor];
        [view.layer addSublayer:foot];
    } else if (index == 2) {
        [view.layer addSublayer:tile(cover, size.width * 0.68, middle)];
    } else {
        view.layer.contents = nil;
        view.backgroundColor = [UIColor colorWithWhite:0.16 alpha:1];
    }
    addClock(view);
    if (index == 3) [view.layer addSublayer:tile(cover, 14, CGPointMake(18, size.height - 17))];
    return view;
}

static UIView *lockWordsPicture(NSUInteger index, CGSize size) {
    UIView *view = phone(size, AUDemoPicture());
    if (index) {
        UILabel *line = [[UILabel alloc] initWithFrame:CGRectMake(8, size.height * 0.30, size.width - 16, size.height * 0.42)];
        line.numberOfLines = 3;
        line.textColor = UIColor.whiteColor;
        line.textAlignment = index == 1 ? NSTextAlignmentCenter : NSTextAlignmentLeft;
        line.font = [UIFont systemFontOfSize:index == 1 ? 11 : 10 weight:UIFontWeightHeavy];
        line.text = index == 1 ? @"каждую\nбукву|" : @"Строка песни\nцеликом";
        [view addSubview:line];
    }
    addClock(view);
    return view;
}

#pragma mark - the live covers

// How a scene is built: 0 the one solid surface, 1 objects on layers of their own, 2 the picture as a single layer.
static NSInteger build(void) { return AUInteger(AUKeyMotionMode, 0) == 1 ? 2 : AUTuneOn(@"surface") ? 0 : 1; }

static void setBuild(NSInteger build) {
    SGSetInt(AUKeyMotionMode, build == 2 ? 1 : 0);
    if (build != 2) AUTuneSet(@"surface", build == 0 ? 1 : 0);
    AUSettingsChanged();
}

// The cover as a small one comes, 150 pixels across, drawn big without the model.
static UIImage *smallCover(void) {
    UIImage *cover = AUDemoPicture();
    UIGraphicsImageRendererFormat *format = [UIGraphicsImageRendererFormat new];
    format.scale = 1;
    return [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(150, 150) format:format] imageWithActions:^(UIGraphicsImageRendererContext *context) {
        [cover drawInRect:CGRectMake(0, 0, 150, 150)];
    }];
}

UIViewController *AUDepthPage(void) {
    AUSceneDemo *demo = [[AUSceneDemo alloc] initWithModes:@[@(AUDemoCover)] height:286];
    __weak AUSceneDemo *weakDemo = demo;
    BOOL (^moving)(void) = ^BOOL { return AUEnabled(AUKeyDepth); };
    BOOL (^layered)(void) = ^BOOL { return AUEnabled(AUKeyDepth) && build() == 1; };
    SGModRow *depth = AURowSymbol(live(AURowSwitch(@"Живые обложки", @"Обложка в плеере становится объёмной и поворачивается за телефоном", AUKeyDepth)), @"cube.transparent");

    NSArray<NSString *> *builds = @[@"Сплошная", @"По объектам", @"Одним слоем"];
    SGModRow *cards = when(moving, SGCardsRow(@"Сборка сцены", nil, builds, CGSizeMake(96, 84), ^UIView *(NSUInteger index, CGSize size) {
        return buildPicture(index, size);
    }, ^NSInteger { return build(); }, ^(NSInteger index) {
        setBuild(index);
        [weakDemo showTitle:@"Сборка сцены" value:builds[(NSUInteger)index]];
    }));
    SGModRow *cutout = when(layered, AURowSymbol(live(AURowOption(@"Артист из обложки", @"Объекты чуть крупнее и выходят за рамку обложки", AUKeyPopOut)), @"person.crop.rectangle.stack"));
    SGModRow *people = when(layered, AURowSymbol(live(AURowOption(@"Только люди", @"Отдельными слоями только люди, остальное остаётся фоном", AUKeyScenePeopleOnly)), @"person.2"));

    SGModRow *upscale = AURowSymbol(live(AURowSwitch(@"Апскейл обложек", @"Обложки меньше 600 px дотягивает нейросеть на телефоне", AUKeyUpscale)), @"arrow.up.left.and.arrow.down.right");
    return demoPage(@"Живые обложки", demo, 190, @[
        AUSection(nil, @[depth], nil),
        AUSection(nil, @[when(moving, AUCharacterRow(demo)), when(moving, AUStrengthRow(demo)),
                                 when(moving, linkTo(@"Тонкая настройка", @"Камера, наклон, Fill, блокировка", @"slider.horizontal.3", ^UIViewController *{ return AUTuningPage(); }))], nil),
        AUSection(nil, @[cards, cutout, people], @"Сплошная — вся обложка одной объёмной поверхностью, без щелей. По объектам — каждый отдельным слоем над дорисованным фоном. "
                                                 @"Одним слоем — картинка сдвигается целиком, легче всего для телефона."),
        AUSection(@"Чёткость", @[
            SGWipeRow(200, @"Мелкая", @"Чёткая", ^UIImage *{ return smallCover(); }, ^UIImage *{ return AUDemoPicture(); }),
            upscale,
        ], @"Пример: слева обложка, ужатая до 150 px, справа та же в полном размере."),
    ]);
}

#pragma mark - Fill

SGModSection *AUFillSection(void) {
    BOOL (^fill)(void) = ^BOOL { return SGRPlayerBackground() == SGRPlayerBackgroundFill; };
    SGModRow *animated = AURowOption(@"Уступать анимированной обложке", @"Если у трека есть Canvas или живая обложка Apple Music — показывать её вместо Fill", AUKeyFillAnimated);
    animated.changed = ^(BOOL on) { SGRPlayerBackgroundChanged(); };
    return AUSection(nil, @[
        when(fill, AURowSymbol(animated, @"play.rectangle.on.rectangle")),
        when(fill, linkTo(@"Настроить Fill", @"Место, размер, размытие и переход — с живым демо", @"slider.horizontal.3", ^UIViewController *{ return AUTuningPageAt(AUTuneTabFill); })),
    ], nil);
}

#pragma mark - the colour from the track

// 0 nothing, 1 the buttons, 2 the glass, 3 both.
static NSInteger painted(void) { return (AUFlag(AUHostKeyFollowsCover) ? 1 : 0) + (AUEnabled(AUKeyTheme) ? 2 : 0); }

NSString *AUThemeSummary(void) { return @[@"Выкл", @"Кнопки", @"Стекло", @"Всё"][(NSUInteger)painted()]; }

// A little player in the colours of the track: its buttons and its glass as the page sets them.
@interface AUThemeDemo : UIView
- (void)read;
@end

@implementation AUThemeDemo {
    UIView *_card, *_bar, *_fill, *_glass;
    UIImageView *_cover;
    NSArray<UIImageView *> *_buttons;
    UILabel *_title, *_artist;
    NSArray<UIView *> *_dots;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.backgroundColor = SGPageBackground();
    _card = [UIView new];
    _card.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    _card.clipsToBounds = YES;
    _card.layer.cornerRadius = 26;
    _card.layer.cornerCurve = kCACornerCurveContinuous;
    _card.layer.contentsGravity = kCAGravityResizeAspectFill;
    _card.isAccessibilityElement = YES;
    _card.accessibilityLabel = @"Пример цвета под трек";
    [self addSubview:_card];
    _cover = [UIImageView new];
    _cover.contentMode = UIViewContentModeScaleAspectFill;
    _cover.clipsToBounds = YES;
    _cover.layer.cornerRadius = 12;
    _cover.layer.cornerCurve = kCACornerCurveContinuous;
    _title = [UILabel new];
    _title.font = [UIFont systemFontOfSize:17 weight:UIFontWeightBold];
    _title.textColor = UIColor.whiteColor;
    _artist = [UILabel new];
    _artist.font = [UIFont systemFontOfSize:14];
    _artist.textColor = [UIColor colorWithWhite:1 alpha:0.6];
    _artist.text = @"Исполнитель";
    _bar = [UIView new];
    _bar.backgroundColor = [UIColor colorWithWhite:1 alpha:0.22];
    _bar.layer.cornerRadius = 3;
    _bar.clipsToBounds = YES;
    _fill = [UIView new];
    [_bar addSubview:_fill];
    _glass = [UIView new];
    _glass.layer.cornerRadius = 24;
    _glass.layer.cornerCurve = kCACornerCurveContinuous;
    _glass.layer.borderWidth = 1;
    _glass.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.22].CGColor;
    for (UIView *view in @[_cover, _title, _artist, _bar, _glass]) [_card addSubview:view];
    NSMutableArray *buttons = [NSMutableArray array];
    for (NSString *name in @[@"heart.fill", @"shuffle", @"airplayaudio", @"list.bullet"]) {
        UIImageView *button = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:name withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:19 weight:UIImageSymbolWeightSemibold]]];
        button.contentMode = UIViewContentModeCenter;
        [_glass addSubview:button];
        [buttons addObject:button];
    }
    _buttons = buttons;
    NSMutableArray *dots = [NSMutableArray array];
    for (int i = 0; i < 4; i++) {
        UIView *dot = [UIView new];
        dot.layer.cornerRadius = 8;
        dot.layer.borderWidth = 1;
        dot.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.35].CGColor;
        [_card addSubview:dot];
        [dots addObject:dot];
    }
    _dots = dots;
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(read) name:AUArtworkDidChangeNotification object:nil];
    [self read];
    return self;
}

- (void)read {
    UIImage *cover = AUDemoPicture();
    static __weak UIImage *paletteOf;
    static AUPalette *own;
    AUPalette *palette = AUPipeline.shared.current.palette;
    if (!palette) {
        if (!own || paletteOf != cover) own = [AUPalette paletteForImage:AUSampleCover(64).CGImage clusters:5];
        paletteOf = cover;
        palette = own;
    }
    UIColor *(^color)(AURGB) = ^UIColor *(AURGB c) { return [UIColor colorWithRed:c.r green:c.g blue:c.b alpha:1]; };
    UIColor *accent = palette ? color(palette.accent) : SGGreen();
    BOOL buttons = painted() & 1, glass = painted() & 2;
    void (^look)(void) = ^{
        self->_cover.image = cover;
        self->_card.layer.contents = (__bridge id)blurred(cover).CGImage;
        NSString *title = AUHostTrackTitle();
        self->_title.text = title.length ? title : @"Название трека";
        self->_fill.backgroundColor = buttons ? accent : UIColor.whiteColor;
        for (UIImageView *button in self->_buttons) button.tintColor = buttons ? accent : [UIColor colorWithWhite:1 alpha:0.9];
        self->_glass.backgroundColor = glass ? [accent colorWithAlphaComponent:MIN(0.85, AUNumber(AUKeyThemeStrength, 0.32) * 1.2)] : [UIColor colorWithWhite:1 alpha:0.14];
        [self->_dots enumerateObjectsUsingBlock:^(UIView *dot, NSUInteger i, BOOL *stop) {
            AURGB each = {0, 0, 0};
            dot.hidden = i >= palette.colors.count;
            if (!dot.hidden) [palette.colors[i] getValue:&each size:sizeof(each)];
            dot.backgroundColor = color(each);
        }];
    };
    if (self.window && SGMenuMotion()) {
        [UIView animateWithDuration:0.4 delay:0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction animations:look completion:nil];
    } else look();
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = MIN(self.bounds.size.width - 32, 420), height = self.bounds.size.height - 16;
    _card.frame = CGRectMake((self.bounds.size.width - width) / 2, 4, width, height);
    CGFloat glass = 48, side = height - glass - 48;
    _cover.frame = CGRectMake(16, 16, side, side);
    CGFloat x = side + 30, room = width - x - 16;
    _title.frame = CGRectMake(x, 18, room, 22);
    _artist.frame = CGRectMake(x, 41, room, 18);
    _bar.frame = CGRectMake(x, 16 + side - 8, room, 6);
    _fill.frame = CGRectMake(0, 0, room * 0.42, 6);
    [_dots enumerateObjectsUsingBlock:^(UIView *dot, NSUInteger i, BOOL *stop) {
        dot.frame = CGRectMake(x + 21 * (CGFloat)i, 16 + side - 36, 16, 16);
        dot.alpha = side > 76 ? 1 : 0;   // no room for them once the page is scrolled
    }];
    _glass.frame = CGRectMake(16, height - glass - 16, width - 32, glass);
    CGFloat each = _glass.bounds.size.width / _buttons.count;
    [_buttons enumerateObjectsUsingBlock:^(UIImageView *button, NSUInteger i, BOOL *stop) { button.frame = CGRectMake(each * (CGFloat)i, 0, each, glass); }];
}

@end

UIViewController *AUThemePage(void) {
    AUThemeDemo *demo = [[AUThemeDemo alloc] initWithFrame:CGRectMake(0, 0, 390, 212)];
    __weak AUThemeDemo *weakDemo = demo;
    BOOL (^glass)(void) = ^BOOL { return AUEnabled(AUKeyTheme); };
    SGModRow *what = SGSegmentRow(@"Что красить", nil, @[@"Ничего", @"Кнопки", @"Стекло", @"Всё"], ^NSInteger { return painted(); }, ^(NSInteger index) {
        AUHostSetSwitch(AUHostKeyFollowsCover, (index & 1) != 0);
        AUHostSetSwitch(AUKeyTheme, (index & 2) != 0);
        AUSettingsChanged();
        [weakDemo read];
    });
    SGModRow *scope = SGSegmentRow(@"Где красить стекло", nil, @[@"Везде", @"Только в плеере"], ^NSInteger { return AUInteger(AUKeyThemeScope, 0); }, ^(NSInteger index) {
        SGSetInt(AUKeyThemeScope, index);
        AUSettingsChanged();
    });
    SGModRow *strength = AURowSlider(@"Насыщенность стекла", nil, 0.1, 0.6, 0.02, ^double { return AUNumber(AUKeyThemeStrength, 0.32); }, ^(double value) {
        AUSetNumber(AUKeyThemeStrength, value);
        [weakDemo read];
    }, ^NSString *(double value) { return [NSString stringWithFormat:@"%.0f%%", value * 100]; });
    strength.standard = @0.32;
    return demoPage(@"Цвет под трек", demo, 150, @[
        AUSection(nil, @[what], @"Кнопки, лайк и ползунок берут цвет обложки после перезапуска Spotify, стекло — сразу. Красятся только панели Liquid Glass."),
        AUSection(nil, @[when(glass, strength), when(glass, scope)], nil),
    ]);
}

#pragma mark - the lock screen

// What is behind the lock screen's player, kept under two keys of two makers (aura.lock and the artwork of
// Shared/AnimatedArtwork): 0 the flight, 1 the cover across the screen, 2 the cover over its blur, 3 the system's own.
static NSInteger lockGround(void) {
    NSInteger aura = AUInteger(AUKeyLockScreen, 0);
    return aura < 2 ? aura : SGLockScreenArtwork() == SGLockArtworkEverySong ? 2 : 3;
}

// 0 none, 1 typed over the flight, 2 a line at a time in clips of their own, which take the screen from the ground.
static NSInteger lockWords(void) {
    if (SGLockArtworkShowsLyrics(SGLockScreenArtwork())) return 2;
    return AUEnabled(AUKeyTypeLock) && lockGround() < 2 ? 1 : 0;
}

static BOOL lockClipFirst(void) {
    SGLockArtwork artwork = SGLockScreenArtwork();
    if (SGLockArtworkShowsLyrics(artwork)) return artwork == SGLockArtworkMotionLyrics;
    return artwork != SGLockArtworkOff && (lockGround() >= 2 || AUEnabled(AUKeyLockClipFirst));
}

static void setLock(NSInteger ground, NSInteger words, BOOL clipFirst) {
    SGSetInt(AUKeyLockScreen, MIN(ground, 2));
    AUHostSetSwitch(AUKeyLockClipFirst, clipFirst);
    SGSetInt(SGKeyLockScreenArtwork, words == 2 ? (clipFirst ? SGLockArtworkMotionLyrics : SGLockArtworkLyrics)
                                   : ground == 2 ? SGLockArtworkEverySong : clipFirst ? SGLockArtworkMotion : SGLockArtworkOff);
    AUSettingsChanged();
}

NSString *AULockSummary(void) {
    if (!SGRedesignedUIStored()) return nil;
    NSInteger words = lockWords();
    if (words) return words == 1 ? @"По буквам" : @"Строками";
    return @[@"3D-облёт", @"Растянутая", @"Размытая", @"Обычная"][(NSUInteger)lockGround()];
}

static NSArray *lockCardSection(void) {
    SGModRow *likes = SGFlagRow(@"Like and dislike buttons", @"ios-feature-lockscreen.like_dislike_enabled");
    likes.visible = ^BOOL { if (@available(iOS 26.0, *)) return SGInt(SGKeyLockScreenStarAction, 0) == 2; return YES; };
    NSMutableArray *rows = [NSMutableArray arrayWithArray:@[SGLockScreenLyricsRow(), SGLockScreenTranslationRow()]];
    if (@available(iOS 26.0, *)) [rows addObject:SGLockScreenStarRow()];
    [rows addObject:likes];
    return @[AUSection(@"Карточка плеера", rows, @"Звёздочка и кнопки «Нравится» меняются после перезапуска Spotify.")];
}

UIViewController *AULockScreenPage(void) {
    BOOL mine = NO;   // the flight and the typing need iOS 26 and the redesign
    if (@available(iOS 26.0, *)) mine = SGRedesignedUIStored();
    if (!mine) {
        NSArray *sections = [@[AUSection(@"Artwork", SGLockScreenMotionRows(), nil)] arrayByAddingObjectsFromArray:lockCardSection()];
        return [[SGModPage alloc] initWithTitle:@"Обложка и текст" intro:nil sections:sections footer:nil];
    }
    AUSceneDemo *demo = [[AUSceneDemo alloc] initWithModes:@[@(AUDemoLock)] height:330];
    void (^show)(void) = ^{
        NSInteger words = lockWords();
        demo.lockGround = words == 2 ? 4 : lockGround();
        demo.lockWords = words;
    };
    show();
    __weak AUSceneDemo *weakDemo = demo;
    void (^set)(NSInteger, NSInteger, BOOL) = ^(NSInteger ground, NSInteger words, BOOL clip) {
        setLock(ground, words, clip);
        AUSceneDemo *demo = weakDemo;
        demo.lockGround = lockWords() == 2 ? 4 : lockGround();
        demo.lockWords = lockWords();
    };
    BOOL (^lines)(void) = ^BOOL { return lockWords() == 2; };
    BOOL (^plain)(void) = ^BOOL { return lockWords() != 2; };
    BOOL (^typed)(void) = ^BOOL { return lockWords() == 1; };

    SGModRow *grounds = when(plain, SGCardsRow(@"Фон", nil, @[@"3D-облёт", @"Растянутая", @"Размытая", @"Обычная"], CGSizeMake(66, 122),
                             ^UIView *(NSUInteger index, CGSize size) { return lockGroundPicture(index, size); }, ^NSInteger { return lockGround(); }, ^(NSInteger index) {
        set(index, 0, lockClipFirst());
    }));
    SGModRow *words = SGCardsRow(@"Текст песни", nil, @[@"Нет", @"По буквам", @"Строками"], CGSizeMake(66, 122),
                                 ^UIView *(NSUInteger index, CGSize size) { return lockWordsPicture(index, size); }, ^NSInteger { return lockWords(); }, ^(NSInteger index) {
        NSInteger ground = lockGround();
        BOOL clip = lockClipFirst();
        AUHostSetSwitch(AUKeyTypeLock, index == 1);
        set(index == 1 && ground > 1 ? 0 : ground, index, clip);
    });
    // The artwork of another maker is asked about by a switch that sets three keys, so it stores under none of its own.
    SGModRow *clip = SGSegmentRow(@"Если у трека есть видео", nil, @[@"Показать видео", @"Мой фон"], ^NSInteger { return lockClipFirst() ? 0 : 1; }, ^(NSInteger index) {
        set(lockGround(), lockWords(), index == 0);
    });
    clip.visible = ^BOOL { return lockWords() == 2 || lockGround() != 2; };
    clip.searchTerms = @[@"Canvas", @"Сначала анимированная обложка"];
    SGModRow *style = SGLockScreenLyricsStyleRow();
    style.visible = lines;
    NSMutableArray *text = [NSMutableArray arrayWithObjects:words, style, nil];
    for (SGModRow *row in AUTypeLockRows()) [text addObject:when(typed, row)];
    SGModRow *tune = when(^BOOL { return lockWords() != 2 && lockGround() < 2; },
                          linkTo(@"Облёт и низ экрана", @"Орбита камеры, размытие, тень", @"slider.horizontal.3", ^UIViewController *{ return AUTuningPageAt(AUTuneTabLock); }));
    NSMutableArray *sections = [NSMutableArray arrayWithArray:@[
        AUSection(nil, @[grounds, clip, tune, SGMotionDownloadsRow()], @"Видео — это Canvas трека или анимированная обложка Apple Music."),
        AUSection(nil, text, @"Текст занимает весь экран блокировки. В лёгком режиме текст по буквам не появляется."),
    ]];
    [sections addObjectsFromArray:lockCardSection()];
    return demoPage(@"Обложка и текст", demo, 236, sections);
}

#pragma mark - models and the cache

static SGModRow *modelRow(NSString *modelID, NSString *feature) {
    AUModelManager *models = AUModelManager.shared;
    return AURowStatAction([models titleOf:modelID], [NSString stringWithFormat:@"%@ · %@", feature, [models licenseOf:modelID]],
                           ^NSString *{ return [models statusTextOf:modelID]; }, ^{ [models ensure:modelID]; });
}

UIViewController *AUModelsPage(void) {
    SGModRow *drop = AURowAction(@"Удалить модели", @"Скачаются снова, когда понадобятся", ^{ [AUModelManager.shared deleteAll]; });
    drop.color = UIColor.systemRedColor;
    return AUMakePage(@"Модели и кеш", nil, @[
        AUSection(@"Модели", @[
            modelRow(AUModelDepth, @"глубина"), modelRow(AUModelUpscale, @"апскейл"), modelRow(AUModelInpaint, @"дорисовка фона"),
            modelRow(AUModelOutpaint, @"картинка над и под обложкой"), modelRow(AUModelSamEncoder, @"все объекты"),
            modelRow(AUModelSamPrompt, @"все объекты"), modelRow(AUModelSamDecoder, @"все объекты"),
        ], @"Качаются при первой нужде, нажатие скачивает сразу. Работают на телефоне и лежат в памяти, только пока нужны. Маску человека и палитру считает сама iOS, без загрузок."),
        AUSection(@"Кеш обложек", @[
            AURowStat(@"Занято", ^NSString *{ return AUBytes([AUPipeline.shared cacheBytes]); }),
            AURowSymbol(AURowAction(@"Очистить кеш", @"Глубина, маски, палитры и апскейлы посчитаются заново", ^{ [AUPipeline.shared clearCache]; }), @"trash"),
        ], nil),
        AUSection(nil, @[AURowSymbol(drop, @"xmark.bin")], nil),
    ], @"Depth Anything V2 — Apache-2.0, Real-ESRGAN — BSD-3-Clause, Big-LaMa — Apache-2.0, MI-GAN — MIT, SAM 2.1 — Apache-2.0.");
}

UIViewController *AUDiagnosticsPage(void) {
    SGModRow *lite = AURowOption(@"Лёгкий режим", [NSString stringWithFormat:@"Пока Spotify в фоне — ни моделей, ни 3D-облёта, ни текста по буквам на экране блокировки. Сам включается на телефонах меньше 6 ГБ, здесь %.1f ГБ", NSProcessInfo.processInfo.physicalMemory / 1e9], AUKeyLite);
    SGModRow *thermal = AURowOption(@"Пауза при перегреве", @"На горячем телефоне остаётся только палитра", AUKeyThermalPause);
    thermal.changed = ^(BOOL on) {
        [NSNotificationCenter.defaultCenter postNotificationName:AUThrottleDidChangeNotification object:nil];
        AUSettingsChanged();
    };
    SGModRow *(^stat)(NSString *, NSString *) = ^SGModRow *(NSString *title, NSString *name) { return AURowStat(title, ^NSString *{ return AUStatText(name); }); };
    return AUMakePage(@"Нагрузка и диагностика", nil, @[
        AUSection(@"Нагрузка", @[AURowSymbol(live(lite), @"leaf"), AURowSymbol(thermal, @"thermometer.medium")], nil),
        AUSection(@"Сейчас", @[
            AURowStat(@"Память Spotify", ^NSString *{ return [NSString stringWithFormat:@"%@ (пик %@)", AUBytes(AUFootprint()), AUBytes(AUPeakFootprint())]; }),
            AURowStat(@"Свободно до лимита iOS", ^NSString *{ return AUBytes(AUAvailableMemory()); }),
            AURowStat(@"Температура", ^NSString *{ return AUThermalName(); }),
        ], nil),
        AUSection(@"Сколько занимает обработка", @[
            stat(@"Обложка → эффекты", @"shown"), stat(@"Палитра", @"palette"), stat(@"Глубина", @"depth"),
            stat(@"Сцена целиком", @"scene"), stat(@"Дорисовка LaMa", @"inpaint"), stat(@"Апскейл", @"upscale"),
            stat(@"Загрузка модели глубины", @"load." AUModelDepth),
        ], @"Журнал эффектов идёт в общий лог Aura и уходит вместе с отчётом (коснуться экрана тремя пальцами)."),
    ], nil);
}
