// Original Aura contributions © 2026 fuckmmw. See /NOTICE for the GPL v3 §7(b) attribution term.
#import "AULyricPages.h"
#import "Aura/Core/AUCore.h"
#import "Aura/Core/AUHost.h"
#import "Aura/Features/AUCaptions.h"
#import "Aura/Features/AULyricFonts.h"
#import "Aura/Features/AUWordAlign.h"
#import "Aura/UI/AULyricFontPage.h"
#import "Aura/UI/AUTypeLyrics.h"
#import "Core/SGCore.h"
#import "Redesigned/Lyrics/LyricsLook.h"
#import "Redesigned/Lyrics/SGRKaraokeView.h"
#import "Settings/SGModControls.h"
#import "Settings/SGPageStyle.h"
#import "Shared/Lyrics/Lyrics.h"

typedef NS_ENUM(NSInteger, AULyricStyle) { AULyricStyleLines, AULyricStyleTyped, AULyricStylePoster };

static AULyricStyle styleNow(void) {
    return AUFlag(AUKeyPoster) ? AULyricStylePoster : AUEnabled(AUKeyTypeLyrics) ? AULyricStyleTyped : AULyricStyleLines;
}

static void setStyle(AULyricStyle style) {
    AUHostSetSwitch(AUKeyPoster, style == AULyricStylePoster);
    if (style != AULyricStylePoster) AUHostSetSwitch(AUKeyTypeLyrics, style == AULyricStyleTyped);
    AUTypeLyricsReread();
    AUSettingsChanged();
    // The Lyrics page shows or hides the lines' own presets.
    [NSNotificationCenter.defaultCenter postNotificationName:SGRLyricsLookDidChangeNotification object:nil];
}

BOOL SGRLyricsDrawnElsewhere(void) { return styleNow() != AULyricStyleLines; }

#pragma mark - rows

static SGModRow *number(NSString *title, NSString *subtitle, NSString *key, double low, double high, double step, double fallback, NSString *format, double multiplier) {
    SGModRow *row = AURowSlider(title, subtitle, low, high, step, ^double { return AUNumber(key, fallback); }, ^(double value) {
        AUSetNumber(key, value);
        AUTypeLyricsReread();
    }, ^NSString *(double value) { return [NSString stringWithFormat:format, value * multiplier]; });
    row.standard = @(fallback);
    return row;
}

static SGModRow *again(SGModRow *row) {
    row.changed = ^(BOOL on) { AUTypeLyricsReread(); };
    return row;
}

static SGModRow *resetRow(NSArray<NSString *> *keys) {
    return AURowSymbol(AURowAction(@"Сбросить вид", nil, ^{
        for (NSString *key in keys) [NSUserDefaults.standardUserDefaults removeObjectForKey:key];
        AUTypeLyricsReread();
    }), @"arrow.counterclockwise");
}

static SGModRow *when(BOOL (^visible)(void), SGModRow *row) {
    row.visible = visible;
    return row;
}

static UIView *stage(void);

// «Шрифт» of a style: the typeface, its weight, and whether it keeps its own proportions.
static SGModSection *fontSection(NSString *key, NSString *weightKey, NSInteger usual, SGModRow *natural) {
    NSString *(^choice)(void) = ^NSString *{ return [NSUserDefaults.standardUserDefaults stringForKey:key]; };
    SGModRow *font = AURowSymbol(AURowPage(@"Шрифт", ^UIViewController *{ return AULyricFontPage(key, stage()); }), @"textformat");
    font.value = ^NSString *{ return AULyricFontName(choice()); };
    font.searchTerms = @[@"Свой шрифт", @"Добавить шрифт", @"ttf", @"otf"];
    SGModRow *weight = SGSegmentRow(@"Толщина букв", nil, @[@"Тонкие", @"Обычные", @"Жирные", @"Чёрные"], ^NSInteger { return AUInteger(weightKey, usual); }, ^(NSInteger index) {
        SGSetInt(weightKey, index);
        AUTypeLyricsReread();
    });
    return AUSection(@"Шрифт", @[font, when(^BOOL { return AULyricFontWeights(choice()) > 1; }, weight), again(natural)], nil);
}

// The switch or card that hands the colour to the cover: its palette is worked out from then on.
static void coverColorPicked(void) {
    AUTypeLyricsReread();
    AUSettingsChanged();
}

#pragma mark - the styles

static UILabel *line(NSString *text, UIFont *font, CGFloat alpha, CGRect frame) {
    UILabel *label = [[UILabel alloc] initWithFrame:frame];
    label.text = text;
    label.font = font;
    label.textColor = [UIColor colorWithWhite:1 alpha:alpha];
    label.adjustsFontSizeToFitWidth = YES;
    return label;
}

static UIView *stylePicture(NSUInteger index, CGSize size) {
    UIView *view = [[UIView alloc] initWithFrame:(CGRect){CGPointZero, size}];
    view.backgroundColor = index == AULyricStylePoster ? UIColor.blackColor : [UIColor colorWithRed:0.20 green:0.13 blue:0.26 alpha:1];
    CGFloat width = size.width, height = size.height;
    if (index == AULyricStyleLines) {
        UIFont *font = [UIFont systemFontOfSize:15 weight:UIFontWeightBold];
        NSArray *texts = @[@"Ночь тиха", @"Звучит песня", @"Слово к слову", @"До утра"];
        for (NSUInteger i = 0; i < texts.count; i++) {
            [view addSubview:line(texts[i], font, i == 1 ? 1 : i == 2 ? 0.45 : 0.25, CGRectMake(10, height * 0.12 + 23 * (CGFloat)i, width - 18, 20))];
        }
    } else if (index == AULyricStyleTyped) {
        UILabel *typed = line(@"Звучит\nпесн", [UIFont systemFontOfSize:25 weight:UIFontWeightHeavy], 1, CGRectMake(9, height * 0.18, width - 14, height * 0.62));
        typed.numberOfLines = 2;
        typed.layer.shadowColor = [UIColor colorWithRed:0.95 green:0.45 blue:0.6 alpha:1].CGColor;
        typed.layer.shadowOpacity = 0.9;
        typed.layer.shadowRadius = 7;
        typed.layer.shadowOffset = CGSizeZero;
        [view addSubview:typed];
        UIView *cursor = [[UIView alloc] initWithFrame:CGRectMake(9 + ceil([@"песн" sizeWithAttributes:@{NSFontAttributeName: typed.font}].width) + 3, height * 0.5 + 2, 2, 27)];
        cursor.backgroundColor = UIColor.whiteColor;
        [view addSubview:cursor];
        if (SGMenuMotion()) {
            CAKeyframeAnimation *blink = [CAKeyframeAnimation animationWithKeyPath:@"opacity"];
            blink.values = @[@1, @0];
            blink.calculationMode = kCAAnimationDiscrete;
            blink.duration = 1;
            blink.repeatCount = HUGE_VALF;
            blink.removedOnCompletion = NO;
            [cursor.layer addAnimation:blink forKey:@"blink"];
        }
    } else {
        UILabel *word = line(@"ПЕСНЯ", [UIFont systemFontOfSize:26 weight:UIFontWeightBlack], 1, CGRectMake(4, height / 2 - 18, width - 8, 36));
        word.textAlignment = NSTextAlignmentCenter;
        word.textColor = [UIColor colorWithRed:0.93 green:0.12 blue:0.14 alpha:1];
        word.transform = CGAffineTransformMakeScale(0.86, 1.9);
        [view addSubview:word];
    }
    return view;
}

// The lyrics playing in the chosen style, kept under the bar.
@interface AULyricStage : UIView
@end

@implementation AULyricStage {
    UIView *_card;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.backgroundColor = SGPageBackground();
    _card = [UIView new];
    _card.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    _card.backgroundColor = [UIColor colorWithRed:0.16 green:0.11 blue:0.20 alpha:1];
    _card.layer.cornerRadius = 26;
    _card.layer.cornerCurve = kCACornerCurveContinuous;
    _card.clipsToBounds = YES;
    _card.isAccessibilityElement = YES;
    _card.accessibilityLabel = SGL(@"Preview of the lyrics");
    SGRKaraokeView *lines = [[SGRKaraokeView alloc] initWithSampleLines:SGRLyricsSampleLines() length:SGRLyricsSampleLength()];
    lines.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    lines.frame = _card.bounds;
    [_card addSubview:lines];
    [self addSubview:_card];
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    _card.frame = CGRectMake(16, 4, self.bounds.size.width - 32, self.bounds.size.height - 14);
}

@end

static UIView *stage(void) {
    return [[AULyricStage alloc] initWithFrame:CGRectMake(0, 0, 390, 250)];
}

static UIViewController *stylePage(NSString *title, AULyricStyle style, NSArray *sections) {
    // A page found by search may be of the style that is not on: it says so, and turns it on.
    __weak __block SGModPage *weakPage;
    SGModRow *pick = SGButtonRow(@"Включить этот стиль", ^{
        setStyle(style);
        [weakPage refreshVisibility];
    });
    pick.visible = ^BOOL { return styleNow() != style; };
    SGModPage *page = [[SGModPage alloc] initWithTitle:title intro:nil sections:[@[AUSection(nil, @[pick], nil)] arrayByAddingObjectsFromArray:sections] footer:nil];
    weakPage = page;
    page.pinnedLeast = 190;
    page.pagePinned = stage();
    return page;
}

static UIViewController *typedPage(void) {
    SGModRow *fps = SGSegmentRow(@"Частота кадров", nil, @[@"24", @"30", @"60", @"120"], ^NSInteger { return AUInteger(AUKeyTypeLyricsFPS, 2); }, ^(NSInteger index) {
        SGSetInt(AUKeyTypeLyricsFPS, index);
        AUTypeLyricsReread();
    });
    // San Francisco is narrowed and stretched by the dials; another font is left as its maker drew it until told otherwise.
    BOOL (^own)(void) = ^BOOL { return [NSUserDefaults.standardUserDefaults stringForKey:AUKeyTypeLyricsFont].length > 0; };
    BOOL (^shaped)(void) = ^BOOL { return !own() || !AUEnabled(AUKeyTypeLyricsNatural); };
    BOOL (^cover)(void) = ^BOOL { return AUFlag(AUKeyTypeLyricsAuto); };
    SGModRow *(^size)(void) = ^SGModRow *{ return number(@"Размер", nil, AUKeyTypeLyricsSize, 0.5, 1.5, 0.05, 1.0, @"×%.2f", 1); };
    SGModRow *(^glow)(void) = ^SGModRow *{ return number(@"Свечение", nil, AUKeyTypeLyricsGlow, 0, 1, 0.05, 0.35, @"%.0f%%", 100); };
    SGModRow *follow = AURowSymbol(AURowOption(@"Цвет под обложку", @"Буквы сами берут цвет из обложки каждого трека и остаются читаемыми", AUKeyTypeLyricsAuto), @"paintpalette");
    follow.changed = ^(BOOL on) { coverColorPicked(); };
    SGModRow *natural = when(own, AURowSymbol(AURowSwitch(@"Родные пропорции", @"Не сужать и не вытягивать буквы этого шрифта", AUKeyTypeLyricsNatural), @"aspectratio"));
    return stylePage(@"По буквам", AULyricStyleTyped, @[
        fontSection(AUKeyTypeLyricsFont, AUKeyTypeLyricsWeight, 2, natural),
        AUSection(@"Цвет", @[
            follow,
            when(^BOOL { return !cover(); }, SGPadRow(@"Оттенок и свечение", @"Вправо — больше цвета обложки, вниз — ярче свечение",
                     number(@"Цвет обложки", nil, AUKeyTypeLyricsTint, 0, 1, 0.05, 0.5, @"%.0f%%", 100), glow())),
            when(cover, SGDialsRow(nil, nil, @[number(@"Насыщенность", nil, AUKeyTypeLyricsVivid, 0, 1, 0.05, 0.85, @"%.0f%%", 100), glow()])),
        ], nil),
        AUSection(@"Буквы", @[
            when(shaped, SGDialsRow(nil, nil, @[size(),
                                   number(@"Ширина", nil, AUKeyTypeLyricsWidth, 0.6, 1.0, 0.02, 0.80, @"%.0f%%", 100),
                                   number(@"Вытянуть", nil, AUKeyTypeLyricsStretch, 1.0, 1.8, 0.05, 1.3, @"×%.2f", 1)])),
            when(^BOOL { return !shaped(); }, size()),
            AURowSymbol(again(AURowSwitch(@"Курсор", @"Тонкая черта за последней буквой, мигает в паузах", AUKeyTypeLyricsCursor)), @"character.cursor.ibeam"),
        ], nil),
        AUSection(@"Место на экране", @[
            SGDialsRow(nil, nil, @[number(@"Высота блока", nil, AUKeyTypeLyricsBlock, 0.3, 1.2, 0.05, 0.7, @"%.0f%%", 100),
                                   number(@"Интервал", nil, AUKeyTypeLyricsPitch, 0.8, 1.3, 0.01, 0.95, @"%.2f", 1),
                                   number(@"Выше-ниже", nil, AUKeyTypeLyricsLift, -0.3, 0.3, 0.01, 0, @"%+.0f%%", 100)]),
        ], @"Чем выше блок, тем крупнее текст и больше строк."),
        AUSection(@"Движение", @[
            SGDialsRow(nil, nil, @[number(@"Резкость", nil, AUKeyTypeLyricsSnap, 0, 1, 0.05, 0.75, @"%.0f%%", 100),
                                   number(@"Плавание в 3D", nil, AUKeyTypeLyricsMotion, 0, 2, 0.05, 1.0, @"×%.2f", 1),
                                   number(@"Линза", nil, AUKeyTypeLyricsLens, -1, 2, 0.05, 1.0, @"×%.2f", 1)]),
            SGDialsRow(nil, nil, @[number(@"Печать", nil, AUKeyTypeLyricsSpeed, 15, 150, 5, 60, @"%.0f мс", 1),
                                   number(@"Проявление", nil, AUKeyTypeLyricsAppear, 0, 0.4, 0.01, 0.11, @"%.0f мс", 1000),
                                   number(@"Пробелы", nil, AUKeyTypeLyricsGaps, 0, 2, 0.05, 0.8, @"%.2f с", 1)]),
            number(@"Держать строку", @"Сколько спетая строка стоит, если следующая не скоро", AUKeyTypeLyricsHold, 0.5, 15, 0.5, 2.5, @"%.1f с", 1),
            fps,
        ], @"«Печать» — сколько длится одна буква, «Пробелы» — за сколько они раздвигаются. 120 кадров — только на ProMotion."),
        AUSection(nil, @[resetRow(@[AUKeyTypeLyricsSize, AUKeyTypeLyricsWidth, AUKeyTypeLyricsStretch, AUKeyTypeLyricsTint, AUKeyTypeLyricsGlow, AUKeyTypeLyricsCursor,
                                    AUKeyTypeLyricsBlock, AUKeyTypeLyricsPitch, AUKeyTypeLyricsLift, AUKeyTypeLyricsSnap, AUKeyTypeLyricsMotion, AUKeyTypeLyricsLens,
                                    AUKeyTypeLyricsSpeed, AUKeyTypeLyricsAppear, AUKeyTypeLyricsGaps, AUKeyTypeLyricsHold, AUKeyTypeLyricsFPS,
                                    AUKeyTypeLyricsFont, AUKeyTypeLyricsWeight, AUKeyTypeLyricsNatural, AUKeyTypeLyricsAuto, AUKeyTypeLyricsVivid])], nil),
    ]);
}

static UIViewController *posterPage(void) {
    // The cards stand as shown here, the cover's colour first; what is stored is the older order.
    NSArray<NSNumber *> *stored = @[@3, @0, @1, @2];
    NSArray<UIColor *> *colors = @[UIColor.whiteColor, [UIColor colorWithRed:0.93 green:0.12 blue:0.14 alpha:1], UIColor.whiteColor, [UIColor colorWithRed:1 green:0.45 blue:0.72 alpha:1]];
    SGModRow *color = SGCardsRow(@"Цвет букв", nil, @[@"Под обложку", @"Красный", @"Белый", @"Розовый"], CGSizeMake(66, 64), ^UIView *(NSUInteger index, CGSize size) {
        UIView *view = [[UIView alloc] initWithFrame:(CGRect){CGPointZero, size}];
        view.backgroundColor = UIColor.blackColor;
        UILabel *word = line(@"СЛОВО", [UIFont systemFontOfSize:20 weight:UIFontWeightBlack], 1, CGRectMake(4, size.height / 2 - 14, size.width - 8, 28));
        word.textAlignment = NSTextAlignmentCenter;
        word.textColor = colors[index];
        word.transform = CGAffineTransformMakeScale(0.85, 1.6);
        if (!index) {
            CAGradientLayer *cover = [CAGradientLayer layer];
            cover.frame = view.bounds;
            cover.colors = @[(id)[UIColor colorWithRed:1 green:0.62 blue:0.30 alpha:1].CGColor, (id)[UIColor colorWithRed:0.95 green:0.35 blue:0.62 alpha:1].CGColor,
                             (id)[UIColor colorWithRed:0.45 green:0.55 blue:1 alpha:1].CGColor];
            cover.startPoint = CGPointMake(0, 0.5);
            cover.endPoint = CGPointMake(1, 0.5);
            UIView *field = [[UIView alloc] initWithFrame:view.bounds];
            [field.layer addSublayer:cover];
            field.maskView = word;
            [view addSubview:field];
            return view;
        }
        [view addSubview:word];
        return view;
    }, ^NSInteger {
        NSUInteger at = [stored indexOfObject:@(AUInteger(AUKeyPosterColor, 0))];
        return at == NSNotFound ? 1 : (NSInteger)at;
    }, ^(NSInteger index) {
        SGSetInt(AUKeyPosterColor, stored[(NSUInteger)index].integerValue);
        coverColorPicked();
    });
    SGModRow *vivid = when(^BOOL { return AUInteger(AUKeyPosterColor, 0) == 3; },
                           number(@"Насыщенность", @"Буквы берут цвет из обложки каждого трека и остаются читаемыми", AUKeyPosterVivid, 0, 1, 0.05, 0.85, @"%.0f%%", 100));
    BOOL (^stretched)(void) = ^BOOL { return !AUFlag(AUKeyPosterNatural); };
    SGModRow *(^height)(void) = ^SGModRow *{ return number(@"Высота", nil, AUKeyPosterHeight, 0.12, 0.50, 0.01, 0.30, @"%.0f%%", 100); };
    SGModRow *(^lift)(void) = ^SGModRow *{ return number(@"Выше-ниже", nil, AUKeyPosterLift, -0.18, 0.18, 0.01, 0, @"%+.0f%%", 100); };
    SGModRow *natural = AURowSymbol(AURowOption(@"Родные пропорции", @"Не вытягивать буквы вверх", AUKeyPosterNatural), @"aspectratio");
    return stylePage(@"По одному слову", AULyricStylePoster, @[
        fontSection(AUKeyPosterFont, AUKeyPosterWeight, 3, natural),
        AUSection(nil, @[color, vivid], nil),
        AUSection(@"Буквы", @[
            when(stretched, SGDialsRow(nil, nil, @[height(), number(@"Ширина", nil, AUKeyPosterWidth, 0.12, 0.70, 0.01, 0.24, @"%.0f%%", 100), lift()])),
            when(^BOOL { return !stretched(); }, SGDialsRow(nil, nil, @[height(), lift()])),
        ], nil),
        AUSection(@"Появление", @[
            AURowSymbol(again(AURowSwitch(@"Чёрный фон", @"Если выключить, будет видна обложка", AUKeyPosterBlack)), @"rectangle.fill"),
            AURowSymbol(again(AURowSwitch(@"Слово печатается", @"Если выключить, оно появляется сразу целиком", AUKeyPosterBuild)), @"textformat.abc"),
            AURowSymbol(again(AURowSwitch(@"Инверсия в начале строки", @"Первая часть слова на цветной полосе, затем узкие буквы", AUKeyPosterInvert)), @"circle.lefthalf.filled"),
        ], @"Нужен текст с таймингами. При уменьшении движения слова появляются целиком без инверсии."),
        AUSection(nil, @[resetRow(@[AUKeyPosterColor, AUKeyPosterHeight, AUKeyPosterWidth, AUKeyPosterLift, AUKeyPosterBlack, AUKeyPosterBuild, AUKeyPosterInvert,
                                    AUKeyPosterVivid, AUKeyPosterFont, AUKeyPosterWeight, AUKeyPosterNatural])], nil),
    ]);
}

SGModSection *AULyricStyleSection(void) {
    SGModRow *cards = SGCardsRow(@"Стиль текста", nil, @[@"Строками", @"По буквам", @"По одному слову"], CGSizeMake(96, 112),
                                 ^UIView *(NSUInteger index, CGSize size) { return stylePicture(index, size); },
                                 ^NSInteger { return styleNow(); }, ^(NSInteger index) { setStyle(index); });
    // The names of before, on the row that is there whichever style is on.
    cards.searchTerms = [cards.searchTerms arrayByAddingObjectsFromArray:@[@"Обычный", @"Печатная машинка", @"Плакат"]];
    SGModRow *typed = AURowSymbol(AURowPage(@"Шрифт, цвет и движение", ^UIViewController *{ return typedPage(); }), @"character.cursor.ibeam");
    typed.searchChildren = YES;
    typed.visible = ^BOOL { return styleNow() == AULyricStyleTyped; };
    SGModRow *poster = AURowSymbol(AURowPage(@"Шрифт, цвет и размер", ^UIViewController *{ return posterPage(); }), @"textformat.size");
    poster.searchChildren = YES;
    poster.visible = ^BOOL { return styleNow() == AULyricStylePoster; };
    return AUSection(nil, @[cards, typed, poster], nil);
}

#pragma mark - the timing

UIViewController *AULyricTimingPage(void) {
    SGModRow *(^onEar)(SGModRow *) = ^SGModRow *(SGModRow *row) {
        row.waitsOn = AUKeyTypeLyricsEar;
        return row;
    };
    SGModRow *language = SGSegmentRow(@"Язык песни", nil, @[@"Как на iPhone", @"Русский", @"Английский"], ^NSInteger { return AUInteger(AUCaptionLanguage, 0); },
                                      ^(NSInteger index) { SGSetInt(AUCaptionLanguage, index); });
    language.visible = ^BOOL { return AUEnabled(AUCaptionKey); };
    SGModRow *forget = AURowAction(@"Забыть тайминги", @"Все запомненные строки услышатся заново", ^{ AUTypeLyricsForget(); });
    forget.color = UIColor.systemRedColor;
    return AUMakePage(@"Тайминг и распознавание", nil, @[
        AUSection(@"Сдвиг", @[
            SGLyricsDelayRow(),
            onEar(number(@"Сдвиг букв", @"Для стилей «По буквам» и «По одному слову». Плюс, если буквы спешат, минус, если опаздывают", AUKeyTypeLyricsOffset, -400, 400, 10, 0, @"%+.0f мс", 1)),
        ], @"Задержка текста нужна наушникам Bluetooth, которые играют чуть позже. Сдвиг букв правит только тайминг на слух."),
        AUSection(@"Тайминг на слух", @[
            AURowSymbol(AURowSwitch(@"Слушать голос", @"Показывать слоги под голос в пределах строки", AUKeyTypeLyricsEar), @"ear"),
            onEar(AURowSymbol(AURowSwitch(@"Синхронизация по словам", @"Сопоставлять текст с вокалом и запоминать время слов. Точнее со второго прослушивания", AUAlignKey), @"text.word.spacing")),
            onEar(AURowSymbol(AURowSwitch(@"Учиться в фоне", @"Запоминать строки, даже когда текст не открыт", AUKeyTypeLyricsLearn), @"brain")),
            onEar(AURowSymbol(AURowOption(@"Даже при пословном тайминге", @"Обычно, если источник знает время каждого слова, берётся оно", AUKeyTypeLyricsEarWords), @"text.badge.checkmark")),
            onEar(number(@"Чувствительность", @"Больше — слышит больше слогов и шума", AUKeyTypeLyricsSensitivity, 0.5, 2, 0.05, 1.0, @"×%.2f", 1)),
        ], @"Всё считается на телефоне при открытом Spotify, сохраняются только тайминги."),
        AUSection(@"Если текста нет", @[
            AURowSymbol(AURowSwitch(@"Распознавать слова", @"Когда источники не нашли текст, слушать песню и писать его самому", AUCaptionKey), @"waveform"),
            language,
        ], @"Без микрофона и без отправки звука. Слова появляются с задержкой и могут содержать ошибки."),
        AUSection(@"Что услышано", @[
            AURowStat(@"Сейчас", ^NSString *{ return AUTypeLyricsHeard(); }),
            AURowStat(@"Запомнено треков", ^NSString *{ return @(AUTypeLyricsRemembered()).stringValue; }),
            AURowStat(@"Слова с таймингами", ^NSString *{ return AUAlignStatus(); }),
            AURowStat(@"Распознавание", ^NSString *{ return AUCaptionStatus(); }),
            forget,
        ], nil),
    ], nil);
}

#pragma mark - the lock screen

NSArray<SGModRow *> *AUTypeLockRows(void) {
    return @[SGDialsRow(nil, nil, @[
        number(@"Размер", nil, AUKeyTypeLockSize, 0.5, 1.5, 0.05, 1.0, @"×%.2f", 1),
        number(@"Выше-ниже", nil, AUKeyTypeLockLift, -0.3, 0.3, 0.01, 0, @"%+.0f%%", 100),
        number(@"Опережение", nil, AUKeyTypeLockLead, -500, 1500, 50, 350, @"%.0f мс", 1),
    ])];
}
