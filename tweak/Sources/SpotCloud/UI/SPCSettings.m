// Original Aura contributions © 2026 fuckmmw. See /NOTICE for the GPL v3 §7(b) attribution term.
// SoundCloud's page of Mod Settings (App/ModSettings.x).
#import "SpotCloud/SpotCloud.h"
#import "SpotCloud/Core/SPCFeatures.h"
#import "SpotCloud/Library/SPCEsperanto.h"
#import "SpotCloud/Library/SPCLibrary.h"
#import "SpotCloud/SoundCloud/SPCClient.h"
#import "Aura/Core/AUHost.h"
#import "Core/SGCore.h"
#import "Settings/SGPageStyle.h"

static NSString *stored(NSString *key) {
    return [NSUserDefaults.standardUserDefaults stringForKey:key];
}

static void ask(NSString *title, NSString *message, NSString *key, BOOL secret) {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.text = stored(key);
        field.secureTextEntry = secret;
        field.clearButtonMode = UITextFieldViewModeWhileEditing;
        field.autocorrectionType = UITextAutocorrectionTypeNo;
        field.autocapitalizationType = UITextAutocapitalizationTypeNone;
    }];
    __weak UIAlertController *weakAlert = alert;
    [alert addAction:[UIAlertAction actionWithTitle:@"Отмена" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Сохранить" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        NSString *text = [weakAlert.textFields.firstObject.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (text.length) [NSUserDefaults.standardUserDefaults setObject:text forKey:key];
        else [NSUserDefaults.standardUserDefaults removeObjectForKey:key];
        SPCToast(text.length ? @"Сохранено" : @"Очищено");
    }]];
    [SGTopController() presentViewController:alert animated:YES completion:nil];
}

static void checkConnection(void) {
    SPCToast(@"Проверяю SoundCloud…");
    NSDate *asked = [NSDate date];
    [SPCClient.shared searchTracks:@"music" limit:5 completion:^(NSArray<SPCTrack *> *tracks, NSError *error) {
        SPCToast(error ? [NSString stringWithFormat:@"SoundCloud не открывается: %@\nПопробуй включить VPN", error.localizedDescription]
                       : [NSString stringWithFormat:@"SoundCloud отвечает, %.1f с", -asked.timeIntervalSinceNow]);
    }];
}

// A feature's switch: its crash guard's count goes with the switch.
static SGModRow *feature(NSString *title, NSString *subtitle, SPCFeature which, BOOL on) {
    NSString *key = [@"spotcloud.feature." stringByAppendingString:SPCFeatureName(which)];
    SGModRow *row = on ? AURowSwitch(title, subtitle, key) : AURowOption(title, subtitle, key);
    row.changed = ^(BOOL now) { SPCFeatureSetEnabled(which, now); };
    return row;
}

UIViewController *SPCSettingsPage(void) {
    NSMutableArray *sections = [NSMutableArray array];
    if (SPCStandaloneLoaded()) {
        SGModRow *warning = AURowAction(@"Удали отдельный твик SpotCloud", @"Он подписан вместе с этим. Встроенный SoundCloud выключен, чтобы они не мешали друг другу", ^{});
        warning.color = UIColor.systemOrangeColor;
        [sections addObject:AUSection(nil, @[AURowSymbol(warning, @"exclamationmark.triangle.fill")], nil)];
    }
    [sections addObject:AUSection(nil, @[
        AURowSymbol(AURowSwitch(@"SoundCloud в Spotify", nil, SPCKeyOn), @"cloud.fill"),
    ], @"Вступает после перезапуска Spotify.")];

    SGModRow *tabs = AURowSwitch(@"Вкладки под строкой поиска", @"Spotify и SoundCloud. Вступает после перезапуска", SPCKeyTabs);
    tabs.waitsOn = SPCKeyOn;
    SGModRow *first = AURowChoice(@"Открывать поиск на", nil, SPCKeyFirstTab, @[@"Spotify", @"SoundCloud", @"Последней вкладке"], 0);
    first.waitsOn = SPCKeyTabs;
    SGModRow *merge = AURowSwitch(@"Склеивать дубли", @"Один и тот же трек, залитый несколько раз, показывать один раз", SPCKeyMerge);
    merge.waitsOn = SPCKeyOn;
    [sections addObject:AUSection(@"Поиск", @[AURowSymbol(tabs, @"rectangle.split.2x1"), first, merge],
                                  @"Тап по треку включает его, свайп вправо ставит в очередь, долгое нажатие открывает меню.")];

    SGModRow *mix = feature(@"Подмешивать в поиск Spotify", @"Треки SoundCloud прямо среди результатов Spotify, с пометкой (SC)", SPCFeatureSearch, NO);
    mix.waitsOn = SPCKeyOn;
    SGModRow *suggestions = AURowSwitch(@"И в подсказки", @"Пока печатаешь запрос", SPCSuggestionsKey);
    suggestions.waitsOn = mix.key;
    SGModRow *count = AURowSlider(@"Сколько треков", nil, 1, 20, 1, ^double { return SGInt(SPCSearchCountKey, 0) ?: 6; },
                                  ^(double value) { SGSetInt(SPCSearchCountKey, (NSInteger)value); },
                                  ^NSString *(double value) { return [NSString stringWithFormat:@"%.0f", value]; });
    count.waitsOn = mix.key;
    [sections addObject:AUSection(@"Вместе со Spotify", @[mix, suggestions, count], @"Выключено: вкладка Spotify показывает обычный поиск. Работает со следующего запроса.")];

    SGModRow *playback = feature(@"Воспроизведение", @"Через плеер Spotify, как локальные файлы. Вступает после перезапуска", SPCFeaturePlayback, YES);
    playback.waitsOn = SPCKeyOn;
    SGModRow *ahead = feature(@"Загружать очередь заранее", @"Треки SoundCloud из очереди качаются до своей очереди", SPCFeaturePrefetch, YES);
    ahead.waitsOn = playback.key;
    [sections addObject:AUSection(@"Плеер", @[
        AURowSymbol(playback, @"play.fill"), ahead,
        AURowStat(@"Связь с плеером Spotify", ^NSString *{ return !SPCRunning() ? @"выключено" : SPCEsperantoReady() ? @"есть" : @"ещё нет"; }),
    ], nil)];

    SGModRow *limit = AURowSlider(@"Лимит", nil, 256, 8192, 256, ^double { return SGInt(SPCCacheLimitKey, 0) ?: 1024; },
                                  ^(double value) { SGSetInt(SPCCacheLimitKey, (NSInteger)value); },
                                  ^NSString *(double value) { return [NSString stringWithFormat:@"%.2g ГБ", value / 1024]; });
    SGModRow *clear = AURowAction(@"Удалить скачанные треки", @"Скачаются снова, когда включишь", ^{
        [SPCLibrary.shared removeAllFiles];
        SPCToast(@"Скачанные треки удалены");
    });
    clear.color = UIColor.systemRedColor;
    [sections addObject:AUSection(@"Скачанные треки", @[
        AURowStat(@"Занято", ^NSString *{ return [NSByteCountFormatter stringFromByteCount:(long long)SPCLibrary.shared.cachedBytes countStyle:NSByteCountFormatterCountStyleFile]; }),
        limit, clear,
    ], @"Лежат в «Файлах» в папке Spotify → SoundCloud. Сверх лимита удаляются те, что давно не играли.")];

    [sections addObject:AUSection(@"Доступ", @[
        AURowSymbol(AURowAction(@"Проверить SoundCloud", nil, ^{ checkConnection(); }), @"antenna.radiowaves.left.and.right"),
        AURowStatAction(@"client_id", @"Находится сам. Тап — найти заново", ^NSString *{ return stored(SPCClientIDKey).length ? @"есть" : @"нет"; }, ^{
            [SPCClient.shared refreshClientID:^(NSString *clientID, NSError *error) {
                SPCToast(clientID ? @"client_id обновлён" : [NSString stringWithFormat:@"Не получилось: %@", error.localizedDescription]);
            }];
        }),
        AURowAction(@"Вписать client_id вручную", nil, ^{ ask(@"client_id", @"Пусто — находить самому", SPCClientIDKey, NO); }),
        AURowStatAction(@"oauth_token", @"Необязательно: твой аккаунт SoundCloud", ^NSString *{ return stored(SPCOAuthTokenKey).length ? @"есть" : @"нет"; },
                        ^{ ask(@"oauth_token", @"Хранится только на этом телефоне", SPCOAuthTokenKey, YES); }),
    ], @"В некоторых странах, в том числе в России, SoundCloud открывается только через VPN.")];
    return AUMakePage(@"SoundCloud", nil, sections, nil);
}
