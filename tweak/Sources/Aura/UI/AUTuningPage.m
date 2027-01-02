// Original Aura contributions © 2026 fuckmmw. See /NOTICE for the GPL v3 §7(b) attribution term.
#import "AUTuningPage.h"
#import "Aura/Core/AUCore.h"
#import "Aura/Core/AUHost.h"
#import "Aura/Core/AUTune.h"
#import "Settings/SGModControls.h"
#import "Settings/SGPageStyle.h"

// A change shows on the real covers once the hand has stopped: at once for the look, after a pause for what is made again
// (scenes, clips).
static void settle(AUTuneEffect effect) {
    static NSUInteger generation;
    NSUInteger mine = ++generation;
    double delay = effect == AUTuneLive ? 0.3 : 1.5;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (mine == generation) AUSettingsChanged();
    });
}

static AUTuneItem *itemNamed(NSString *name) {
    for (AUTuneSection *section in AUTuneSections()) for (AUTuneItem *item in section.items) if ([item.name isEqualToString:name]) return item;
    return nil;
}

static NSString *keyOf(NSString *name) { return [@"aura.t." stringByAppendingString:name]; }

SGModRow *AUTuneRow(NSString *name, AUSceneDemo *demo) {
    AUTuneItem *item = itemNamed(name);
    if (!item) return nil;
    AUTuneEffect effect = item.effect;
    __weak AUSceneDemo *weakDemo = demo;
    if (item.format == AUTuneSwitch) {
        SGModRow *row = item.fallback >= 0.5 ? AURowSwitch(item.title, item.subtitle, keyOf(name)) : AURowOption(item.title, item.subtitle, keyOf(name));
        row.changed = ^(BOOL on) {
            [weakDemo showTune:name];
            settle(effect);
        };
        return row;
    }
    SGModRow *row = AURowSlider(item.title, item.subtitle, item.minimum, item.maximum, item.step, ^double { return AUTune(name); },
                                ^(double value) {
                                    AUTuneSet(name, value);
                                    [weakDemo showTune:name];
                                    settle(effect);
                                }, ^NSString *(double value) { return AUTuneText(item, value); });
    row.standard = @(item.fallback);
    return row;
}

static SGModRow *titled(SGModRow *row, NSString *title) {
    if (row.title.length && ![row.title isEqualToString:title]) row.searchTerms = @[row.title];   // found by its full name too
    row.title = title;
    return row;
}

SGModRow *AUStrengthRow(AUSceneDemo *demo) {
    __weak AUSceneDemo *weakDemo = demo;
    NSString *(^text)(double) = ^NSString *(double value) { return [NSString stringWithFormat:@"×%.1f", value]; };
    SGModRow *row = AURowSlider(@"Сила параллакса", nil, 0.3, 3.0, 0.1, ^double { return AUNumber(AUKeyDepthStrength, 1.0); }, ^(double value) {
        AUSetNumber(AUKeyDepthStrength, value);
        [weakDemo showTitle:@"Сила параллакса" value:text(value)];
        settle(AUTuneLive);
    }, text);
    row.standard = @1;
    return row;
}

#pragma mark - the characters

static NSArray<NSString *> *characterNames(void) { return @[@"Мягко", @"Естественно", @"Кино", @"Максимум"]; }

// What each of them is; «Естественно» is the numbers' own defaults.
static NSDictionary<NSString *, NSNumber *> *character(NSInteger index) {
    switch (index) {
        case 0: return @{@"swing": @8, @"solidDepth": @0.18, @"deep": @0.26, @"focal": @2.4, @"zoom": @0.05, @"smooth": @0.12, @"tiltFull": @0.20};
        case 2: return @{@"swing": @18, @"solidDepth": @0.44, @"deep": @0.60, @"focal": @1.5, @"zoom": @0.09, @"smooth": @0.16, @"tiltFull": @0.20};
        case 3: return @{@"swing": @28, @"solidDepth": @0.70, @"deep": @0.90, @"focal": @1.2, @"zoom": @0.15, @"smooth": @0.05, @"tiltFull": @0.10};
    }
    NSMutableDictionary *own = [NSMutableDictionary dictionary];
    for (NSString *name in character(0)) own[name] = @(itemNamed(name).fallback);
    return own;
}

static NSInteger characterNow(void) {
    for (NSInteger i = 0; i < (NSInteger)characterNames().count; i++) {
        NSDictionary<NSString *, NSNumber *> *numbers = character(i);
        BOOL same = YES;
        for (NSString *name in numbers) same &= fabs(AUTune(name) - numbers[name].doubleValue) < 0.0005;
        if (same) return i;
    }
    return -1;
}

// Three layers of a cover, one behind another, swinging as far and as slowly as the character has them.
static UIView *characterPicture(NSInteger index, CGSize size) {
    UIView *view = [[UIView alloc] initWithFrame:(CGRect){CGPointZero, size}];
    view.backgroundColor = SGFieldBackground();
    const CGFloat reach[] = {2.5, 5, 9, 14}, spread[] = {3, 5, 8, 11};
    const double time[] = {3.4, 2.8, 3.8, 1.9};
    NSArray<UIColor *> *colors = @[[UIColor colorWithRed:0.42 green:0.18 blue:0.46 alpha:1], [UIColor colorWithRed:0.91 green:0.42 blue:0.38 alpha:1],
                                   [UIColor colorWithRed:1 green:0.80 blue:0.53 alpha:1]];
    CGFloat side = size.width * 0.50;
    for (int i = 0; i < 3; i++) {
        CALayer *layer = [CALayer layer];
        CGFloat own = side * (0.82 + 0.13 * i), step = (i - 1) * spread[index];
        layer.bounds = CGRectMake(0, 0, own, own);
        layer.position = CGPointMake(size.width / 2 - step, size.height / 2 + step * 0.8);
        layer.cornerRadius = own * 0.17;
        layer.cornerCurve = kCACornerCurveContinuous;
        layer.backgroundColor = colors[(NSUInteger)i].CGColor;
        layer.shadowColor = UIColor.blackColor.CGColor;
        layer.shadowOpacity = 0.25;
        layer.shadowRadius = 4;
        layer.shadowOffset = CGSizeMake(0, 2);
        [view.layer addSublayer:layer];
        if (!SGMenuMotion()) continue;
        CABasicAnimation *sway = [CABasicAnimation animationWithKeyPath:@"transform.translation.x"];
        CGFloat far = reach[index] * (i - 1);   // the near one goes with the tilt, the far one against it
        sway.fromValue = @(-far);
        sway.toValue = @(far);
        sway.duration = time[index] / 2;
        sway.autoreverses = YES;
        sway.repeatCount = HUGE_VALF;
        sway.removedOnCompletion = NO;
        sway.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
        [layer addAnimation:sway forKey:@"sway"];
    }
    return view;
}

SGModRow *AUCharacterRow(AUSceneDemo *demo) {
    __weak AUSceneDemo *weakDemo = demo;
    return SGCardsRow(@"Характер движения", nil, characterNames(), CGSizeMake(66, 70),
                      ^UIView *(NSUInteger index, CGSize size) { return characterPicture((NSInteger)index, size); },
                      ^NSInteger { return characterNow(); }, ^(NSInteger index) {
        NSDictionary<NSString *, NSNumber *> *numbers = character(index);
        for (NSString *name in numbers) {
            if (index == 1) [NSUserDefaults.standardUserDefaults removeObjectForKey:keyOf(name)];
            else AUTuneSet(name, numbers[name].doubleValue);
        }
        [weakDemo showTitle:@"Характер движения" value:characterNames()[(NSUInteger)index]];
        settle(AUTuneLive);
    });
}

#pragma mark - the tabs

// The tabs under the demo: words in a line, the chosen one on a capsule that slides to it.
@interface AUTabStrip : UIView
@property (nonatomic, copy) void (^picked)(NSInteger index);
@property (nonatomic) NSInteger index;
- (instancetype)initWithNames:(NSArray<NSString *> *)names;
@end

@implementation AUTabStrip {
    UIScrollView *_strip;
    UIView *_lit;
    NSArray<UIButton *> *_tabs;
    CGFloat _shownFor;
}

- (instancetype)initWithNames:(NSArray<NSString *> *)names {
    if (!(self = [super initWithFrame:CGRectMake(0, 0, 390, 44)])) return nil;
    _strip = [UIScrollView new];
    _strip.showsHorizontalScrollIndicator = NO;
    _strip.contentInset = UIEdgeInsetsMake(0, 16, 0, 16);
    _strip.scrollsToTop = NO;
    [self addSubview:_strip];
    _lit = [UIView new];
    _lit.backgroundColor = SGInk();
    _lit.layer.cornerRadius = 16;
    _lit.layer.cornerCurve = kCACornerCurveContinuous;
    [_strip addSubview:_lit];
    NSMutableArray *tabs = [NSMutableArray array];
    for (NSString *name in names) {
        UIButton *tab = [UIButton buttonWithType:UIButtonTypeCustom];
        [tab setTitle:name forState:UIControlStateNormal];
        tab.titleLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightSemibold];
        tab.tag = (NSInteger)tabs.count;
        [tab addTarget:self action:@selector(tapped:) forControlEvents:UIControlEventTouchUpInside];
        [_strip addSubview:tab];
        [tabs addObject:tab];
    }
    _tabs = tabs;
    [self mark];
    return self;
}

- (void)mark {
    for (UIButton *tab in _tabs) {
        BOOL on = tab.tag == _index;
        [tab setTitleColor:on ? SGPageBackground() : SGGrey() forState:UIControlStateNormal];
        tab.accessibilityTraits = UIAccessibilityTraitButton | (on ? UIAccessibilityTraitSelected : 0);
        if (on) _lit.frame = tab.frame;
    }
}

- (void)layoutSubviews {
    [super layoutSubviews];
    _strip.frame = self.bounds;
    CGFloat x = 0;
    for (UIButton *tab in _tabs) {
        CGFloat width = ceil([tab.titleLabel sizeThatFits:CGSizeMake(CGFLOAT_MAX, 32)].width) + 26;
        tab.frame = CGRectMake(x, 6, width, 32);
        x += width + 4;
    }
    _strip.contentSize = CGSizeMake(MAX(0, x - 4), self.bounds.size.height);
    [self mark];
    if (_shownFor == self.bounds.size.width) return;
    _shownFor = self.bounds.size.width;   // the chosen one in sight from the start
    _strip.contentOffset = CGPointMake(-16, 0);
    [_strip scrollRectToVisible:CGRectInset(_tabs[(NSUInteger)_index].frame, -16, 0) animated:NO];
}

- (void)setIndex:(NSInteger)index {
    if (_index == index) return;
    _index = index;
    UIButton *tab = _tabs[(NSUInteger)index];
    [UIView animateWithDuration:SGMenuMotion() ? 0.4 : 0 delay:0 usingSpringWithDamping:0.78 initialSpringVelocity:0
                        options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction
                     animations:^{ [self mark]; } completion:nil];
    [_strip scrollRectToVisible:CGRectInset(tab.frame, -40, 0) animated:SGMenuMotion()];
}

- (void)tapped:(UIButton *)tab {
    if (tab.tag == _index) return;
    SGMenuTap();
    self.index = tab.tag;
    if (self.picked) self.picked(tab.tag);
}

@end

// The demo with the tabs at its foot: what stays under the bar while the rows scroll.
@interface AUTuneHead : UIView
@property (nonatomic, strong) AUSceneDemo *demo;
@property (nonatomic, strong) AUTabStrip *tabs;
@end

@implementation AUTuneHead
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = self.bounds.size.width, height = self.bounds.size.height;
    self.demo.frame = CGRectMake(0, 0, width, height - 48);
    self.tabs.frame = CGRectMake(0, height - 46, width, 44);
}
@end

static NSArray<NSString *> *tabNames(void) { return @[@"Движение", @"Наклон", @"Fill", @"Блокировка", @"Сцена"]; }

static BOOL solid(void) { return AUTuneOn(@"surface"); }

static NSArray<NSArray<SGModSection *> *> *tabSections(AUSceneDemo *demo) {
    SGModRow *(^row)(NSString *) = ^SGModRow *(NSString *name) { return AUTuneRow(name, demo); };
    SGModRow *(^named)(NSString *, NSString *) = ^SGModRow *(NSString *name, NSString *title) { return titled(AUTuneRow(name, demo), title); };
    SGModRow *(^when)(BOOL, SGModRow *) = ^SGModRow *(BOOL whole, SGModRow *made) {   // for the solid scene alone, or for the layers
        made.visible = ^BOOL { return solid() == whole; };
        return made;
    };
    __weak AUSceneDemo *weakDemo = demo;
    SGModRow *(^reset)(NSArray<NSString *> *) = ^SGModRow *(NSArray<NSString *> *names) {
        return AURowSymbol(AURowAction(@"Сбросить этот раздел", nil, ^{
            BOOL scene = NO;
            for (NSString *name in names) {
                [NSUserDefaults.standardUserDefaults removeObjectForKey:keyOf(name)];
                scene |= itemNamed(name).effect == AUTuneScene;
            }
            [weakDemo showTitle:@"Раздел" value:@"Сброшен"];
            settle(scene ? AUTuneScene : AUTuneLive);
        }), @"arrow.counterclockwise");
    };

    SGModRow *room = when(YES, SGPadRow(@"Комната", @"Вниз — глубже, вправо — сцена уходит за обложку", named(@"window", @"Плоскость окна"), named(@"solidDepth", @"Глубина")));
    SGModRow *layers = when(NO, SGPadRow(@"Комната", @"Вниз — глубже, вправо — сцена уходит за обложку", named(@"window", @"Плоскость окна"), named(@"deep", @"Глубина")));
    NSArray *move = @[
        AUSection(nil, @[AUCharacterRow(demo), AUStrengthRow(demo)], nil),
        AUSection(@"Камера", @[
            SGDialsRow(nil, nil, @[named(@"swing", @"Поворот"), named(@"focal", @"Дистанция"), named(@"zoom", @"Запас края")]),
            room, layers, row(@"adaptive"),
        ], @"Меньше дистанция — сильнее перспектива. Запас края чуть увеличивает обложку, чтобы при повороте не было видно её границы."),
        AUSection(@"Объём объектов", @[
            when(NO, SGDialsRow(nil, nil, @[named(@"relief", @"Объём"), named(@"reliefFront", @"Выступ"), named(@"reliefBack", @"Утопание")])),
        ], nil),
        AUSection(@"Пределы", @[SGDialsRow(nil, nil, @[named(@"zFar", @"Даль"), named(@"zNear", @"Близь")])],
                  @"Дальше и ближе этого сцена не уходит, какой бы глубокой она ни была."),
        AUSection(nil, @[reset(@[@"swing", @"deep", @"window", @"focal", @"relief", @"reliefFront", @"reliefBack", @"zFar", @"zNear", @"zoom", @"solidDepth", @"adaptive"])], nil),
    ];
    NSArray *lean = @[
        AUSection(@"Отклик", @[
            SGDialsRow(nil, nil, @[named(@"tiltFull", @"До упора"), named(@"smooth", @"Плавность"), named(@"follow", @"К центру")]),
            row(@"wake"),
        ], @"«До упора» — насколько наклонить телефон для полного поворота. «К центру» — за сколько секунд новое положение руки становится ровным."),
        AUSection(@"Направление", @[named(@"invertX", @"Наоборот влево-вправо"), named(@"invertY", @"Наоборот вверх-вниз")], nil),
        AUSection(@"Картинка", @[row(@"appFps"), row(@"appScale")], @"Меньше кадров и пикселей — холоднее телефон. Демо сверху идёт с этой же частотой."),
        AUSection(nil, @[reset(@[@"tiltFull", @"follow", @"smooth", @"wake", @"appFps", @"appScale", @"invertX", @"invertY"])], nil),
    ];
    NSArray *fill = @[
        AUSection(@"Обложка", @[
            SGPadRow(@"Место и размер", @"Вниз — ниже на экране, вправо — крупнее", named(@"fillCrop", @"Размер"), named(@"fillCenter", @"Высота")),
        ], nil),
        AUSection(@"Размытие", @[
            SGBandRow(@"Лёгкое", @"Где начинается и где набирает силу, по высоте экрана", named(@"blur1From", @"Начало"), named(@"blur1To", @"Полностью"), YES),
            SGBandRow(@"Сильное", nil, named(@"blur2From", @"Начало"), named(@"blur2To", @"Полностью"), YES),
            SGDialsRow(nil, nil, @[named(@"blur1Size", @"Лёгкое"), named(@"blur2Size", @"Сильное"), named(@"topBlurReach", @"Сверху")]),
        ], nil),
        AUSection(@"Переход в цвет плеера", @[
            SGBandRow(@"Затухание", nil, named(@"fadeFrom", @"Начало"), named(@"fadeTo", @"Конец"), NO),
            row(@"fillShade"),
        ], nil),
        AUSection(nil, @[reset(@[@"fillCenter", @"fillCrop", @"blur1From", @"blur1To", @"blur1Size", @"blur2From", @"blur2To", @"blur2Size",
                                 @"fadeFrom", @"fadeTo", @"fillShade", @"topBlurReach"])], nil),
    ];
    NSArray *lock = @[
        AUSection(@"Облёт", @[
            SGPadRow(@"Орбита камеры", @"Вправо — шире, вниз — выше размах", named(@"orbitX", @"По горизонтали"), named(@"orbitY", @"По вертикали")),
            SGDialsRow(nil, nil, @[named(@"lockBoost", @"Размах"), named(@"loop", @"Круг"), named(@"lockCenter", @"Высота")]),
        ], nil),
        AUSection(@"Низ экрана", @[
            SGBandRow(@"Размытие", nil, named(@"lockBlurFrom", @"Начало"), named(@"lockBlurTo", @"Полностью"), YES),
            SGDialsRow(nil, nil, @[named(@"lockBlur", @"Размытие"), named(@"lockShade", @"Тень"), named(@"lockShadeHeight", @"Высота тени")]),
        ], nil),
        AUSection(@"Клип", @[row(@"fps"), row(@"lockBitrate")], @"Экран блокировки показывает готовое видео: после правки оно собирается заново несколько секунд."),
        AUSection(nil, @[reset(@[@"lockCenter", @"lockBoost", @"orbitX", @"orbitY", @"loop", @"fps", @"lockBlurFrom", @"lockBlurTo", @"lockBlur",
                                 @"lockShade", @"lockShadeHeight", @"lockBitrate"])], nil),
    ];
    NSArray *scene = @[
        AUSection(@"Разрывы", @[
            when(YES, SGDialsRow(nil, nil, @[named(@"tear", @"Порог"), named(@"tearGrow", @"Захват края"), named(@"tearBand", @"Щель")])),
            when(YES, row(@"tearMinLength")),
            when(YES, row(@"surfaceGrid")),
        ], @"Обложка — одна поверхность. Она рвётся там, где глубина прыгает сильнее порога, а щель заранее дорисована нейросетью."),
        AUSection(@"Поиск объектов", @[
            when(NO, row(@"sam")), when(NO, SGStepperRow(row(@"maxObjects"))), when(NO, SGStepperRow(row(@"visionObjects"))),
            when(NO, SGStepperRow(row(@"samGrid"))), when(NO, row(@"depthSplit")),
            when(NO, SGDialsRow(nil, nil, @[named(@"samScore", @"Уверенность"), named(@"samStability", @"Стабильность"), named(@"samContrast", @"Выступ")])),
            when(NO, row(@"samMinArea")), when(NO, row(@"samMaxArea")),
        ], nil),
        AUSection(@"Края объектов", @[
            when(NO, SGDialsRow(nil, nil, @[named(@"edgeSoft", @"Мягкость"), named(@"edgePull", @"Подрезка"), named(@"holeGrow", @"Запас")])),
            when(NO, row(@"reliefSmooth")),
        ], nil),
        AUSection(@"Дорисовка вокруг обложки", @[
            SGDialsRow(nil, nil, @[named(@"extensionTop", @"Вверх"), named(@"extension", @"Вниз"), named(@"floorRise", @"Наклон пола")]),
        ], @"Сколько картинки нейросеть продолжает за краем: её видно в Fill и на экране блокировки."),
        AUSection(nil, @[reset(@[@"tear", @"tearGrow", @"tearBand", @"tearMinLength", @"surfaceGrid", @"sam", @"maxObjects", @"visionObjects", @"samGrid",
                                 @"depthSplit", @"samScore", @"samStability", @"samContrast", @"samMinArea", @"samMaxArea", @"edgeSoft", @"edgePull",
                                 @"holeGrow", @"reliefSmooth", @"extensionTop", @"extension", @"floorRise"])],
                  @"Как собирать сцену — одной поверхностью или по объектам — выбирается на странице «Живые обложки»."),
    ];
    return @[move, lean, fill, lock, scene];
}

static AUDemoMode modeOf(AUTuneTab tab) { return tab == AUTuneTabFill ? AUDemoFill : tab == AUTuneTabLock ? AUDemoLock : AUDemoCover; }

@interface AUTunePage : SGModPage
@end

@implementation AUTunePage {
    AUTuneHead *_headView;
    NSArray<NSArray<SGModSection *> *> *_tabs;
    AUTuneTab _tab;
}

- (instancetype)initAt:(AUTuneTab)tab {
    AUTuneHead *head = [[AUTuneHead alloc] initWithFrame:CGRectMake(0, 0, 390, 378)];
    head.backgroundColor = SGPageBackground();
    head.demo = [[AUSceneDemo alloc] initWithModes:@[@(AUDemoCover), @(AUDemoFill), @(AUDemoLock)] height:330];
    head.demo.mode = modeOf(tab);
    head.tabs = [[AUTabStrip alloc] initWithNames:tabNames()];
    head.tabs.index = tab;
    [head addSubview:head.demo];
    [head addSubview:head.tabs];
    NSArray *tabs = tabSections(head.demo);
    if (!(self = [super initWithTitle:@"Тонкая настройка" intro:nil sections:tabs[(NSUInteger)tab] footer:nil])) return nil;
    _headView = head;
    _tabs = tabs;
    _tab = tab;
    self.pinnedLeast = 268;
    self.pagePinned = head;
    __weak AUTunePage *weakSelf = self;
    head.tabs.picked = ^(NSInteger index) { [weakSelf open:index]; };
    // The stage has the numbers' own places: Fill's and the lock screen's tabs go with it.
    head.demo.picked = ^(AUDemoMode mode) {
        AUTunePage *page = weakSelf;
        if (page && modeOf(page->_tab) != mode) [page open:mode == AUDemoFill ? AUTuneTabFill : mode == AUDemoLock ? AUTuneTabLock : AUTuneTabMove];
    };
    return self;
}

- (void)open:(AUTuneTab)tab {
    if (tab == _tab) return;
    BOOL after = tab > _tab;
    _tab = tab;
    _headView.tabs.index = tab;
    _headView.demo.mode = modeOf(tab);
    [self replaceSettingsSections:_tabs[(NSUInteger)tab]];
    UITableView *table = self.tableView;
    // The top of the rows comes back under the demo as it stands now, shrunk or not.
    CGFloat y = -_headView.bounds.size.height - 8 - 4 - table.safeAreaInsets.top;
    y = MAX(-table.adjustedContentInset.top, MIN(table.contentOffset.y, y));
    [table setContentOffset:CGPointMake(0, y) animated:NO];
    [table layoutIfNeeded];
    if (!SGMenuMotion()) return;
    NSUInteger order = 0;
    for (UITableViewCell *cell in table.visibleCells) {
        cell.alpha = 0;
        cell.transform = CGAffineTransformMakeTranslation(after ? 36 : -36, 0);
        [UIView animateWithDuration:0.42 delay:0.02 * order++ usingSpringWithDamping:0.88 initialSpringVelocity:0
                            options:UIViewAnimationOptionAllowUserInteraction animations:^{
            cell.alpha = 1;
            cell.transform = CGAffineTransformIdentity;
        } completion:nil];
    }
}

// Search reads every tab's rows, and a found one brings its tab.
- (NSArray<SGModSection *> *)settingsSections {
    NSMutableArray *all = [NSMutableArray array];
    for (NSArray *sections in _tabs) [all addObjectsFromArray:sections];
    return all.count ? all : [super settingsSections];
}

- (void)revealSettingRow:(SGModRow *)row {
    for (NSUInteger tab = 0; tab < _tabs.count; tab++) {
        for (SGModSection *section in _tabs[tab]) if ([section.rows containsObject:row]) {
            if (self.isViewLoaded) [self open:(AUTuneTab)tab];
            else {
                _tab = (AUTuneTab)tab;
                _headView.tabs.index = (NSInteger)tab;
                _headView.demo.mode = modeOf(_tab);
                [self replaceSettingsSections:_tabs[tab]];
            }
        }
    }
    [super revealSettingRow:row];
}

@end

UIViewController *AUTuningPageAt(AUTuneTab tab) { return [[AUTunePage alloc] initAt:tab]; }
UIViewController *AUTuningPage(void) { return AUTuningPageAt(AUTuneTabMove); }
