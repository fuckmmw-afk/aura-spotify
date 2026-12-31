// Original Aura contributions © 2026 fuckmmw. See /NOTICE for the GPL v3 §7(b) attribution term.
#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Shared/Navigation/Links.h"
#import "MusicLibrary.h"

@interface SGRMusicLibrary ()
@property(nonatomic, strong) NSArray<UIButton *> *rows;
@property(nonatomic, strong) NSHashTable<UIView *> *parked;
@end

@implementation SGRMusicLibrary
- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    _parked = [NSHashTable weakObjectsHashTable];
    _toggle = [UIButton buttonWithType:UIButtonTypeSystem];
    _toggle.tintColor = SGRLightPair(SGRAccent(), SGRMusicInk());
    _toggle.backgroundColor = SGRMusicFill();
    _toggle.layer.cornerCurve = kCACornerCurveContinuous;
    _toggle.layer.cornerRadius = 22;
    [_toggle setPreferredSymbolConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:17 weight:UIImageSymbolWeightSemibold] forImageInState:UIControlStateNormal];
    [_toggle addTarget:self action:@selector(changeMode) forControlEvents:UIControlEventTouchUpInside];
    [self updateToggle];

    NSArray *names = @[SGL(@"Playlists"), SGL(@"Artists"), SGL(@"Albums"), SGL(@"Songs")];
    NSArray *symbols = @[@"music.note.list", @"mic.fill", @"square.stack.fill", @"music.note"];
    NSMutableArray *rows = [NSMutableArray array];
    for (NSUInteger i = 0; i < names.count; i++) {
        UIButton *row = [UIButton buttonWithType:UIButtonTypeCustom];
        row.tag = i;
        row.accessibilityLabel = names[i];
        row.accessibilityIdentifier = [@"Aura.Library." stringByAppendingString:symbols[i]];
        [row addTarget:self action:@selector(openRow:) forControlEvents:UIControlEventTouchUpInside];
        UIImageView *icon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:symbols[i]
            withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:22 weight:UIImageSymbolWeightSemibold]]];
        icon.contentMode = UIViewContentModeScaleAspectFit;
        icon.tintColor = SGRLightPair(SGRAccent(), SGRMusicInk());
        icon.tag = 11;
        [row addSubview:icon];
        UILabel *title = [UILabel new];
        title.text = names[i];
        title.textColor = SGRMusicInk();
        title.font = [UIFont systemFontOfSize:17 weight:UIFontWeightRegular];
        title.tag = 12;
        [row addSubview:title];
        UIImageView *arrow = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"chevron.right"
            withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:13 weight:UIImageSymbolWeightBold]]];
        arrow.contentMode = UIViewContentModeCenter;
        arrow.tintColor = [SGRMusicInk() colorWithAlphaComponent:0.28];
        arrow.tag = 13;
        [row addSubview:arrow];
        UIView *line = [UIView new];
        line.tag = 14;
        line.backgroundColor = [SGRMusicInk() colorWithAlphaComponent:0.16];
        line.userInteractionEnabled = NO;
        [row addSubview:line];
        [self addSubview:row];
        [rows addObject:row];
    }
    _rows = rows;
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = self.bounds.size.width;
    CGFloat px = 1 / MAX(1, self.window.screen.scale ?: UIScreen.mainScreen.scale);
    for (UIButton *row in _rows) {
        row.frame = CGRectMake(0, 52 * row.tag, width, 52);
        [row viewWithTag:11].frame = CGRectMake(20, 14, 24, 24);
        [row viewWithTag:12].frame = CGRectMake(61, 0, MAX(0, width - 105), 52);
        [row viewWithTag:13].frame = CGRectMake(width - 36, 0, 18, 52);
        [row viewWithTag:14].frame = CGRectMake(61, 52 - px, MAX(0, width - 77), px);
    }
}

- (void)updateToggle {
    [_toggle setImage:[UIImage systemImageNamed:_expanded ? @"checkmark" : @"checklist"] forState:UIControlStateNormal];
    _toggle.accessibilityLabel = _expanded ? SGL(@"Done") : SGL(@"Library filters");
}

- (void)changeMode {
    _expanded = !_expanded;
    [self updateToggle];
    for (UIView *control in _parked) {
        control.alpha = 1;
        control.layer.mask = nil;
        control.userInteractionEnabled = YES;
        control.accessibilityElementsHidden = NO;
    }
    [_parked removeAllObjects];
    [_page setNeedsLayout];
    [_page layoutIfNeeded];
    UIScrollView *list = (UIScrollView *)self.superview;
    if ([list isKindOfClass:UIScrollView.class])
        [list setContentOffset:CGPointMake(list.contentOffset.x, -list.adjustedContentInset.top) animated:NO];
}

- (void)openRow:(UIButton *)sender {
    NSArray *routes = @[@"spotify:playlists", @"spotify:collection:artists", @"spotify:collection:albums", @"spotify:collection:tracks"];
    NSURL *url = [NSURL URLWithString:routes[sender.tag]];
    if (SGSpotifyURIRoute(url, NULL) != SGLinkRouteNone && SGOpenSpotifyURI(url)) return;
    // Some releases expose the collection only through a filter chip.
    if (!_expanded) [self changeMode];
    UIView *chip = SGFirstView(_filters, ^BOOL(UIView *view) {
        if (!SGClassNamed(view.class, @"FilterChipView")) return NO;
        return SGFirstView(view, ^BOOL(UIView *v) {
            if (![v isKindOfClass:UILabel.class]) return NO;
            NSString *text = ((UILabel *)v).text;
            return [text isEqual:sender.accessibilityLabel] || (sender.tag == 1 && [text isEqual:@"Исполнители"]);
        }) != nil;
    });
    if (chip) SGRActivate(chip);
}

- (void)placeIn:(UIScrollView *)list {
    if (self.superview != list) [list addSubview:self];
    self.hidden = _expanded;
    CGFloat alpha = _expanded ? 1 : 0;
    if (_filters.alpha != alpha) _filters.alpha = alpha;
    _filters.accessibilityElementsHidden = !_expanded;
    CGRect frame = CGRectMake(0, -216, list.bounds.size.width, 208);
    if (!CGRectEqualToRect(self.frame, frame)) self.frame = frame;
}

- (void)prepareControls:(NSMutableArray<UIView *> *)controls plus:(UIView *)plus {
    if (_expanded || ![controls containsObject:plus]) return;
    for (UIView *control in controls) {
        if (control == plus) continue;
        [_parked addObject:control];
        if (control.alpha != 0) control.alpha = 0;
        // Spotify fades the avatar in after its picture lands, writing its alpha over ours: an empty mask stays.
        if (!control.layer.mask) control.layer.mask = [CALayer layer];
        if (control.userInteractionEnabled) control.userInteractionEnabled = NO;
        if (!control.accessibilityElementsHidden) control.accessibilityElementsHidden = YES;
    }
    [controls removeAllObjects];
    [controls addObject:plus];
}

- (void)placeToggleAt:(CGFloat)middle {
    CGRect frame = CGRectMake(_header.bounds.size.width - 60, round(middle - 22), 44, 44);
    if (!CGRectEqualToRect(_toggle.frame, frame)) _toggle.frame = frame;
    if (_toggle.superview != _header) [_header addSubview:_toggle];
    else if (_header.subviews.lastObject != _toggle) [_header bringSubviewToFront:_toggle];
}
@end
