// Original Aura contributions © 2026 fuckmmw. See /NOTICE for the GPL v3 §7(b) attribution term.
// The two searches under Spotify's field: Spotify's own, left as it is, and SoundCloud's, a list of ours over it.
//
// Tree (report 2026-12-16, 9.1.90): SearchUIContainerViewController's view holds the pages of the search (id=
// SearchViewSwitcherViewController: recents, suggestions, results, each a list the size of the screen) and over them
// HeaderViewController's view, whose vertical UIStackView has the field's row (id=SearchBarSearch) and, once there are
// results, the chips' (id=Components.UI.FiltersView). The tabs are a row of that stack under the field's, so the header
// grows by them as it does by the chips. SoundCloud's list lies over the header from the tabs down, chips included,
// and Spotify's pages are faded out under it, so switching back finds them where they were.
//
// The field is Spotify's; while SoundCloud's tab is up its text is read a few times a second (a recent search tapped
// sets it with no notification), and searched for once it has stood still.
// Threading: main thread only.
#import "SpotCloud/SpotCloud.h"
#import "SpotCloud/Core/SPCLog.h"
#import "SpotCloud/Library/SPCLibrary.h"
#import "SpotCloud/SoundCloud/SPCClient.h"
#import "SpotCloud/SoundCloud/SPCDedup.h"
#import "SpotCloud/SoundCloud/SPCFilter.h"
#import "Aura/Core/AUHost.h"
#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Settings/SGPageStyle.h"

static BOOL musicLight(void) { return SGRedesignedUI() && SGRMusicLight(); }
static UIColor *searchInk(void) { return musicLight() ? UIColor.blackColor : UIColor.whiteColor; }

static const CGFloat kTabsHeight = 32, kRowHeight = 64, kCover = 48, kInset = 16;
static const NSTimeInterval kLook = 0.2, kStill = 0.35, kPatience = 12;
static const NSUInteger kPage = 40;

static void note(NSString *title, NSString *text) {
    SPCToast(text ? [NSString stringWithFormat:@"%@\n%@", title, text] : title);
}

void SPCToast(NSString *text) {
    dispatch_async(dispatch_get_main_queue(), ^{
        static __weak UILabel *shown;
        UIWindow *window = nil;
        for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
            if (![scene isKindOfClass:UIWindowScene.class]) continue;
            for (UIWindow *w in ((UIWindowScene *)scene).windows) if (w.isKeyWindow) window = w;
        }
        if (!window) return;
        [shown removeFromSuperview];
        UILabel *label = [UILabel new];
        shown = label;
        label.text = text;
        label.numberOfLines = 3;
        label.textAlignment = NSTextAlignmentCenter;
        label.font = [UIFont systemFontOfSize:14 weight:UIFontWeightSemibold];
        label.textColor = UIColor.whiteColor;
        label.backgroundColor = [UIColor colorWithWhite:0.14 alpha:0.96];
        label.layer.cornerRadius = 14;
        label.layer.masksToBounds = YES;
        CGFloat width = MIN(window.bounds.size.width - 32, 360);
        CGSize fit = [label sizeThatFits:CGSizeMake(width - 24, 80)];
        label.frame = CGRectMake((window.bounds.size.width - width) / 2, window.safeAreaInsets.top + 8, width, fit.height + 18);
        label.alpha = 0;
        [window addSubview:label];
        [UIView animateWithDuration:0.2 animations:^{ label.alpha = 1; } completion:^(BOOL done) {
            [UIView animateWithDuration:0.3 delay:2.6 options:0 animations:^{ label.alpha = 0; }
                             completion:^(BOOL finished) { [label removeFromSuperview]; }];
        }];
    });
}

static NSString *timeText(NSTimeInterval seconds) {
    long s = lround(seconds);
    return s >= 3600 ? [NSString stringWithFormat:@"%ld:%02ld:%02ld", s / 3600, s / 60 % 60, s % 60]
                     : [NSString stringWithFormat:@"%ld:%02ld", s / 60, s % 60];
}

static NSString *countText(long long n) {
    if (n >= 1000000) return [[NSString stringWithFormat:@"%.1f млн", n / 1e6] stringByReplacingOccurrencesOfString:@"." withString:@","];
    if (n >= 1000) return [NSString stringWithFormat:@"%lld тыс.", n / 1000];
    return [NSString stringWithFormat:@"%lld", n];
}

#pragma mark - a row

@interface SPCCell : UITableViewCell
@property (nonatomic) long long trackID;
@property (nonatomic, strong, readonly) UIImageView *cover;
@property (nonatomic, strong, readonly) UILabel *name, *detail;
@property (nonatomic, strong, readonly) UIImageView *saved;
@property (nonatomic, strong, readonly) UIActivityIndicatorView *busy;
@end

@implementation SPCCell
- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuse {
    if (!(self = [super initWithStyle:style reuseIdentifier:reuse])) return nil;
    self.backgroundColor = UIColor.clearColor;
    UIView *pressed = [UIView new];
    pressed.backgroundColor = [UIColor colorWithWhite:1 alpha:0.08];
    self.selectedBackgroundView = pressed;
    _cover = [UIImageView new];
    _cover.contentMode = UIViewContentModeScaleAspectFill;
    _cover.clipsToBounds = YES;
    _cover.layer.cornerRadius = 4;
    _cover.backgroundColor = [UIColor colorWithWhite:1 alpha:0.1];
    _name = [UILabel new];
    _name.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
    _detail = [UILabel new];
    _detail.font = [UIFont systemFontOfSize:13];
    _detail.textColor = [searchInk() colorWithAlphaComponent:0.62];
    _saved = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"arrow.down.circle.fill"]];
    _saved.contentMode = UIViewContentModeCenter;
    _saved.tintColor = [UIColor colorWithWhite:1 alpha:0.5];
    _saved.preferredSymbolConfiguration = [UIImageSymbolConfiguration configurationWithPointSize:15];
    _busy = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
    _busy.color = searchInk();
    for (UIView *view in @[_cover, _name, _detail, _saved, _busy]) [self.contentView addSubview:view];
    return self;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGSize size = self.contentView.bounds.size;
    _cover.frame = CGRectMake(kInset, (size.height - kCover) / 2, kCover, kCover);
    CGFloat x = CGRectGetMaxX(_cover.frame) + 12, width = size.width - x - kInset - 32;
    _name.frame = CGRectMake(x, size.height / 2 - 20, width, 21);
    _detail.frame = CGRectMake(x, size.height / 2 + 2, width, 17);
    CGRect mark = CGRectMake(size.width - kInset - 24, (size.height - 24) / 2, 24, 24);
    _saved.frame = mark;
    _busy.frame = mark;
}
@end

#pragma mark - SoundCloud's list

@interface SPCPane : UIView <UITableViewDataSource, UITableViewDelegate>
@property (nonatomic, copy) void (^touched)(void);   // the keyboard goes
- (void)search:(NSString *)query;
@end

@implementation SPCPane {
    UITableView *_table;
    UIView *_message;
    UILabel *_messageText;
    UIButton *_again;
    UIActivityIndicatorView *_busy;
    NSMutableArray<SPCTrack *> *_tracks;
    NSString *_query;
    NSUInteger _turn, _offset;
    BOOL _loading, _ended;
    long long _starting;
    NSCache<NSString *, UIImage *> *_covers;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.backgroundColor = musicLight() ? UIColor.whiteColor : UIColor.blackColor;
    self.accessibilityIdentifier = @"Aura.SoundCloud";
    self.clipsToBounds = YES;
    _tracks = [NSMutableArray array];
    _covers = [NSCache new];
    _covers.countLimit = 120;
    _table = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    _table.backgroundColor = UIColor.clearColor;
    _table.separatorStyle = UITableViewCellSeparatorStyleNone;
    _table.rowHeight = kRowHeight;
    _table.dataSource = self;
    _table.delegate = self;
    _table.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    _table.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    _table.indicatorStyle = UIScrollViewIndicatorStyleWhite;
    [_table registerClass:SPCCell.class forCellReuseIdentifier:@"track"];
    [self addSubview:_table];
    _messageText = [UILabel new];
    _messageText.numberOfLines = 0;
    _messageText.textAlignment = NSTextAlignmentCenter;
    _messageText.font = [UIFont systemFontOfSize:15];
    _messageText.textColor = [searchInk() colorWithAlphaComponent:0.62];
    _again = [UIButton buttonWithType:UIButtonTypeSystem];
    [_again setTitle:@"Повторить" forState:UIControlStateNormal];
    _again.titleLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
    _again.tintColor = searchInk();
    [_again addTarget:self action:@selector(searchAgain) forControlEvents:UIControlEventTouchUpInside];
    _busy = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleLarge];
    _busy.color = searchInk();
    for (UIView *view in @[_messageText, _again, _busy]) [self addSubview:view];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(trackChanged) name:AUTrackDidChangeNotification object:nil];
    [self say:@"Введи название трека или исполнителя" retry:NO];
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGSize size = self.bounds.size;
    if (!CGRectEqualToRect(_table.frame, self.bounds)) _table.frame = self.bounds;
    // The mini player and the tab bar float over the list.
    UIEdgeInsets inset = UIEdgeInsetsMake(8, 0, 83 + 64 + 16, 0);
    if (!UIEdgeInsetsEqualToEdgeInsets(_table.contentInset, inset)) _table.contentInset = inset;
    CGFloat width = size.width - 64, height = ceil([_messageText sizeThatFits:CGSizeMake(width, CGFLOAT_MAX)].height);
    _messageText.frame = CGRectMake(32, 72, width, height);
    _again.frame = CGRectMake((size.width - 160) / 2, 72 + height + 12, 160, 44);
    _busy.center = CGPointMake(size.width / 2, 96);
}

- (void)say:(NSString *)text retry:(BOOL)retry {
    _messageText.text = text;
    _messageText.hidden = !text;
    _again.hidden = !retry;
    if (text) [_busy stopAnimating];
    [self setNeedsLayout];
}

- (void)searchAgain {
    NSString *query = _query;
    _query = nil;
    [self search:query];
}

- (void)search:(NSString *)query {
    query = [query stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] ?: @"";
    if ([query isEqualToString:_query]) return;
    _query = query;
    _turn++;
    _offset = 0;
    _loading = _ended = NO;
    [_tracks removeAllObjects];
    [_table reloadData];
    _table.contentOffset = CGPointMake(0, -_table.contentInset.top);
    if (!query.length) {
        [self say:@"Введи название трека или исполнителя" retry:NO];
        return;
    }
    [self say:nil retry:NO];
    [_busy startAnimating];
    [self loadMore];
}

- (void)loadMore {
    if (_loading || _ended || !_query.length) return;
    _loading = YES;
    NSUInteger turn = _turn, offset = _offset;
    __weak SPCPane *weakSelf = self;
    if (!offset) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(kPatience * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            SPCPane *pane = weakSelf;
            if (pane && pane->_turn == turn && pane->_loading && !pane->_tracks.count) [pane failed:@"не отвечает"];
        });
    }
    NSDate *asked = [NSDate date];
    NSString *query = _query;
    [SPCClient.shared searchTracks:query limit:kPage offset:offset completion:^(NSArray<SPCTrack *> *tracks, NSUInteger raw, NSError *error) {
        NSMutableArray *playable = [NSMutableArray array];
        for (SPCTrack *track in tracks) if (SPCTrackIsPlayable(track)) [playable addObject:track];
        if (error) SPCLog(@"list", @"\"%@\" failed after %.1f s: %@", query, -asked.timeIntervalSinceNow, error.localizedDescription);
        else SPCLog(@"list", @"\"%@\" from %lu: %lu tracks, %lu playable, %.1f s", query, (unsigned long)offset, (unsigned long)raw,
                    (unsigned long)playable.count, -asked.timeIntervalSinceNow);
        dispatch_async(dispatch_get_main_queue(), ^{ [weakSelf got:playable raw:raw error:error turn:turn]; });
    }];
}

- (void)failed:(NSString *)why {
    [self say:[NSString stringWithFormat:@"SoundCloud: %@\n\nВ некоторых странах, в том числе в России, он открывается только через VPN.", why] retry:YES];
}

- (void)got:(NSArray<SPCTrack *> *)tracks raw:(NSUInteger)raw error:(NSError *)error turn:(NSUInteger)turn {
    if (turn != _turn) return;
    _loading = NO;
    if (error) {
        _ended = _tracks.count > 0;   // a list already there stays; scrolling does not ask again and again
        if (!_tracks.count) [self failed:error.localizedDescription];
        return;
    }
    _offset += kPage;
    _ended = raw == 0;
    NSMutableArray *all = [_tracks mutableCopy];
    NSMutableSet *known = [NSMutableSet set];
    for (SPCTrack *track in all) [known addObject:@(track.trackID)];
    BOOL merge = SGEnabled(SPCKeyMerge);
    for (SPCTrack *track in merge ? SPCDeduplicate(tracks) : tracks) {
        if ([known containsObject:@(track.trackID)]) continue;
        BOOL twin = NO;
        if (merge) for (SPCTrack *other in _tracks) if ((twin = SPCTracksAreDuplicates(other, track))) break;
        if (!twin) [all addObject:track];
    }
    NSUInteger added = all.count - _tracks.count;
    _tracks = all;
    [_table reloadData];
    if (_tracks.count) {
        [_busy stopAnimating];
        [self say:nil retry:NO];
    }
    // A page with nothing to play in it: the next one, for a while.
    if (!added && !_ended && _offset < 5 * kPage) [self loadMore];
    else if (!_tracks.count) [self say:@"На SoundCloud ничего не нашлось" retry:NO];
}

- (void)trackChanged {
    if (!self.hidden && self.window) for (SPCCell *cell in _table.visibleCells) [self mark:cell];
}

- (SPCTrack *)trackWithID:(long long)trackID {
    for (SPCTrack *track in _tracks) if (track.trackID == trackID) return track;
    return nil;
}

// What changes on a row while it is up: playing, saved, on its way.
- (void)mark:(SPCCell *)cell {
    SPCEntry *entry = [SPCLibrary.shared entryForID:cell.trackID];
    NSString *playing = AUHostTrackURI();
    BOOL plays = entry && playing && ([playing isEqualToString:entry.indexedURI] || [playing isEqualToString:entry.uri]);
    cell.name.textColor = plays ? (SGRAccentColor() ?: SGGreen()) : searchInk();
    BOOL busy = cell.trackID == _starting;
    if (busy) [cell.busy startAnimating];
    else [cell.busy stopAnimating];
    cell.saved.hidden = busy || !entry || ![SPCLibrary.shared pathForEntry:entry];
}

- (NSInteger)tableView:(UITableView *)table numberOfRowsInSection:(NSInteger)section {
    return _tracks.count;
}

- (UITableViewCell *)tableView:(UITableView *)table cellForRowAtIndexPath:(NSIndexPath *)path {
    SPCCell *cell = [table dequeueReusableCellWithIdentifier:@"track" forIndexPath:path];
    SPCTrack *track = _tracks[path.row];
    cell.trackID = track.trackID;
    cell.name.text = track.displayTitle;
    NSMutableArray *facts = [NSMutableArray arrayWithObject:track.displayArtist];
    [facts addObject:timeText(track.duration)];
    if (track.playbackCount > 0) [facts addObject:[@"▶ " stringByAppendingString:countText(track.playbackCount)]];
    cell.detail.text = [facts componentsJoinedByString:@" • "];
    cell.accessibilityLabel = [NSString stringWithFormat:@"%@, %@", track.displayTitle, track.displayArtist];
    [self mark:cell];
    [self cover:track for:cell];
    if (path.row + 8 >= (NSInteger)_tracks.count) dispatch_async(dispatch_get_main_queue(), ^{ [self loadMore]; });
    return cell;
}

- (void)cover:(SPCTrack *)track for:(SPCCell *)cell {
    NSString *address = [track.artworkURL stringByReplacingOccurrencesOfString:@"-t500x500." withString:@"-t300x300."];
    cell.cover.image = address ? [_covers objectForKey:address] : nil;
    NSURL *url = address ? [NSURL URLWithString:address] : nil;
    if (cell.cover.image || !url) return;
    long long trackID = track.trackID;
    __weak SPCCell *weakCell = cell;
    NSCache *covers = _covers;
    [SPCClient.shared fetch:url completion:^(NSData *data, NSError *error) {
        UIImage *image = data ? [[UIImage imageWithData:data] imageByPreparingThumbnailOfSize:CGSizeMake(kCover * 3, kCover * 3)] : nil;
        if (!image) return;
        [covers setObject:image forKey:address];
        dispatch_async(dispatch_get_main_queue(), ^{
            if (weakCell.trackID == trackID) weakCell.cover.image = image;
        });
    }];
}

- (void)play:(SPCTrack *)track {
    _starting = track.trackID;
    [self trackChanged];
    __weak SPCPane *weakSelf = self;
    SPCPlay(track, ^(NSString *problem) {
        SPCPane *pane = weakSelf;
        if (problem) note(track.displayTitle, problem);
        if (!pane) return;
        if (pane->_starting == track.trackID) pane->_starting = 0;
        [pane trackChanged];
    });
}

- (void)queue:(SPCTrack *)track {
    note(track.displayTitle, @"Добавляю в очередь…");
    __weak SPCPane *weakSelf = self;
    SPCQueue(track, ^(NSString *problem) {
        note(track.displayTitle, problem ?: @"В очереди");
        [weakSelf trackChanged];
    });
}

- (void)tableView:(UITableView *)table didSelectRowAtIndexPath:(NSIndexPath *)path {
    [table deselectRowAtIndexPath:path animated:YES];
    if (path.row >= (NSInteger)_tracks.count) return;
    if (self.touched) self.touched();
    [self play:_tracks[path.row]];
}

- (UISwipeActionsConfiguration *)tableView:(UITableView *)table leadingSwipeActionsConfigurationForRowAtIndexPath:(NSIndexPath *)path {
    SPCTrack *track = _tracks[path.row];
    UIContextualAction *queue = [UIContextualAction contextualActionWithStyle:UIContextualActionStyleNormal title:@"В очередь"
                                                                      handler:^(UIContextualAction *action, UIView *view, void (^done)(BOOL)) {
        [self queue:track];
        done(YES);
    }];
    queue.image = [UIImage systemImageNamed:@"text.badge.plus"];
    queue.backgroundColor = UIColor.systemOrangeColor;
    return [UISwipeActionsConfiguration configurationWithActions:@[queue]];
}

- (UISwipeActionsConfiguration *)tableView:(UITableView *)table trailingSwipeActionsConfigurationForRowAtIndexPath:(NSIndexPath *)path {
    return [UISwipeActionsConfiguration configurationWithActions:@[]];
}

- (UIContextMenuConfiguration *)tableView:(UITableView *)table contextMenuConfigurationForRowAtIndexPath:(NSIndexPath *)path point:(CGPoint)point {
    SPCTrack *track = _tracks[path.row];
    return [UIContextMenuConfiguration configurationWithIdentifier:nil previewProvider:nil actionProvider:^UIMenu *(NSArray *suggested) {
        NSMutableArray *actions = [NSMutableArray array];
        [actions addObject:[UIAction actionWithTitle:@"Слушать" image:[UIImage systemImageNamed:@"play.fill"] identifier:nil handler:^(UIAction *a) { [self play:track]; }]];
        [actions addObject:[UIAction actionWithTitle:@"В очередь" image:[UIImage systemImageNamed:@"text.badge.plus"] identifier:nil handler:^(UIAction *a) { [self queue:track]; }]];
        NSURL *page = track.permalinkURL ? [NSURL URLWithString:track.permalinkURL] : nil;
        if (page) {
            [actions addObject:[UIAction actionWithTitle:@"Скопировать ссылку" image:[UIImage systemImageNamed:@"link"] identifier:nil
                                                 handler:^(UIAction *a) { UIPasteboard.generalPasteboard.URL = page; }]];
            [actions addObject:[UIAction actionWithTitle:@"Открыть в SoundCloud" image:[UIImage systemImageNamed:@"arrow.up.right.square"] identifier:nil
                                                 handler:^(UIAction *a) { [UIApplication.sharedApplication openURL:page options:@{} completionHandler:nil]; }]];
        }
        return [UIMenu menuWithTitle:@"" children:actions];
    }];
}
@end

#pragma mark - the tabs, one set for each search page

@interface SPCTabs : NSObject
@property (nonatomic, weak) UIView *header;
- (void)pass;
@end

@implementation SPCTabs {
    UIView *_row;
    UISegmentedControl *_control;
    SPCPane *_pane;
    NSTimer *_timer;
    NSString *_text;
    NSDate *_since;
    BOOL _checkQueued, _told;
    __weak UIView *_field;
    __weak UITextView *_input;
}

- (instancetype)init {
    if (!(self = [super init])) return nil;
    _control = [[UISegmentedControl alloc] initWithItems:@[@"Spotify", @"SoundCloud"]];
    _control.overrideUserInterfaceStyle = musicLight() ? UIUserInterfaceStyleLight : UIUserInterfaceStyleDark;
    if (SGRedesignedUI()) {
        [_control setTitleTextAttributes:@{NSFontAttributeName: [UIFont systemFontOfSize:13 weight:UIFontWeightMedium]} forState:UIControlStateNormal];
        [_control setTitleTextAttributes:@{NSFontAttributeName: [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold]} forState:UIControlStateSelected];
    }
    _control.accessibilityIdentifier = @"Aura.SearchTabs";
    NSInteger first = SGInt(SPCKeyFirstTab, 0);
    if (first == 2) first = SGInt(SPCKeyLastTab, 0);
    _control.selectedSegmentIndex = first == 1 ? 1 : 0;
    [_control addTarget:self action:@selector(picked) forControlEvents:UIControlEventValueChanged];
    _row = [UIView new];
    [_row addSubview:_control];
    _control.translatesAutoresizingMaskIntoConstraints = NO;
    NSLayoutConstraint *height = [_row.heightAnchor constraintEqualToConstant:kTabsHeight];
    height.priority = 999;
    [NSLayoutConstraint activateConstraints:@[
        height,
        [_control.leadingAnchor constraintEqualToAnchor:_row.leadingAnchor constant:kInset],
        [_control.trailingAnchor constraintEqualToAnchor:_row.trailingAnchor constant:-kInset],
        [_control.topAnchor constraintEqualToAnchor:_row.topAnchor],
        [_control.bottomAnchor constraintEqualToAnchor:_row.bottomAnchor],
    ]];
    return self;
}

- (void)dealloc {
    [_timer invalidate];
}

- (BOOL)soundCloud {
    return _control.selectedSegmentIndex == 1;
}

- (void)picked {
    SGSetInt(SPCKeyLastTab, _control.selectedSegmentIndex);
    SPCLog(@"list", @"the %@ tab", self.soundCloud ? @"SoundCloud" : @"Spotify");
    _text = nil;
    [self show];
}

// Spotify's pages under the header.
- (UIView *)pages {
    UIView *header = self.header;
    for (UIView *view in header.superview.subviews) {
        if (view != header && view != _pane && [view.accessibilityIdentifier isEqualToString:@"SearchViewSwitcherViewController"]) return view;
    }
    return nil;
}

// Called on every pass of the header's controller.
- (void)pass {
    UIView *header = self.header;
    if (!header.window || header.bounds.size.width < 1) {
        [self watch:NO];
        return;
    }
    static char kFieldKey;
    UIView *field = SGRFindByIdentifier(header, @"SearchBarSearch", &kFieldKey);
    if (!field) return;
    _field = field;
    UIView *line = field;
    while (line && line != header && !([line.superview isKindOfClass:UIStackView.class] &&
                                       ((UIStackView *)line.superview).axis == UILayoutConstraintAxisVertical)) line = line.superview;
    UIStackView *stack = line != header ? (UIStackView *)line.superview : nil;
    if (![stack isKindOfClass:UIStackView.class]) {
        if (!_told) SPCLog(@"list", @"no stack around the search field, the tabs stay away");
        _told = YES;
        return;
    }
    NSUInteger at = [stack.arrangedSubviews indexOfObject:line];
    if (at == NSNotFound) return;
    NSUInteger now = [stack.arrangedSubviews indexOfObject:_row];
    if (now != at + 1) {
        if (now != NSNotFound) [stack removeArrangedSubview:_row];
        [stack insertArrangedSubview:_row atIndex:MIN([stack.arrangedSubviews indexOfObject:line] + 1, stack.arrangedSubviews.count)];
        if (!_told) SPCLog(@"list", @"tabs under the search field, header %@", NSStringFromCGRect(header.frame));
        _told = YES;
    }
    [self show];
    [self checkSoon];
}

- (void)watch:(BOOL)on {
    if (on == (_timer != nil)) return;
    [_timer invalidate];
    _timer = nil;
    if (!on) return;
    __weak SPCTabs *weakSelf = self;
    _timer = [NSTimer scheduledTimerWithTimeInterval:kLook repeats:YES block:^(NSTimer *timer) {
        SPCTabs *tabs = weakSelf;
        if (tabs) [tabs look];
        else [timer invalidate];
    }];
    _timer.tolerance = 0.05;
}

- (void)show {
    UIView *header = self.header, *pages = [self pages];
    BOOL ours = self.soundCloud && header.superview;
    if (ours && !_pane) {
        _pane = [[SPCPane alloc] initWithFrame:CGRectZero];
        __weak SPCTabs *weakSelf = self;
        _pane.touched = ^{ [weakSelf.header endEditing:YES]; };
    }
    if (ours && _pane.superview != header.superview) [header.superview addSubview:_pane];
    _pane.hidden = !ours;
    CGFloat alpha = ours ? 0 : 1;
    if (pages && (ours || _pane) && pages.alpha != alpha) pages.alpha = alpha;
    [self watch:ours];
    if (ours) [self look];
}

- (UITextView *)input {
    UITextView *input = _input;
    if (input && _field && [input isDescendantOfView:_field]) return input;
    __block UITextView *found = nil;
    SGForEachView(_field, ^(UIView *view) {
        if ([view.accessibilityIdentifier isEqualToString:@"SearchBarSearch.TextField"] && [view respondsToSelector:@selector(text)]) found = (UITextView *)view;
    });
    return _input = found;
}

- (void)look {
    UIView *header = self.header, *over = header.superview;
    if (!self.soundCloud || !header.window || !over) return [self watch:NO];
    UIView *pages = [self pages];
    if (pages.alpha != 0) pages.alpha = 0;
    if (over.subviews.lastObject != _pane) [over bringSubviewToFront:_pane];
    CGFloat top = [_row convertPoint:CGPointMake(0, CGRectGetHeight(_row.bounds)) toView:over].y + 4;
    CGRect frame = CGRectMake(0, top, over.bounds.size.width, MAX(0, over.bounds.size.height - top));
    if (!CGRectEqualToRect(_pane.frame, frame)) _pane.frame = frame;
    NSString *text = [self input].text ?: @"";
    if (![text isEqualToString:_text]) {
        BOOL first = !_text;
        _text = [text copy];
        _since = [NSDate date];
        if (!first) return;
        [_pane search:text];
    } else if (-_since.timeIntervalSinceNow >= kStill) {
        [_pane search:text];   // nothing when it is the text searched for already
    }
}

#pragma mark Spotify's lists under a taller header

// Spotify makes room in its lists for its own header; should it not count the tabs' row, the lists get the difference.
- (void)checkSoon {
    if (_checkQueued) return;
    _checkQueued = YES;
    __weak SPCTabs *weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 400 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
        SPCTabs *tabs = weakSelf;
        if (!tabs) return;
        tabs->_checkQueued = NO;
        [tabs check];
    });
}

- (void)check {
    static char kAddedKey;
    UIView *header = self.header, *pages = [self pages];
    if (!header.window || !pages) return;
    CGFloat foot = CGRectGetMaxY([_row.superview convertRect:_row.superview.bounds toView:pages]);
    SGForEachView(pages, ^(UIView *view) {
        if (![view isKindOfClass:UICollectionView.class] && ![view isKindOfClass:UITableView.class]) return;
        UIScrollView *list = (UIScrollView *)view;
        CGRect frame = [list.superview convertRect:list.frame toView:pages];
        // Only a page's own list: the screen's width, from the top of it.
        if (frame.size.width < pages.bounds.size.width - 1 || frame.origin.y > 1 || frame.size.height < 300) return;
        CGFloat added = [objc_getAssociatedObject(list, &kAddedKey) doubleValue], room = list.adjustedContentInset.top;
        CGFloat change = foot - room;
        if (change < -0.5) change = -MIN(added, -change);
        if (fabs(change) < 1) return;
        BOOL atTop = list.contentOffset.y <= -room + 1;
        UIEdgeInsets inset = list.contentInset;
        inset.top += change;
        list.contentInset = inset;
        if (atTop) list.contentOffset = CGPointMake(list.contentOffset.x, -list.adjustedContentInset.top);
        objc_setAssociatedObject(list, &kAddedKey, @(added + change), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        SPCLog(@"list", @"%@ moved by %.0f under the tabs (header to %.0f, its room %.0f)", list.accessibilityIdentifier ?: NSStringFromClass(list.class), change, foot, room);
    });
}

@end

void SPCSearchPaneStart(void) {
    // For the row that plays; Aura's own start asks for the same, once for both.
    dispatch_async(dispatch_get_main_queue(), ^{ AUHostFollowTrack(); });
    SGRPassControllersNamed(@[@"_TtC18Search_FeatureImpl20HeaderViewController"], ^(UIViewController *controller) {
        static char kTabsKey;
        UIView *header = controller.viewIfLoaded;
        if (!header) return;
        SPCTabs *tabs = objc_getAssociatedObject(header, &kTabsKey);
        if (!tabs) {
            tabs = [SPCTabs new];
            tabs.header = header;
            objc_setAssociatedObject(header, &kTabsKey, tabs, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        [tabs pass];
    });
}
