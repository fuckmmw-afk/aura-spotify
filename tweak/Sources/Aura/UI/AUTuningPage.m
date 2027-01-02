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

// The row of a number of Core/AUTune's: its slider or its switch, which tells `demo` what it changes and has the real
// covers follow once the hand has stopped. It is found in search by the number's full name as well.
static SGModRow *tune(AUSceneDemo *demo, NSString *name, NSString *title, NSString *subtitle) {
    AUTuneItem *item = itemNamed(name);
    AUTuneEffect effect = item.effect;
    __weak AUSceneDemo *weakDemo = demo;
    if (item.format == AUTuneSwitch) {
        SGModRow *row = item.fallback >= 0.5 ? AURowSwitch(title, subtitle, keyOf(name)) : AURowOption(title, subtitle, keyOf(name));
        row.changed = ^(BOOL on) {
            [weakDemo showTune:name];
            settle(effect);
        };
        row.searchTerms = @[item.title];
        return row;
    }
    SGModRow *row = AURowSlider(title, subtitle, item.minimum, item.maximum, item.step, ^double { return AUTune(name); },
                                ^(double value) {
                                    AUTuneSet(name, value);
                                    [weakDemo showTune:name];
                                    settle(effect);
                                }, ^NSString *(double value) { return AUTuneText(item, value); });
    row.standard = @(item.fallback);
    row.searchTerms = @[item.title];
    return row;
}

SGModRow *AUStrengthRow(AUSceneDemo *demo) {
    __weak AUSceneDemo *weakDemo = demo;
    NSString *(^text)(double) = ^NSString *(double value) { return [NSString stringWithFormat:@"×%.1f", value]; };
    SGModRow *row = AURowSlider(@"Сила движения", nil, 0.3, 3.0, 0.1, ^double { return AUNumber(AUKeyDepthStrength, 1.0); }, ^(double value) {
        AUSetNumber(AUKeyDepthStrength, value);
        [weakDemo showTitle:@"Сила движения" value:text(value)];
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
    return SGCardsRow(@"Характер движения", nil, characterNames(), 4, 1.05,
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

#pragma mark - the pages

static BOOL solid(void) { return AUTuneOn(@"surface"); }

static SGModRow *when(BOOL (^visible)(void), SGModRow *row) {
    row.visible = visible;
    return row;
}

static SGModRow *resetRow(AUSceneDemo *demo, NSArray<NSString *> *names) {
    __weak AUSceneDemo *weakDemo = demo;
    return AURowAction(@"Сбросить", @"Вернуть числа этой страницы к обычным", ^{
        BOOL scene = NO;
        for (NSString *name in names) {
            [NSUserDefaults.standardUserDefaults removeObjectForKey:keyOf(name)];
            scene |= itemNamed(name).effect == AUTuneScene;
        }
        [weakDemo showTitle:@"Сброшено" value:@""];
        settle(scene ? AUTuneScene : AUTuneLive);
    });
}

UIViewController *AUDemoPage(NSString *title, UIView *demo, CGFloat least, NSArray *sections) {
    SGModPage *page = [[SGModPage alloc] initWithTitle:title intro:nil sections:sections footer:nil];
    page.pinnedLeast = least;
    page.pagePinned = demo;
    return page;
}

static const CGFloat kCoverDemo = 220, kCoverLeast = 160, kPhoneDemo = 310, kPhoneLeast = 250;

UIViewController *AUCameraPage(void) {
    AUSceneDemo *demo = [[AUSceneDemo alloc] initWithMode:AUDemoCover height:kCoverDemo];
    BOOL (^whole)(void) = ^BOOL { return solid(); };
    BOOL (^layered)(void) = ^BOOL { return !solid(); };
    return AUDemoPage(@"Камера и глубина", demo, kCoverLeast, @[
        AUSection(nil, @[
            tune(demo, @"swing", @"Поворот", @"Угол камеры, когда телефон наклонён до конца"),
            when(whole, tune(demo, @"solidDepth", @"Глубина", @"Как далеко уходит фон")),
            when(layered, tune(demo, @"deep", @"Глубина", @"Как далеко уходит фон")),
            tune(demo, @"focal", @"Перспектива", @"Меньше — сильнее"),
            tune(demo, @"adaptive", @"Подстройка под обложку", @"Портретам меньше поворота, плоским картинкам меньше объёма"),
        ], nil),
        AUSection(@"Объём объектов", @[
            when(layered, SGDialsRow(nil, nil, @[tune(demo, @"relief", @"Объём", nil), tune(demo, @"reliefFront", @"Вперёд", nil), tune(demo, @"reliefBack", @"Назад", nil)])),
        ], nil),
        AUSection(@"Границы", @[
            tune(demo, @"window", @"Место сцены", @"0% — выходит вперёд, 100% — уходит за обложку"),
            tune(demo, @"zoom", @"Запас края", @"Прячет границу обложки при повороте"),
            tune(demo, @"zFar", @"Предел дали", nil),
            tune(demo, @"zNear", @"Предел близи", nil),
        ], nil),
        AUSection(nil, @[resetRow(demo, @[@"swing", @"deep", @"window", @"focal", @"relief", @"reliefFront", @"reliefBack", @"zFar", @"zNear", @"zoom", @"solidDepth", @"adaptive"])], nil),
    ]);
}

UIViewController *AUTiltPage(void) {
    AUSceneDemo *demo = [[AUSceneDemo alloc] initWithMode:AUDemoCover height:kCoverDemo];
    return AUDemoPage(@"Наклон телефона", demo, kCoverLeast, @[
        AUSection(nil, @[
            tune(demo, @"tiltFull", @"Наклон до конца", @"Меньше — хватает лёгкого движения руки"),
            tune(demo, @"smooth", @"Плавность", nil),
            tune(demo, @"follow", @"Возврат к центру", @"За сколько новое положение руки станет ровным"),
            tune(demo, @"wake", @"Порог движения", @"Меньше — оживает чаще, но греет сильнее"),
        ], nil),
        AUSection(@"Направление", @[
            tune(demo, @"invertX", @"Наоборот влево-вправо", nil),
            tune(demo, @"invertY", @"Наоборот вверх-вниз", nil),
        ], nil),
        AUSection(@"Качество картинки", @[
            tune(demo, @"appFps", @"Кадров в секунду", nil),
            tune(demo, @"appScale", @"Чёткость", @"3 — как экран, 2 — заметно холоднее"),
        ], nil),
        AUSection(nil, @[resetRow(demo, @[@"tiltFull", @"follow", @"smooth", @"wake", @"appFps", @"appScale", @"invertX", @"invertY"])], nil),
    ]);
}

UIViewController *AUScenePage(void) {
    AUSceneDemo *demo = [[AUSceneDemo alloc] initWithMode:AUDemoCover height:kCoverDemo];
    BOOL (^whole)(void) = ^BOOL { return solid(); };
    BOOL (^layered)(void) = ^BOOL { return !solid(); };
    return AUDemoPage(@"Сборка сцены", demo, kCoverLeast, @[
        AUSection(@"Разрывы", @[
            when(whole, tune(demo, @"tear", @"Порог разрыва", @"Меньше — поверхность рвётся чаще")),
            when(whole, tune(demo, @"tearMinLength", @"Короткие разрывы", @"Короче этого сглаживаются")),
            when(whole, tune(demo, @"tearGrow", @"Захват края", nil)),
            when(whole, tune(demo, @"tearBand", @"Ширина щели", nil)),
            when(whole, tune(demo, @"surfaceGrid", @"Плотность сетки", @"Больше — точнее края, но теплее")),
        ], nil),
        AUSection(@"Поиск объектов", @[
            when(layered, tune(demo, @"sam", @"Искать все объекты", @"Каждый предмет отдельным слоем")),
            when(layered, SGStepperRow(tune(demo, @"maxObjects", @"Максимум объектов", nil))),
            when(layered, SGStepperRow(tune(demo, @"visionObjects", @"Люди и главный объект", nil))),
            when(layered, SGStepperRow(tune(demo, @"samGrid", @"Точек поиска", @"Больше — мельче объекты, дольше"))),
            when(layered, tune(demo, @"depthSplit", @"Делить группы", @"Двух людей рядом — на два слоя")),
            when(layered, tune(demo, @"samScore", @"Уверенность", nil)),
            when(layered, tune(demo, @"samStability", @"Стабильность", nil)),
            when(layered, tune(demo, @"samContrast", @"Выступ над фоном", @"0 — брать всё")),
            when(layered, tune(demo, @"samMinArea", @"Самый мелкий", nil)),
            when(layered, tune(demo, @"samMaxArea", @"Самый крупный", nil)),
        ], nil),
        AUSection(@"Края объектов", @[
            when(layered, SGDialsRow(nil, nil, @[tune(demo, @"edgeSoft", @"Мягкость", nil), tune(demo, @"edgePull", @"Подрезка", nil), tune(demo, @"holeGrow", @"Запас", nil)])),
            when(layered, tune(demo, @"reliefSmooth", @"Сглаживание", nil)),
        ], nil),
        AUSection(@"Дорисовка за краем", @[
            SGDialsRow(nil, nil, @[tune(demo, @"extensionTop", @"Вверх", nil), tune(demo, @"extension", @"Вниз", nil), tune(demo, @"floorRise", @"Пол", nil)]),
        ], @"Насколько нейросеть продолжает картинку для Fill и экрана блокировки. «Пол» поднимает её низ к зрителю."),
        AUSection(nil, @[resetRow(demo, @[@"tear", @"tearGrow", @"tearBand", @"tearMinLength", @"surfaceGrid", @"sam", @"maxObjects", @"visionObjects", @"samGrid",
                                          @"depthSplit", @"samScore", @"samStability", @"samContrast", @"samMinArea", @"samMaxArea", @"edgeSoft", @"edgePull",
                                          @"holeGrow", @"reliefSmooth", @"extensionTop", @"extension", @"floorRise"])], nil),
    ]);
}

UIViewController *AUFillPage(void) {
    AUSceneDemo *demo = [[AUSceneDemo alloc] initWithMode:AUDemoFill height:kPhoneDemo];
    return AUDemoPage(@"Настройка Fill", demo, kPhoneLeast, @[
        AUSection(nil, @[
            tune(demo, @"fillCrop", @"Размер обложки", nil),
            tune(demo, @"fillCenter", @"Высота на экране", nil),
        ], nil),
        AUSection(@"Размытие", @[
            SGBandRow(@"Лёгкое", nil, tune(demo, @"blur1From", @"Начало", nil), tune(demo, @"blur1To", @"Полностью", nil), YES),
            SGBandRow(@"Сильное", nil, tune(demo, @"blur2From", @"Начало", nil), tune(demo, @"blur2To", @"Полностью", nil), YES),
            SGDialsRow(@"Сила размытия", nil, @[tune(demo, @"blur1Size", @"Лёгкое", nil), tune(demo, @"blur2Size", @"Сильное", nil), tune(demo, @"topBlurReach", @"Сверху", nil)]),
        ], nil),
        AUSection(@"Переход в цвет плеера", @[
            SGBandRow(@"Затухание", nil, tune(demo, @"fadeFrom", @"Начало", nil), tune(demo, @"fadeTo", @"Конец", nil), NO),
            tune(demo, @"fillShade", @"Затемнение", @"Тень под текстом и кнопками"),
        ], nil),
        AUSection(nil, @[resetRow(demo, @[@"fillCenter", @"fillCrop", @"blur1From", @"blur1To", @"blur1Size", @"blur2From", @"blur2To", @"blur2Size",
                                          @"fadeFrom", @"fadeTo", @"fillShade", @"topBlurReach"])], nil),
    ]);
}

UIViewController *AULockFlightPage(void) {
    AUSceneDemo *demo = [[AUSceneDemo alloc] initWithMode:AUDemoLock height:kPhoneDemo];
    return AUDemoPage(@"Облёт обложки", demo, kPhoneLeast, @[
        AUSection(nil, @[
            tune(demo, @"lockBoost", @"Размах", nil),
            tune(demo, @"loop", @"Длина круга", nil),
            tune(demo, @"orbitX", @"Движение вбок", nil),
            tune(demo, @"orbitY", @"Движение вверх-вниз", nil),
            tune(demo, @"lockCenter", @"Высота на экране", nil),
        ], nil),
        AUSection(@"Низ экрана", @[
            SGBandRow(@"Размытие", nil, tune(demo, @"lockBlurFrom", @"Начало", nil), tune(demo, @"lockBlurTo", @"Полностью", nil), YES),
            SGDialsRow(nil, nil, @[tune(demo, @"lockBlur", @"Размытие", nil), tune(demo, @"lockShade", @"Тень", nil), tune(demo, @"lockShadeHeight", @"Высота тени", nil)]),
        ], nil),
        AUSection(@"Качество видео", @[
            tune(demo, @"fps", @"Кадров в секунду", nil),
            tune(demo, @"lockBitrate", @"Битрейт", @"Мбит/с"),
        ], @"На экране блокировки идёт готовое видео: после правки оно собирается заново несколько секунд."),
        AUSection(nil, @[resetRow(demo, @[@"lockCenter", @"lockBoost", @"orbitX", @"orbitY", @"loop", @"fps", @"lockBlurFrom", @"lockBlurTo", @"lockBlur",
                                          @"lockShade", @"lockShadeHeight", @"lockBitrate"])], nil),
    ]);
}
