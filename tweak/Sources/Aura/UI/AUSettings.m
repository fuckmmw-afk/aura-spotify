// Original Aura contributions © 2026 fuckmmw. See /NOTICE for the GPL v3 §7(b) attribution term.
#import "Aura/Core/AULite.h"
#import "AUSettings.h"
#import "Aura/Core/AUCore.h"
#import "Aura/Core/AUModelManager.h"
#import "Aura/Core/AUTune.h"
#import "Aura/Core/AUHost.h"
#import "Aura/Features/AUPipeline.h"
#import "Aura/UI/AULockScreen.h"
#import "Aura/UI/AUTypeLyrics.h"
#import "Aura/UI/AUPlayerFill.h"
#import "Core/SGCore.h"
#import "Redesigned/Player/Player.h"

#define ADD(array, row) do { id _r = (row); if (_r) [(array) addObject:_r]; } while (0)

static SGModRow *modelRow(NSString *modelID, NSString *feature) {
    AUModelManager *models = AUModelManager.shared;
    NSString *subtitle = [NSString stringWithFormat:@"%@ · %@", feature, [models licenseOf:modelID]];
    SGModRow *row = AURowStatAction([models titleOf:modelID], subtitle, ^NSString *{ return [models statusTextOf:modelID]; }, ^{
        [models ensure:modelID];
    });
    return row;
}

// A change shows once the hand has stopped: at once for the look, after a pause for what is made again (scenes, clips).
static void tuneChanged(AUTuneEffect effect) {
    static NSUInteger generation;
    NSUInteger mine = ++generation;
    double delay = effect == AUTuneLive ? 0.3 : 1.5;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (mine == generation) AUSettingsChanged();
    });
}

UIViewController *AUTuningPage(void) {
    NSMutableArray *sections = [NSMutableArray array];
    for (AUTuneSection *tuneSection in AUTuneSections()) {
        NSMutableArray *rows = [NSMutableArray array];
        for (AUTuneItem *item in tuneSection.items) {
            NSString *name = item.name;
            AUTuneEffect effect = item.effect;
            if (item.format == AUTuneSwitch) {
                NSString *key = [@"aura.t." stringByAppendingString:name];
                SGModRow *row = item.fallback >= 0.5 ? AURowSwitch(item.title, item.subtitle, key) : AURowOption(item.title, item.subtitle, key);
                row.changed = ^(BOOL on) { tuneChanged(effect); };
                ADD(rows, row);
                continue;
            }
            NSString *subtitle = [NSString stringWithFormat:@"%@%@по умолчанию %@", item.subtitle ?: @"", item.subtitle ? @" · " : @"",
                                  AUTuneText(item, item.fallback)];
            SGModRow *row = AURowSlider(item.title, subtitle, item.minimum, item.maximum, item.step,
                                        ^double { return AUTune(name); },
                                        ^(double value) {
                                            AUTuneSet(name, value);
                                            tuneChanged(effect);
                                        },
                                        ^NSString *(double value) { return AUTuneText(item, value); });
            ADD(rows, row);
        }
        ADD(sections, AUSection(tuneSection.title, rows, tuneSection.footer));
    }
    NSMutableArray *reset = [NSMutableArray array];
    SGModRow *resetRow = AURowAction(@"Сбросить всё", @"Все числа этой страницы — к значениям по умолчанию", ^{
        AUTuneResetAll();
        tuneChanged(AUTuneScene);
    });
    resetRow.color = UIColor.systemRedColor;
    ADD(reset, resetRow);
    ADD(sections, AUSection(nil, reset, @"Ползунок «Сила параллакса» в разделе «Живые обложки» умножает размах поворота в плеере и на экране блокировки."));
    return AUMakePage(@"Тонкая настройка", nil, sections, nil);
}

// The Fill switch is the Player page's background choice: off goes back to what was there before it.
#define kBeforeFill @"aura.fill.before"

static void setFill(BOOL on) {
    if (on == (SGRPlayerBackground() == SGRPlayerBackgroundFill)) return;
    if (on) {
        [NSUserDefaults.standardUserDefaults setInteger:SGRPlayerBackground() forKey:kBeforeFill];
        SGSetInt(SGRKeyPlayerBackground, SGRPlayerBackgroundFill);
    } else {
        NSInteger before = AUInteger(kBeforeFill, SGRPlayerBackgroundAnimated);
        SGSetInt(SGRKeyPlayerBackground, before == SGRPlayerBackgroundFill ? SGRPlayerBackgroundAnimated : before);
    }
    SGRPlayerBackgroundChanged();
}

static NSMutableArray *effectSections(void) {
    NSMutableArray *sections = [NSMutableArray array];
    NSMutableArray *notes = [NSMutableArray array];
    if (!AUHostRedesigned()) {
        SGModRow *warning = AURowAction(@"Нужен новый интерфейс", @"Включи «Обновлённый интерфейс» и перезапусти Spotify.", ^{});
        warning.color = UIColor.systemOrangeColor;
        ADD(notes, AURowSymbol(warning, @"exclamationmark.triangle.fill"));
    }
    if (AUHostOldAuraLoaded()) {
        SGModRow *warning = AURowAction(@"Удали старый твик Aura", @"Он подписан вместе с этим. Встроенные эффекты выключены, чтобы не рисовать всё дважды", ^{});
        warning.color = UIColor.systemOrangeColor;
        ADD(notes, AURowSymbol(warning, @"exclamationmark.triangle.fill"));
    }
    if (notes.count) ADD(sections, AUSection(nil, notes, nil));

    return sections;
}

UIViewController *AUDepthPage(void) {
    NSMutableArray *sections = effectSections();
    NSMutableArray *cover = [NSMutableArray array];
    SGModRow *depth = AURowSwitch(@"Живые обложки", @"3D-сцена: объекты обложки целыми слоями над дорисованным фоном, движутся от гироскопа", AUKeyDepth);
    depth.changed = ^(BOOL on) { AUSettingsChanged(); };
    ADD(cover, AURowSymbol(depth, @"cube.transparent"));
    SGModRow *mode = AURowChoice(@"Метод параллакса", nil, AUKeyMotionMode, @[@"3D-сцена", @"Упрощённый (одним слоем)"], 0);
    mode.chosen = ^(NSInteger index) { AUSettingsChanged(); };
    ADD(cover, AURowSymbol(mode, @"square.3.layers.3d"));
    ADD(cover, AURowSlider(@"Сила параллакса", nil, 0.3, 3.0, 0.1, ^double { return AUNumber(AUKeyDepthStrength, 1.0); },
                           ^(double value) { AUSetNumber(AUKeyDepthStrength, value); },
                           ^NSString *(double value) { return [NSString stringWithFormat:@"×%.1f", value]; }));
    SGModRow *cutout = AURowOption(@"Артист из обложки", @"Объекты чуть крупнее и выходят за рамку обложки", AUKeyPopOut);
    cutout.changed = ^(BOOL on) { AUSettingsChanged(); };
    ADD(cover, AURowSymbol(cutout, @"person.crop.rectangle.stack"));
    SGModRow *people = AURowOption(@"Только люди", @"Отдельными слоями только люди, остальное остаётся фоном", AUKeyScenePeopleOnly);
    people.changed = ^(BOOL on) { AUSettingsChanged(); };
    ADD(cover, people);
    ADD(sections, AUSection(@"Обложка", cover, @"Переключатели работают сразу."));
    return AUMakePage(@"Живые обложки", nil, sections, nil);
}

UIViewController *AUUpscalePage(void) {
    NSMutableArray *sections = effectSections();
    SGModRow *upscale = AURowSwitch(@"Апскейл обложек", @"Обложки меньше 600 px дотягиваются нейросетью", AUKeyUpscale);
    upscale.changed = ^(BOOL on) { AUSettingsChanged(); };
    ADD(sections, AUSection(nil, @[upscale], nil));
    return AUMakePage(@"Апскейл обложек", nil, sections, nil);
}

UIViewController *AUFillPage(void) {
    NSMutableArray *sections = effectSections();
    NSMutableArray *fill = [NSMutableArray array];
    SGModRow *fillOn = SGSegmentRow(@"Обложка в плеере", nil, @[@"Обычная", @"Fill"],
                                    ^NSInteger { return SGRPlayerBackground() == SGRPlayerBackgroundFill ? 1 : 0; },
                                    ^(NSInteger index) { setFill(index == 1); });
    ADD(fill, fillOn);
    SGModRow *animated = AURowOption(@"Уступать анимированной обложке", @"Если у трека есть Canvas или живая обложка Apple Music — показывать её вместо Fill", AUKeyFillAnimated);
    animated.changed = ^(BOOL on) { SGRPlayerBackgroundChanged(); };
    ADD(fill, AURowSymbol(animated, @"play.rectangle.on.rectangle"));
    ADD(sections, AUSection(@"Fill", fill, @"Fill: обложка во всю ширину экрана, вокруг неё — продолжение, дорисованное нейросетью, снизу она тает в цвет плеера. "
                                            @"Выбирается и на странице «Плеер», и в меню ⋯ плеера. Положение, размер, размытие и затемнение — в «Тонкой настройке»."));
    return AUMakePage(@"Полноэкранная обложка", nil, sections, nil);
}

UIViewController *AUThemePage(void) {
    NSMutableArray *sections = effectSections();
    NSMutableArray *look = [NSMutableArray array];
    SGModRow *theme = AURowSwitch(@"Тема под трек", @"Кнопки, ползунок и стекло перетекают в цвета обложки", AUKeyTheme);
    theme.changed = ^(BOOL on) {
        if (on && !AUHostFollowsCover()) AUHostSetSwitch(AUHostKeyFollowsCover, YES);
        AUSettingsChanged();
    };
    ADD(look, AURowSymbol(theme, @"paintpalette.fill"));
    SGModRow *scope = AURowChoice(@"Где красить стекло", nil, AUKeyThemeScope, @[@"Везде", @"Только в плеере"], 0);
    scope.chosen = ^(NSInteger index) { AUSettingsChanged(); };
    ADD(look, scope);
    ADD(look, AURowSlider(@"Сила тинта", nil, 0.1, 0.6, 0.02, ^double { return AUNumber(AUKeyThemeStrength, 0.32); },
                          ^(double value) { AUSetNumber(AUKeyThemeStrength, value); },
                          ^NSString *(double value) { return [NSString stringWithFormat:@"%.0f%%", value * 100]; }));
    ADD(sections, AUSection(@"Цвет", look, @"Кнопки красит «По обложке» на странице «Плеер»: тема включает его сама, он вступает после перезапуска. "
                                            @"Стекло — только те панели, которые iOS рисует как Liquid Glass."));
    return AUMakePage(@"Тема под трек", nil, sections, nil);
}

UIViewController *AUArtworkPage(void) {
    NSMutableArray *sections = effectSections();
    NSMutableArray *lock = [NSMutableArray array];
    SGModRow *lockRow = AURowChoice(@"Обложка на экране блокировки", nil, AUKeyLockScreen, @[@"3D-облёт", @"Растянуть", @"Выкл"], 0);
    lockRow.chosen = ^(NSInteger index) { AUSettingsChanged(); };
    ADD(lock, AURowSymbol(lockRow, @"lock.iphone"));
    SGModRow *clipFirst = AURowSwitch(@"Сначала анимированная обложка", @"Если у трека есть Canvas или живая обложка Apple Music — она, а облёт для остальных", AUKeyLockClipFirst);
    clipFirst.changed = ^(BOOL on) { AUSettingsChanged(); };
    ADD(lock, AURowSymbol(clipFirst, @"play.rectangle.fill"));
    ADD(sections, AUSection(@"Экран блокировки", lock, @"iOS 26+. «3D-облёт» — зацикленное видео: камера медленно ходит над картой глубины, артист впереди (гироскопа на экране блокировки нет). "
                                                        @"Если на странице «Экран блокировки» выбран текст песни, он главнее."));
    return AUMakePage(@"Обложка экрана блокировки", nil, sections, nil);
}

UIViewController *AULockTypePage(void) {
    NSMutableArray *sections = effectSections();
    ADD(sections, AUSection(nil, AUTypeLockRows(), nil));
    return AUMakePage(@"Текст экрана блокировки", nil, sections, nil);
}

UIViewController *AUModelsPage(void) {
    NSMutableArray *sections = effectSections();
    NSMutableArray *models = [NSMutableArray array];
    ADD(models, modelRow(AUModelDepth, @"глубина"));
    ADD(models, modelRow(AUModelUpscale, @"апскейл"));
    ADD(models, modelRow(AUModelInpaint, @"дорисовка фона"));
    ADD(models, modelRow(AUModelOutpaint, @"картинка над и под обложкой"));
    ADD(models, modelRow(AUModelSamEncoder, @"все объекты"));
    ADD(models, modelRow(AUModelSamPrompt, @"все объекты"));
    ADD(models, modelRow(AUModelSamDecoder, @"все объекты"));
    ADD(models, AURowStat(@"Vision · маска человека", ^NSString *{ return @"системная · 0 МБ"; }));
    ADD(models, AURowStat(@"Палитра · k-means (vDSP)", ^NSString *{ return @"без нейросети · 0 МБ"; }));
    ADD(sections, AUSection(@"Модели", models, @"Модели качаются с сервера при первой нужде (тап по строке — скачать сейчас), один раз компилируются на телефоне и лежат в Application Support. В памяти — только пока нужны."));
    return AUMakePage(@"Модели", nil, sections, @"Depth Anything V2 — Apache-2.0, Real-ESRGAN — BSD-3-Clause, Big-LaMa — Apache-2.0, MI-GAN — MIT, SAM 2.1 — Apache-2.0.");
}

UIViewController *AUCachePage(void) {
    NSMutableArray *sections = effectSections();
    NSMutableArray *cache = [NSMutableArray array];
    ADD(cache, AURowStat(@"Кеш обложек", ^NSString *{ return AUBytes([AUPipeline.shared cacheBytes]); }));
    ADD(cache, AURowAction(@"Очистить кеш", @"Глубина, маски, палитры и апскейлы посчитаются заново", ^{ [AUPipeline.shared clearCache]; }));
    SGModRow *drop = AURowAction(@"Удалить модели", @"Скачаются снова, когда понадобятся", ^{ [AUModelManager.shared deleteAll]; });
    drop.color = UIColor.systemRedColor;
    ADD(cache, drop);
    ADD(sections, AUSection(@"Кеш", cache, nil));
    return AUMakePage(@"Кеш", nil, sections, nil);
}

UIViewController *AUDiagnosticsPage(void) {
    NSMutableArray *sections = effectSections();
    NSMutableArray *stats = [NSMutableArray array];
    SGModRow *lite = AURowOption(@"Лёгкий режим", [NSString stringWithFormat:@"Для айфонов с 4 ГБ: пока Spotify в фоне — ни моделей, ни 3D-облёта, ни машинки на экране блокировки (там обложка без движения), модели выгружаются; всё тяжёлое — когда приложение открыто. Сам включается на телефонах меньше 6 ГБ (здесь %.1f ГБ)", NSProcessInfo.processInfo.physicalMemory / 1e9], AUKeyLite);
    lite.changed = ^(BOOL on) { AUSettingsChanged(); };
    ADD(stats, AURowSymbol(lite, @"leaf.fill"));
    SGModRow *thermal = AURowOption(@"Пауза при перегреве", @"При «горячем» телефоне оставлять только палитру", AUKeyThermalPause);
    thermal.changed = ^(BOOL on) {
        [NSNotificationCenter.defaultCenter postNotificationName:AUThrottleDidChangeNotification object:nil];
        AUSettingsChanged();
    };
    ADD(stats, AURowSymbol(thermal, @"thermometer.medium"));
    ADD(stats, AURowStat(@"Обложка → эффекты", ^NSString *{ return AUStatText(@"shown"); }));
    ADD(stats, AURowStat(@"Палитра", ^NSString *{ return AUStatText(@"palette"); }));
    ADD(stats, AURowStat(@"Глубина", ^NSString *{ return AUStatText(@"depth"); }));
    ADD(stats, AURowStat(@"Сцена (объекты + дорисовка)", ^NSString *{ return AUStatText(@"scene"); }));
    ADD(stats, AURowStat(@"Из них дорисовка LaMa", ^NSString *{ return AUStatText(@"inpaint"); }));
    ADD(stats, AURowStat(@"Апскейл", ^NSString *{ return AUStatText(@"upscale"); }));
    ADD(stats, AURowStat(@"Загрузка модели глубины", ^NSString *{ return AUStatText(@"load." AUModelDepth); }));
    ADD(stats, AURowStat(@"Память Spotify", ^NSString *{ return [NSString stringWithFormat:@"%@ (пик %@)", AUBytes(AUFootprint()), AUBytes(AUPeakFootprint())]; }));
    ADD(stats, AURowStat(@"Свободно до лимита iOS", ^NSString *{ return AUBytes(AUAvailableMemory()); }));
    ADD(stats, AURowStat(@"Температура", ^NSString *{ return AUThermalName(); }));
    ADD(sections, AUSection(@"Нагрузка и диагностика", stats, @"Журнал эффектов идёт в общий лог Aura: он уходит вместе с отчётом (коснуться экрана тремя пальцами)."));
    return AUMakePage(@"Нагрузка и диагностика", nil, sections, nil);
}
