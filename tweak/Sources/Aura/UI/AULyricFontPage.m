// Original Aura contributions © 2026 fuckmmw. See /NOTICE for the GPL v3 §7(b) attribution term.
#import "AULyricFontPage.h"
#import "Aura/Core/AUCore.h"
#import "Aura/Features/AULyricFonts.h"
#import "Aura/UI/AUTypeLyrics.h"
#import "Settings/SGPage.h"
#import "Settings/SGPageStyle.h"
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

typedef NS_ENUM(NSInteger, AUFontSection) { AUFontOwn, AUFontSystem, AUFontPhone, AUFontSections };

@interface AULyricFontPageController : SGPage <UIDocumentPickerDelegate>
@end

@implementation AULyricFontPageController {
    NSString *_key;
    NSArray<NSString *> *_own, *_system, *_phone;
    NSMutableDictionary<NSString *, UIFont *> *_previews;
    NSMutableDictionary<NSString *, NSNumber *> *_russian;
    UIView *_footer;
}

- (instancetype)initWithKey:(NSString *)key stage:(UIView *)stage {
    if (!(self = [super initWithStyle:UITableViewStyleInsetGrouped])) return nil;
    self.title = @"Шрифт";
    _key = [key copy];
    _own = AULyricFontOwnChoices();
    _system = AULyricFontSystemChoices();
    _phone = AULyricFontPhoneChoices();
    _previews = [NSMutableDictionary dictionary];
    _russian = [NSMutableDictionary dictionary];
    self.pinnedLeast = 190;
    self.pagePinned = stage;
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    _footer = SGNote(@"Подойдут файлы .ttf, .otf и .ttc. Если у шрифта несколько толщин, выберите все его файлы сразу. Свой шрифт удаляется смахиванием влево.");
    self.tableView.tableFooterView = _footer;
}

- (void)viewWillLayoutSubviews {
    [super viewWillLayoutSubviews];
    SGFitNote(self.tableView, _footer, 8, 24);
}

- (NSString *)chosen {
    return [NSUserDefaults.standardUserDefaults stringForKey:_key] ?: @"";
}

- (void)choose:(NSString *)choice {
    if (![self.chosen isEqualToString:choice]) [NSUserDefaults.standardUserDefaults setObject:choice forKey:_key];
    AUTypeLyricsReread();
    [self.tableView reloadData];
}

- (NSArray<NSString *> *)choicesIn:(NSInteger)section {
    return section == AUFontOwn ? _own : section == AUFontSystem ? _system : _phone;
}

// «Добавить шрифт» stands after the user's own.
- (NSString *)choiceAt:(NSIndexPath *)path {
    NSArray<NSString *> *choices = [self choicesIn:path.section];
    return path.row < (NSInteger)choices.count ? choices[(NSUInteger)path.row] : nil;
}

- (UIFont *)previewOf:(NSString *)choice {
    UIFont *kept = _previews[choice];
    if (kept) return kept;
    UIFont *font = CFBridgingRelease(AULyricFontCreate(AULyricFontHandle(choice, 1), 18, NULL, YES));
    if (font) _previews[choice] = font;
    return font;
}

- (BOOL)russian:(NSString *)choice {
    NSNumber *kept = _russian[choice];
    if (!kept) _russian[choice] = kept = @(AULyricFontHasCyrillic(choice));
    return kept.boolValue;
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)table {
    return AUFontSections;
}

- (NSInteger)tableView:(UITableView *)table numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)[self choicesIn:section].count + (section == AUFontOwn ? 1 : 0);
}

- (UIView *)tableView:(UITableView *)table viewForHeaderInSection:(NSInteger)section {
    return SGSectionHeader(table, section == AUFontOwn ? @"Мои шрифты" : section == AUFontSystem ? @"Системные" : @"На этом iPhone");
}

- (CGFloat)tableView:(UITableView *)table heightForHeaderInSection:(NSInteger)section {
    return SGSectionHeaderHeight();
}

- (UITableViewCell *)tableView:(UITableView *)table cellForRowAtIndexPath:(NSIndexPath *)path {
    UITableViewCell *cell = SGDequeueCell(table, @"font");
    NSString *choice = [self choiceAt:path];
    cell.accessibilityTraits = UIAccessibilityTraitButton;
    if (!choice) {
        SGFillCell(cell, @"Добавить шрифт", @"Из приложения «Файлы»", nil, @"plus");
        cell.selectionStyle = UITableViewCellSelectionStyleDefault;
        return cell;
    }
    SGFillCell(cell, AULyricFontName(choice), [self russian:choice] ? nil : @"Без русских букв: их нарисует другой шрифт", nil, nil);
    UIListContentConfiguration *content = (UIListContentConfiguration *)cell.contentConfiguration;
    UIFont *font = [self previewOf:choice];
    if (font) content.textProperties.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleBody] scaledFontForFont:font maximumPointSize:30];
    cell.contentConfiguration = content;
    cell.selectionStyle = UITableViewCellSelectionStyleDefault;
    if ([choice isEqualToString:self.chosen]) {
        UIImageView *tick = SGSymbolView(@"checkmark", 13, UIImageSymbolWeightSemibold, 16);
        tick.tintColor = SGAccentMark();
        cell.accessoryView = tick;
        cell.accessibilityTraits |= UIAccessibilityTraitSelected;
    }
    return cell;
}

- (void)tableView:(UITableView *)table didSelectRowAtIndexPath:(NSIndexPath *)path {
    [table deselectRowAtIndexPath:path animated:YES];
    SGMenuTap();
    NSString *choice = [self choiceAt:path];
    if (choice) return [self choose:choice];
    UIDocumentPickerViewController *picker = [[UIDocumentPickerViewController alloc] initForOpeningContentTypes:@[UTTypeFont] asCopy:YES];
    picker.delegate = self;
    picker.allowsMultipleSelection = YES;
    [self presentViewController:picker animated:YES completion:nil];
}

- (void)documentPicker:(UIDocumentPickerViewController *)picker didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    if (!urls.count) return;
    NSUInteger refused = 0;
    NSArray<NSString *> *brought = AULyricFontImport(urls, &refused);
    _own = AULyricFontOwnChoices();
    [_previews removeAllObjects];
    [_russian removeAllObjects];
    if (brought.count) [self choose:brought.firstObject];
    else [self.tableView reloadData];
    if (!refused) return;
    // The alert waits for the picker to be gone, or it has nothing to present over.
    NSString *message = brought.count ? [NSString stringWithFormat:@"Не подошло файлов: %lu. Остальные добавлены.", (unsigned long)refused]
                                      : @"В этих файлах нет шрифта. Нужен .ttf, .otf или .ttc.";
    dispatch_async(dispatch_get_main_queue(), ^{
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Шрифт не добавлен" message:message preferredStyle:UIAlertControllerStyleAlert];
        if (brought.count) alert.title = @"Добавлены не все шрифты";
        [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:nil]];
        [SGTopController() presentViewController:alert animated:YES completion:nil];
    });
}

- (UISwipeActionsConfiguration *)tableView:(UITableView *)table trailingSwipeActionsConfigurationForRowAtIndexPath:(NSIndexPath *)path {
    NSString *choice = path.section == AUFontOwn ? [self choiceAt:path] : nil;
    if (!choice) return nil;
    UIContextualAction *delete = [UIContextualAction contextualActionWithStyle:UIContextualActionStyleDestructive title:@"Удалить"
        handler:^(UIContextualAction *action, UIView *view, void (^done)(BOOL)) {
            AULyricFontDelete(choice);
            self->_own = AULyricFontOwnChoices();
            [self->_previews removeAllObjects];
            // Either style may have been set in it: San Francisco again.
            for (NSString *key in @[AUKeyTypeLyricsFont, AUKeyPosterFont]) {
                if ([[NSUserDefaults.standardUserDefaults stringForKey:key] isEqualToString:choice]) [NSUserDefaults.standardUserDefaults removeObjectForKey:key];
            }
            done(YES);
            AUTypeLyricsReread();
            [self.tableView reloadData];
        }];
    delete.image = [UIImage systemImageNamed:@"trash"];
    return [UISwipeActionsConfiguration configurationWithActions:@[delete]];
}

- (BOOL)tableView:(UITableView *)table canEditRowAtIndexPath:(NSIndexPath *)path {
    return path.section == AUFontOwn && [self choiceAt:path] != nil;
}

@end

UIViewController *AULyricFontPage(NSString *key, UIView *stage) {
    return [[AULyricFontPageController alloc] initWithKey:key stage:stage];
}
