#import "ModSearchPage.h"
#import "Core/SGCore.h"
#import "Settings/SGPageStyle.h"

static const CGFloat kSearchHeight = 42;

// The field under the page's title: a capsule off the page's ground, and Cancel beside it while it is typed in.
@interface SGModSearchHeader : UIView
@property (nonatomic, strong, readonly) UITextField *field;
@property (nonatomic, strong, readonly) UIButton *cancel;
@property (nonatomic) BOOL active;
@end

@implementation SGModSearchHeader {
    UIView *_capsule;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    _capsule = [UIView new];
    _capsule.backgroundColor = SGFieldBackground();
    _capsule.layer.cornerRadius = kSearchHeight / 2;
    _capsule.layer.cornerCurve = kCACornerCurveContinuous;
    [self addSubview:_capsule];
    _field = [UITextField new];
    _field.font = [UIFont systemFontOfSize:16];
    _field.textColor = SGInk();
    _field.tintColor = SGAccentMark();
    _field.keyboardAppearance = SGPageLight() ? UIKeyboardAppearanceLight : UIKeyboardAppearanceDark;
    _field.attributedPlaceholder = [[NSAttributedString alloc] initWithString:SGL(@"Search settings") attributes:@{NSForegroundColorAttributeName: SGInkAlpha(0.45)}];
    _field.autocorrectionType = UITextAutocorrectionTypeNo;
    _field.autocapitalizationType = UITextAutocapitalizationTypeNone;
    _field.clearButtonMode = UITextFieldViewModeWhileEditing;
    _field.returnKeyType = UIReturnKeySearch;
    _field.accessibilityLabel = SGL(@"Search mod settings");
    _field.accessibilityIdentifier = @"aura.settings.search.field";
    UIView *box = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 30, kSearchHeight)];
    UIImageView *icon = SGSymbolView(@"magnifyingglass", 16, UIImageSymbolWeightMedium, 20);
    icon.tintColor = SGInkAlpha(0.45);
    icon.center = CGPointMake(12, kSearchHeight / 2);
    [box addSubview:icon];
    _field.leftView = box;
    _field.leftViewMode = UITextFieldViewModeAlways;
    [_capsule addSubview:_field];
    _cancel = [UIButton buttonWithType:UIButtonTypeSystem];
    [_cancel setTitle:SGL(@"Cancel") forState:UIControlStateNormal];
    _cancel.titleLabel.font = [UIFont systemFontOfSize:16];
    _cancel.tintColor = SGInk();
    _cancel.accessibilityLabel = SGL(@"Close settings search");
    _cancel.accessibilityIdentifier = @"aura.settings.search.close";
    _cancel.alpha = 0;
    [self addSubview:_cancel];
    return self;
}

- (void)setActive:(BOOL)active {
    if (_active == active) return;
    _active = active;
    [self setNeedsLayout];
    [UIView animateWithDuration:SGMenuMotion() ? 0.38 : 0 delay:0 usingSpringWithDamping:0.9 initialSpringVelocity:0
                        options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction animations:^{
        self->_cancel.alpha = active ? 1 : 0;
        [self layoutIfNeeded];
    } completion:nil];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = self.bounds.size.width, margin = SGPageEdge;
    if (width < 110) return;
    CGFloat button = ceil([_cancel sizeThatFits:CGSizeMake(width / 2, kSearchHeight)].width) + 12;
    _capsule.frame = CGRectMake(margin, 0, width - 2 * margin - (_active ? button : 0), kSearchHeight);
    _field.frame = CGRectInset(_capsule.bounds, 12, 0);
    _cancel.frame = CGRectMake(_active ? width - margin - button + 12 : width, 0, button, kSearchHeight);
}
@end

// An index entry contains only descriptors, not live controllers or actions. Re-resolve the path
// against newly built pages at selection time so a stale result never invokes the wrong setting.
@interface SGModSearchStep : NSObject
@property (nonatomic) NSUInteger section, row;
@property (nonatomic, copy) NSString *title, *key, *sectionTitle;
@end
@implementation SGModSearchStep
@end

@interface SGModSearchEntry : NSObject
@property (nonatomic, copy) NSString *title, *breadcrumb, *text, *normalizedTitle, *normalizedEnglish;
@property (nonatomic, copy) NSArray<SGModSearchStep *> *steps;
@property (nonatomic, copy) NSString *symbol;
@property (nonatomic, strong) UIColor *tint;
@property (nonatomic) BOOL openPage;
@property (nonatomic) NSInteger rank;
@end
@implementation SGModSearchEntry
@end

static NSString *normalized(NSString *text) {
    return [[(text ?: @"") stringByFoldingWithOptions:NSCaseInsensitiveSearch | NSDiacriticInsensitiveSearch | NSWidthInsensitiveSearch locale:NSLocale.currentLocale] lowercaseString];
}

static NSArray<NSString *> *tokens(NSString *text) {
    NSMutableArray *words = [NSMutableArray array];
    for (NSString *word in [normalized(text) componentsSeparatedByCharactersInSet:NSCharacterSet.alphanumericCharacterSet.invertedSet]) {
        if (word.length) [words addObject:word];
    }
    return words;
}

static NSString *joined(NSArray<NSString *> *parts) {
    NSMutableArray *shown = [NSMutableArray array];
    for (NSString *part in parts) [shown addObject:SGL(part)];
    return [shown componentsJoinedByString:@" › "];
}

static BOOL rowVisible(SGModRow *row) { return !row.visible || row.visible(); }

static void appendEntry(NSMutableArray<SGModSearchEntry *> *entries, SGModRow *row, NSString *title,
                        NSArray<NSString *> *parents, NSArray<SGModSearchStep *> *steps, NSString *symbol, UIColor *tint, BOOL alias) {
    if (!title.length) return;
    SGModSearchEntry *entry = [SGModSearchEntry new];
    entry.title = title;
    NSArray<NSString *> *path = alias && row.title.length ? [parents arrayByAddingObject:row.title] : parents;
    entry.breadcrumb = joined(path);
    entry.normalizedTitle = normalized(SGL(title));
    entry.normalizedEnglish = normalized(title);
    NSMutableArray *words = [NSMutableArray arrayWithArray:@[title, row.subtitle ?: @"", row.info ?: @""]];
    [words addObjectsFromArray:path];
    if (!alias) {
        if (row.menu) [words addObjectsFromArray:row.menu];
        if (row.segments) [words addObjectsFromArray:row.segments];
        if (row.searchTerms) [words addObjectsFromArray:row.searchTerms];
    }
    // A search finds a row by its English text and by the text shown for it.
    for (NSString *word in words.copy) {
        NSString *shown = SGL(word);
        if (shown != word) [words addObject:shown];
    }
    entry.text = normalized([words componentsJoinedByString:@" "]);
    entry.steps = steps;
    entry.symbol = row.symbol ?: symbol;
    entry.tint = row.tint ?: tint;
    // A choice (unlike a page link) is a setting in its own right; show the original row first.
    entry.openPage = row.page != nil && (alias || !row.searchTerms.count);
    [entries addObject:entry];
}

static void collectEntries(NSArray<SGModSection *> *sections, NSArray<NSString *> *parents,
                           NSArray<SGModSearchStep *> *prefix, NSString *symbol, UIColor *tint,
                           NSMutableArray<SGModSearchEntry *> *entries) {
    // All current settings trees are much shallower. Bound the depth even if a future page links back.
    if (prefix.count >= 8) return;
    [sections enumerateObjectsUsingBlock:^(SGModSection *section, NSUInteger s, BOOL *stop) {
        [section.rows enumerateObjectsUsingBlock:^(SGModRow *row, NSUInteger r, BOOL *stopRow) {
            if ((!row.title.length && !row.parts.count && !row.searchAliases.count) || !rowVisible(row)) return;
            SGModSearchStep *step = [SGModSearchStep new];
            step.section = s;
            step.row = r;
            step.title = row.title;
            step.key = row.key;
            step.sectionTitle = section.title;
            NSArray *path = [prefix arrayByAddingObject:step];
            NSArray *crumbs = parents;
            if (section.title.length && ![section.title isEqualToString:parents.lastObject]) crumbs = [parents arrayByAddingObject:section.title];
            appendEntry(entries, row, row.title, crumbs, path, symbol, tint, NO);
            // The numbers of a pad, a band or a shelf of dials are settings of their own.
            for (SGModRow *part in row.parts) if (![part.title isEqualToString:row.title]) {
                appendEntry(entries, part, part.searchTerms.firstObject ?: part.title, row.title.length ? [crumbs arrayByAddingObject:row.title] : crumbs, path, row.symbol ?: symbol, tint, NO);
            }
            for (NSString *alias in row.searchAliases) appendEntry(entries, row, alias, crumbs, path, symbol, tint, YES);
            if (!row.searchChildren || !row.page) return;
            // Only explicit descriptor factories are walked. No view loading, row action, value block,
            // preference setter, or network refresh is invoked by the search index.
            @autoreleasepool {
                UIViewController *child = row.page();
                if ([child isKindOfClass:SGModPage.class]) {
                    collectEntries(((SGModPage *)child).settingsSections, [parents arrayByAddingObject:row.title],
                                   path, row.symbol ?: symbol, row.tint ?: tint, entries);
                }
            }
        }];
    }];
}

static BOOL sameText(NSString *a, NSString *b) { return a == b || [a isEqualToString:b]; }
static BOOL matchesStep(SGModRow *row, SGModSearchStep *step) {
    return row && sameText(row.title, step.title) && sameText(row.key, step.key);
}

static SGModRow *resolveStep(NSArray<SGModSection *> *sections, SGModSearchStep *step) {
    if (step.section < sections.count) {
        SGModSection *section = sections[step.section];
        if (sameText(section.title, step.sectionTitle) && step.row < section.rows.count) {
            SGModRow *row = section.rows[step.row];
            if (matchesStep(row, step) && rowVisible(row)) return row;
        }
    }
    // Sections can move when a feature becomes available. Recover only an unambiguous exact match.
    SGModRow *found = nil;
    for (SGModSection *section in sections) {
        if (!sameText(section.title, step.sectionTitle)) continue;
        for (SGModRow *row in section.rows) {
            if (!matchesStep(row, step) || !rowVisible(row)) continue;
            if (found) return nil;
            found = row;
        }
    }
    return found;
}

static NSInteger titleScore(NSString *title, NSArray<NSString *> *words, NSString *phrase) {
    if ([title isEqualToString:phrase]) return 0;
    if ([title hasPrefix:phrase]) return 1;
    if ([title containsString:phrase]) return 2;
    for (NSString *word in words) {
        if (![title containsString:word]) return 4;
    }
    return 3;
}

// A row ranks by its title as it is shown or in English, whichever the search matches better.
static NSInteger score(SGModSearchEntry *entry, NSArray<NSString *> *words, NSString *phrase) {
    for (NSString *word in words) {
        if (![entry.text containsString:word]) return -1;
    }
    return MIN(titleScore(entry.normalizedTitle, words, phrase), titleScore(entry.normalizedEnglish, words, phrase));
}

@interface SGModSearchPage () <UITextFieldDelegate>
@end

@implementation SGModSearchPage {
    SGModSearchHeader *_searchHeader;
    NSArray<SGModSection *> *_original;
    NSArray<SGModSearchEntry *> *_catalog, *_results;
    BOOL _searchOpen, _filtering;   // the field is being used; the page shows what it found
    CGFloat _keyboardBottom;
}

- (void)viewDidLoad {
    _original = self.settingsSections;
    _searchHeader = [[SGModSearchHeader alloc] initWithFrame:CGRectMake(0, 0, 320, kSearchHeight)];
    _searchHeader.field.delegate = self;
    [_searchHeader.field addTarget:self action:@selector(queryChanged) forControlEvents:UIControlEventEditingChanged];
    [_searchHeader.cancel addTarget:self action:@selector(closeSearch) forControlEvents:UIControlEventTouchUpInside];
    self.pageAccessory = _searchHeader;
    [super viewDidLoad];
    self.tableView.accessibilityIdentifier = @"aura.settings.root";
    self.tableView.alwaysBounceVertical = YES;
    self.tableView.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(keyboardChanged:) name:UIKeyboardWillChangeFrameNotification object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(keyboardChanged:) name:UIKeyboardWillHideNotification object:nil];
}

- (void)dealloc { [NSNotificationCenter.defaultCenter removeObserver:self]; }

- (void)toTop {
    [self.tableView setContentOffset:CGPointMake(0, -self.tableView.adjustedContentInset.top) animated:NO];
}

// The title gives its room to what is found.
- (void)textFieldDidBeginEditing:(UITextField *)field {
    if (_searchOpen) return;
    _searchOpen = YES;
    _searchHeader.active = YES;
    self.headFolded = YES;
}

- (void)closeSearch {
    if (!_searchOpen) return;
    [_searchHeader.field resignFirstResponder];
    _searchHeader.field.text = @"";
    BOOL filtered = _filtering;
    _catalog = _results = nil;
    _searchOpen = _filtering = NO;
    _searchHeader.active = NO;
    self.headFolded = NO;
    _keyboardBottom = 0;
    [self updateSettingsInsets];
    if (!filtered) return;
    [self replaceSettingsSections:_original];
    [self toTop];
    [self.tableView layoutIfNeeded];
    [self.tableView.visibleCells enumerateObjectsUsingBlock:^(UITableViewCell *cell, NSUInteger i, BOOL *stop) { SGRiseIn(cell, i); }];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    // A child page may have changed a setting's visibility or the stored look. Rebuild only when searching.
    _catalog = nil;
    if (_filtering) [self queryChanged];
}

- (void)viewWillDisappear:(BOOL)animated {
    [_searchHeader.field resignFirstResponder];
    _keyboardBottom = 0;
    [super viewWillDisappear:animated];
}

- (void)keyboardChanged:(NSNotification *)note {
    if (!self.isViewLoaded || !self.view.window || self.navigationController.topViewController != self) return;
    BOOL hiding = [note.name isEqualToString:UIKeyboardWillHideNotification];
    if (!hiding && !_searchHeader.field.isFirstResponder) return;
    CGRect screenFrame = [note.userInfo[UIKeyboardFrameEndUserInfoKey] CGRectValue];
    UIWindow *window = self.view.window;
    CGRect frame = [self.tableView convertRect:[window convertRect:screenFrame fromWindow:nil] fromView:window];
    CGRect visible = self.tableView.bounds;
    // Floating keyboards do not cover the bottom edge; do not throw away the rest of the table.
    _keyboardBottom = !hiding && CGRectGetMaxY(frame) >= CGRectGetMaxY(visible) - 1
        ? MAX(0, CGRectGetMaxY(visible) - CGRectGetMinY(frame) - self.tableView.safeAreaInsets.bottom) : 0;
    [self updateSettingsInsets];
}

- (void)updateSettingsInsets {
    if (_keyboardBottom <= 0) { [super updateSettingsInsets]; return; }
    UITableView *table = self.tableView;
    UIEdgeInsets inset = table.contentInset, indicator = table.verticalScrollIndicatorInsets;
    if (fabs(inset.bottom - _keyboardBottom) < 0.5) return;
    inset.bottom = indicator.bottom = _keyboardBottom;
    table.contentInset = inset;
    table.verticalScrollIndicatorInsets = indicator;
}

- (BOOL)textFieldShouldReturn:(UITextField *)field {
    [field resignFirstResponder];
    return YES;
}

- (void)queryChanged {
    NSString *query = [_searchHeader.field.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    NSArray<NSString *> *words = tokens(query);
    if (!words.count) {
        _results = nil;
        if (!_filtering) return;
        _filtering = NO;
        [self replaceSettingsSections:_original];
        [self toTop];
        return;
    }
    if (!_catalog) {
        NSMutableArray *catalog = [NSMutableArray array];
        collectEntries(_original, @[@"Aura"], @[], nil, nil, catalog);
        _catalog = [catalog copy];
    }
    NSString *phrase = normalized(query);
    NSMutableArray<SGModSearchEntry *> *matches = [NSMutableArray array];
    for (SGModSearchEntry *entry in _catalog) {
        entry.rank = score(entry, words, phrase);
        if (entry.rank >= 0) [matches addObject:entry];
    }
    [matches sortUsingComparator:^NSComparisonResult(SGModSearchEntry *a, SGModSearchEntry *b) {
        if (a.rank != b.rank) return a.rank < b.rank ? NSOrderedAscending : NSOrderedDescending;
        NSComparisonResult titleOrder = [a.title localizedCaseInsensitiveCompare:b.title];
        return titleOrder == NSOrderedSame ? [a.breadcrumb localizedCaseInsensitiveCompare:b.breadcrumb] : titleOrder;
    }];
    _results = [matches copy];
    NSMutableArray *rows = [NSMutableArray array];
    for (SGModSearchEntry *entry in _results) {
        // Display-only result rows. No copies of switch/action/value blocks.
        SGModRow *row = SGActionRow(entry.title, entry.breadcrumb, ^{});
        row.symbol = entry.symbol ?: @"gearshape";
        row.tint = entry.tint;
        [rows addObject:row];
    }
    if (!rows.count) [rows addObject:SGStatRow(@"No settings found", ^NSString *{ return @""; })];
    _filtering = YES;
    [self replaceSettingsSections:@[SGSection(nil, rows)]];
    [self toTop];
}

- (UITableViewCell *)tableView:(UITableView *)table cellForRowAtIndexPath:(NSIndexPath *)path {
    UITableViewCell *cell = [super tableView:table cellForRowAtIndexPath:path];
    if (_filtering && path.section == 0 && path.row < (NSInteger)_results.count) cell.accessoryView = SGChevronView();
    return cell;
}

- (void)tableView:(UITableView *)table didSelectRowAtIndexPath:(NSIndexPath *)path {
    if (!_filtering) { [super tableView:table didSelectRowAtIndexPath:path]; return; }
    [table deselectRowAtIndexPath:path animated:YES];
    if (path.section != 0 || path.row >= (NSInteger)_results.count) return;
    SGModSearchEntry *entry = _results[(NSUInteger)path.row];
    SGModPage *owner = self;
    SGModRow *row = nil;
    BOOL waiting = NO;
    // The main-page row whose page the steps go through, so its "New" goes as a tap on it would take it.
    void (^entered)(void) = nil;
    for (NSUInteger i = 0; i < entry.steps.count; i++) {
        NSArray<SGModSection *> *sections = owner == self ? _original : owner.settingsSections;
        row = resolveStep(sections, entry.steps[i]);
        if (!row) break;
        waiting = SGModRowIsWaiting(row, sections);
        if (waiting || i + 1 == entry.steps.count) break;
        UIViewController *child = row.searchChildren && row.page ? row.page() : nil;
        if (![child isKindOfClass:SGModPage.class]) { row = nil; break; }
        if (owner == self) entered = row.opened;
        owner = (SGModPage *)child;
    }
    if (!row) { _catalog = nil; [self queryChanged]; return; }
    [_searchHeader.field resignFirstResponder];
    if (entered) entered();
    if (!waiting && entry.openPage && row.page) {
        if (row.opened) row.opened();
        UIViewController *destination = row.page();
        if (destination) SGShowPage(self, destination);
    } else if (owner == self) {
        [self closeSearch];
        [self revealSettingRow:row];
    } else {
        [owner revealSettingRow:row];
        SGShowPage(self, owner);
    }
}
@end
