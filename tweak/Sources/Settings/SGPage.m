#import "SGPage.h"
#import "SGPageStyle.h"
#import "Core/SGCore.h"

// Spotify's navigation controller asserts that everything on its stack is one of its own pages
// (SPNavigationController.m:645, "[viewController conformsToProtocol:@protocol(SPTPageController)]"),
// and the tab bar asks it for that page on every tab tap to log the interaction. A plain view
// controller of the mod's pushed onto that stack therefore takes the app down the next time a tab
// is pressed, from wherever it was left. The pages below answer the protocol's two questions
// instead and are registered as conforming at load; if the protocol is gone they are presented
// rather than pushed, so a rename in some later Spotify costs the push, not the app.
static BOOL sg_pagesConform;

// What is over the rows at the top of a page that has the screen to itself: the page's ground, solid behind the clock and
// gone at its foot, with the title small in the middle. It takes no touch; Back is drawn over it.
@interface SGPageTop : UIView
@property (nonatomic, strong) UILabel *title;
@end

@implementation SGPageTop
+ (Class)layerClass { return CAGradientLayer.class; }

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.userInteractionEnabled = NO;
    self.accessibilityElementsHidden = YES;
    UIColor *ground = SGPageTone(SGPageBackground());
    CAGradientLayer *fade = (CAGradientLayer *)self.layer;
    fade.colors = @[(id)ground.CGColor, (id)ground.CGColor, (id)[ground colorWithAlphaComponent:0].CGColor];
    fade.locations = @[@0, @0.78, @1];
    _title = [UILabel new];
    _title.textAlignment = NSTextAlignmentCenter;
    _title.textColor = SGInk();
    [self addSubview:_title];
    return self;
}
@end

static const CGFloat kHeadTop = 6, kHeadGap = 4, kHeadFoot = 14, kTopOverhang = 18, kPinnedGap = 6;

static CGFloat fitted(UILabel *label, CGFloat width) {
    return label.hidden || !label.text.length ? 0 : ceil([label sizeThatFits:CGSizeMake(width, CGFLOAT_MAX)].height);
}

void SGRiseIn(UIView *view, NSUInteger order) {
    if (!SGMenuMotion()) return;
    view.alpha = 0;
    view.transform = CGAffineTransformMakeTranslation(0, 18);
    [UIView animateWithDuration:0.5 delay:0.025 * MIN(order, 14) usingSpringWithDamping:0.86 initialSpringVelocity:0
                        options:UIViewAnimationOptionAllowUserInteraction animations:^{
        view.alpha = 1;
        view.transform = CGAffineTransformIdentity;
    } completion:nil];
}

@implementation SGPage {
    UIView *_head;
    UILabel *_headTitle, *_headNote;
    SGPageTop *_top;
    CGFloat _inset, _pinnedFull;
    UIView *_pinnedLid;   // the page's ground over the gap between the bar and what is pinned, where rows would show
    BOOL _arrived;
    NSMutableSet<NSIndexPath *> *_risen;
}

// Flat rows on the page's own ground, with nothing between them but air.
- (void)viewDidLoad {
    [super viewDidLoad];
    SGDressPage(self.view);
    self.tableView.backgroundColor = SGPageBackground();
    self.tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
    self.tableView.sectionHeaderTopPadding = 0;
    // The system's margins are 16 or 20 by the phone and the SDK; the rows' own content adds its edge to this one.
    self.viewRespectsSystemMinimumLayoutMargins = NO;
    self.tableView.layoutMargins = UIEdgeInsetsMake(0, SGPageEdge - SGRowEdge, 0, SGPageEdge - SGRowEdge);
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    self.navigationItem.backButtonDisplayMode = UINavigationItemBackButtonDisplayModeMinimal;
    self.navigationItem.title = @"";   // the page writes its own, large; -placeHead gives the bar the small one

    _head = [UIView new];
    _headTitle = [UILabel new];
    _headTitle.textAlignment = NSTextAlignmentCenter;
    _headTitle.numberOfLines = 2;
    _headTitle.adjustsFontSizeToFitWidth = YES;
    _headTitle.minimumScaleFactor = 0.7;
    _headTitle.textColor = SGInk();
    _headTitle.accessibilityTraits = UIAccessibilityTraitHeader;
    _headNote = [UILabel new];
    _headNote.textAlignment = NSTextAlignmentCenter;
    _headNote.numberOfLines = 0;
    _headNote.textColor = SGGrey();
    [_head addSubview:_headTitle];
    [_head addSubview:_headNote];
    [self.tableView addSubview:_head];
    _top = [SGPageTop new];
    _top.layer.zPosition = 6;
    [self.tableView addSubview:_top];
    _risen = [NSMutableSet set];
    if (SGPageLight()) SGPageLightStatus(self.view);
}

#pragma mark - the title block

- (void)setPageNote:(NSString *)note {
    _pageNote = [note copy];
    if (self.isViewLoaded) [self layOutHead];
}

- (void)setPageAccessory:(UIView *)accessory {
    if (_pageAccessory == accessory) return;
    [_pageAccessory removeFromSuperview];
    _pageAccessory = accessory;
    if (self.isViewLoaded) [self layOutHead];
}

- (void)setPagePinned:(UIView *)pinned {
    if (_pagePinned == pinned) return;
    [_pagePinned removeFromSuperview];
    _pagePinned = pinned;
    _pinnedFull = pinned.bounds.size.height;
    [_pinnedLid removeFromSuperview];
    _pinnedLid = [UIView new];
    _pinnedLid.backgroundColor = SGPageBackground();
    _pinnedLid.hidden = YES;
    [pinned insertSubview:_pinnedLid atIndex:0];
    if (self.isViewLoaded) [self layOutHead];
}

- (void)setHeadFolded:(BOOL)folded {
    if (_headFolded == folded) return;
    _headFolded = folded;
    if (!self.isViewLoaded) return;
    if (!SGMenuMotion()) { [self layOutHead]; return; }
    [UIView animateWithDuration:0.38 delay:0 usingSpringWithDamping:0.9 initialSpringVelocity:0
                        options:UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionBeginFromCurrentState
                     animations:^{ [self layOutHead]; } completion:nil];
}

- (CGFloat)headHeight { return _inset; }

// The block sits over the first row at negative y, in room the table's inset makes for it, so the table's own header
// stays each page's to use.
- (void)layOutHead {
    UITableView *table = self.tableView;
    CGFloat width = table.bounds.size.width;
    if (width < 1 || !_head) return;
    CGFloat side = SGPageEdge, room = width - 2 * side;
    _headTitle.font = SGPageTitleFont();
    _headNote.font = SGSubtitleFont();
    if (![_headTitle.text isEqualToString:self.title ?: @""]) _headTitle.text = self.title;
    _headNote.text = self.pageNote;
    _headNote.hidden = !self.pageNote.length;
    CGFloat title = self.headFolded ? 0 : MIN(fitted(_headTitle, room), ceil(2 * _headTitle.font.lineHeight));
    CGFloat note = self.headFolded ? 0 : fitted(_headNote, room);
    _headTitle.alpha = _headNote.alpha = self.headFolded ? 0 : 1;
    CGFloat accessory = self.pageAccessory ? self.pageAccessory.bounds.size.height + 14 : 0;
    CGFloat block = kHeadTop + title + (note > 0 ? kHeadGap + note : 0) + accessory + kHeadFoot;
    CGFloat height = block + (self.pagePinned ? _pinnedFull + 8 : 0);
    if (self.pageAccessory && self.pageAccessory.superview != _head) [_head addSubview:self.pageAccessory];
    if (self.pagePinned && self.pagePinned.superview != table) {
        self.pagePinned.layer.zPosition = 4;
        [table addSubview:self.pagePinned];
    }
    // By bounds and centre: the block grows a little as the page is pulled down.
    _head.bounds = CGRectMake(0, 0, width, block);
    _head.center = CGPointMake(width / 2, -height + block / 2);
    _headTitle.transform = CGAffineTransformIdentity;
    _headTitle.frame = CGRectMake(side, kHeadTop, room, title);
    _headNote.frame = CGRectMake(side, kHeadTop + title + kHeadGap, room, note);
    if (self.pageAccessory) self.pageAccessory.frame = CGRectMake(0, block - kHeadFoot - accessory + 14, width, accessory - 14);
    if (fabs(height - _inset) >= 0.5) {
        CGFloat before = table.adjustedContentInset.top;
        BOOL atTop = !_arrived || table.contentOffset.y <= -before + 1;
        UIEdgeInsets inset = table.contentInset, bar = table.verticalScrollIndicatorInsets;
        inset.top += height - _inset;
        table.contentInset = inset;
        bar.top = 0;
        table.verticalScrollIndicatorInsets = bar;
        _inset = height;
        if (atTop) table.contentOffset = CGPointMake(table.contentOffset.x, -table.adjustedContentInset.top);
    }
    [self placeHead];
}

// Each step of a scroll: the block fades as it goes under the top of the screen, the small title comes in after it, and
// what is pinned stays under the bar at whatever height is left to it.
- (void)placeHead {
    UITableView *table = self.tableView;
    if (!_head || _head.bounds.size.height < 1) return;
    CGFloat safe = table.safeAreaInsets.top, y = table.contentOffset.y;
    CGFloat gone = y + _inset + safe;   // how far the page has been scrolled from its top
    CGFloat names = MAX(1, self.headFolded ? _head.bounds.size.height : CGRectGetMaxY(_headTitle.frame));
    BOOL motion = SGMenuMotion();
    _head.alpha = MAX(0, MIN(1, 1 - (gone - names * 0.25) / (names * 0.75)));
    CGFloat grow = motion && gone < 0 ? 1 + MIN(0.06, -gone / 1400) : 1;
    _headTitle.transform = CGAffineTransformMakeScale(grow, grow);
    CGFloat shown = MAX(0, MIN(1, (gone - names * 0.8) / 14));
    BOOL owns = SGPageOwnsBar(self);
    // Back's circle is taller than the bar it stands in, and what is pinned goes under both.
    CGFloat roomy = owns ? MAX(safe, table.window.safeAreaInsets.top + 44) : safe;
    CGFloat height = roomy + (self.pagePinned ? kPinnedGap : kTopOverhang);
    _top.hidden = !owns;
    // Solid down to the bar's foot, so no row reads through under the small title; only the overhang fades.
    NSArray *solid = @[@0, @(roomy / MAX(1, height)), @1];
    if (![((CAGradientLayer *)_top.layer).locations isEqualToArray:solid]) ((CAGradientLayer *)_top.layer).locations = solid;
    _top.frame = CGRectMake(0, y, table.bounds.size.width, height);
    _top.alpha = MAX(0, MIN(1, gone / 12));
    _top.title.font = SGCappedFont([UIFont systemFontOfSize:17 weight:UIFontWeightSemibold], 20);
    _top.title.text = self.title;
    _top.title.alpha = shown;
    _top.title.frame = CGRectMake(64, roomy - 44 + (1 - shown) * 6, MAX(1, table.bounds.size.width - 128), 44);
    NSString *bar = owns || shown < 0.5 ? @"" : self.title;
    if (![self.navigationItem.title ?: @"" isEqualToString:bar ?: @""]) self.navigationItem.title = bar;

    UIView *pinned = self.pagePinned;
    if (!pinned) return;
    CGFloat least = self.pinnedLeast > 0 ? MIN(self.pinnedLeast, _pinnedFull) : _pinnedFull;
    CGFloat rest = -_pinnedFull - 8;   // where it lies with the page at its top
    CGFloat roof = y + roomy + kPinnedGap;
    CGFloat past = roof - rest;
    CGFloat now = past <= 0 ? _pinnedFull : MAX(least, _pinnedFull - past);
    CGRect frame = CGRectMake(0, MAX(rest, roof), table.bounds.size.width, now);
    if (!CGRectEqualToRect(pinned.frame, frame)) pinned.frame = frame;
    _pinnedLid.hidden = past <= 0;
    _pinnedLid.frame = CGRectMake(0, -16, frame.size.width, 16);
    // Drawn over the rows by its zPosition; a touch goes by the order of the views, which the table adds its rows to.
    NSArray<UIView *> *views = table.subviews;
    NSUInteger mine = [views indexOfObjectIdenticalTo:pinned];
    for (NSUInteger i = mine + 1; i < views.count; i++) {
        if (![views[i] isKindOfClass:UITableViewCell.class] && ![views[i] isKindOfClass:UITableViewHeaderFooterView.class]) continue;
        [table bringSubviewToFront:pinned];
        break;
    }
}

- (void)viewSafeAreaInsetsDidChange {
    [super viewSafeAreaInsetsDidChange];
    if (!_arrived && _inset > 0) self.tableView.contentOffset = CGPointMake(0, -self.tableView.adjustedContentInset.top);
    [self placeHead];
}

#pragma mark - the page's passes

// Every pushed settings page shares the same navigation chrome, not only
// the pages built from SGModSection rows. The helpers gate the platform/look.
- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    SGDressPageBar(self);
    [self layOutHead];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    [self layOutHead];
    SGDressPageBar(self);
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    SGDressPageBar(self);
    // Rows that come after this are scrolled to, and are simply there.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        self->_arrived = YES;
        for (UITableViewCell *cell in self.tableView.visibleCells) [cell setNeedsLayout];
    });
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    SGUndressPageBar(self);
}

- (void)scrollViewDidScroll:(UIScrollView *)scrollView {
    [self placeHead];
    SGPlacePageBar(self);
}

#pragma mark - rows

- (void)tableView:(UITableView *)table willDisplayCell:(UITableViewCell *)cell forRowAtIndexPath:(NSIndexPath *)path {
    // The press is the page's own (below), so the gray a selected cell is washed in goes.
    if (!cell.selectedBackgroundView || cell.selectedBackgroundView.tag != 71) {
        UIView *clear = [UIView new];
        clear.tag = 71;
        cell.selectedBackgroundView = clear;
    }
    // No card under a row, whatever the table's style would put there; opaque, so a row being dragged hides what it passes.
    cell.backgroundColor = SGPageBackground();
    // A cell of the height the table had guessed is laid out once, before it stands in the table, and the system then puts
    // its accessory back where it wants it; a second pass is the one that lasts (SGRowCell).
    [cell setNeedsLayout];
    if (_arrived || [_risen containsObject:path]) return;
    [_risen addObject:path];
    SGRiseIn(cell, _risen.count);
}

static void press(UITableViewCell *cell, BOOL down) {
    if (!cell || cell.selectionStyle == UITableViewCellSelectionStyleNone) return;
    BOOL motion = SGMenuMotion();
    [UIView animateWithDuration:down ? 0.12 : 0.42 delay:0 usingSpringWithDamping:down ? 1 : 0.62 initialSpringVelocity:0
                        options:UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionBeginFromCurrentState animations:^{
        cell.transform = down && motion ? CGAffineTransformMakeScale(0.965, 0.965) : CGAffineTransformIdentity;
        cell.alpha = down ? 0.55 : 1;
    } completion:nil];
}

// A heading comes up with the rows under it, a little ahead of them.
- (void)tableView:(UITableView *)table willDisplayHeaderView:(UIView *)view forSection:(NSInteger)section {
    NSIndexPath *path = [NSIndexPath indexPathForRow:NSNotFound inSection:section];
    if (_arrived || [_risen containsObject:path]) return;
    [_risen addObject:path];
    SGRiseIn(view, _risen.count);
}

- (void)tableView:(UITableView *)table didHighlightRowAtIndexPath:(NSIndexPath *)path {
    press([table cellForRowAtIndexPath:path], YES);
}

- (void)tableView:(UITableView *)table didUnhighlightRowAtIndexPath:(NSIndexPath *)path {
    press([table cellForRowAtIndexPath:path], NO);
}

- (void)traitCollectionDidChange:(UITraitCollection *)previous {
    [super traitCollectionDidChange:previous];
    if (![previous.preferredContentSizeCategory isEqualToString:self.traitCollection.preferredContentSizeCategory]) {
        [self layOutHead];
        [self.tableView reloadData];
    }
}

- (NSString *)spt_pageIdentifier {
    return @"spotifyglass";
}

- (NSURL *)spt_pageURI {
    return [NSURL URLWithString:@"spotify:internal:spotifyglass"];
}

@end

void SGRegisterPages(void) {
    // Swift's own name for the protocol, which is what the runtime registers it under.
    Protocol *page = objc_getProtocol("_TtP19Tome_PageAttributes17SPTPageController_") ?: objc_getProtocol("SPTPageController");
    sg_pagesConform = page && class_addProtocol(SGPage.class, page);
    if (!sg_pagesConform) SGLog(@"SPTPageController not found, the mod's pages are presented instead of pushed");
}

void SGShowPage(UIViewController *owner, UIViewController *page) {
    if (owner.navigationController && sg_pagesConform) [owner.navigationController pushViewController:page animated:YES];
    else {
        UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:page];
        SGPresentPage(nav);
        [owner presentViewController:nav animated:YES completion:nil];
    }
}
