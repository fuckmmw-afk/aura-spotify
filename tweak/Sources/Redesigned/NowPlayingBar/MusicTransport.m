// Reuse the two adjacent Save and Play slots on a music track. The native
// controls stay in their stack so Spotify continues to own layout and swipes.
// A long press on Next invokes the original Save action.
#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Shared/Player/PlayerState.h"
#import "NowPlayingBar.h"

static char kTransport, kSave, kPlay;

@interface SGRMusicTransport : UIView <SGPlayerStateObserver>
@property(nonatomic, weak) UIView *save, *play;
@property(nonatomic, strong) UIButton *toggle, *next;
@property(nonatomic) BOOL paused;
@property(nonatomic) BOOL hasState;
- (void)restore;
@end

@implementation SGRMusicTransport
- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    _toggle = [UIButton buttonWithType:UIButtonTypeSystem];
    _next = [UIButton buttonWithType:UIButtonTypeSystem];
    for (UIButton *button in @[_toggle, _next]) {
        button.tintColor = SGRMusicInk();
        [button setPreferredSymbolConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:20 weight:UIImageSymbolWeightMedium]
                                       forImageInState:UIControlStateNormal];
        [self addSubview:button];
    }
    [_toggle addTarget:self action:@selector(toggleSong) forControlEvents:UIControlEventTouchUpInside];
    [_next setImage:[UIImage systemImageNamed:@"forward.fill"] forState:UIControlStateNormal];
    _next.accessibilityLabel = SGL(@"Next track");
    [_next addTarget:self action:@selector(skipSong) forControlEvents:UIControlEventTouchUpInside];
    [_next addGestureRecognizer:[[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(held:)]];
    SGAddPlayerStateObserver(self);
    return self;
}

- (void)toggleSong {
    id<SPTPlayer> player = SGPlayer();
    if (SGPlayerState().isPaused) {
        if ([player respondsToSelector:@selector(resume:)]) [player resume:nil];
    } else if ([player respondsToSelector:@selector(pause:)]) [player pause:nil];
}

- (void)skipSong {
    id<SPTPlayer> player = SGPlayer();
    if ([player respondsToSelector:@selector(skipToNextTrackWithOptions:)]) [player skipToNextTrackWithOptions:nil];
}

- (void)held:(UILongPressGestureRecognizer *)press {
    if (press.state == UIGestureRecognizerStateBegan) SGRActivate(self.save);
}

- (void)playerStateDidChange:(SPTPlayerState *)state {
    if (!_hasState || _paused != state.isPaused) {
        _hasState = YES;
        _paused = state.isPaused;
        [_toggle setImage:[UIImage systemImageNamed:_paused ? @"play.fill" : @"pause.fill"] forState:UIControlStateNormal];
        _toggle.accessibilityLabel = SGL(_paused ? @"Play" : @"Pause");
    }
    if (self.superview && ![SGURIString(state.track.URI) hasPrefix:@"spotify:track:"]) [self restore];
}

- (void)restore {
    _play.layer.opacity = 1;
    _save.layer.opacity = 1;
    _play.accessibilityElementsHidden = NO;
    _save.accessibilityElementsHidden = NO;
    _play = nil;
    _save = nil;
    [self removeFromSuperview];
}
@end

void SGRMusicTransportIn(UIView *bar) {
    if (!bar || !SG_AURA_CLASSIC) return;
    SGRMusicTransport *pair = objc_getAssociatedObject(bar, &kTransport);
    id player = SGPlayer();
    SPTPlayerState *state = SGPlayerState();
    if (!SGEnabled(SGRKeyMusicTransport) || ![SGURIString(state.track.URI) hasPrefix:@"spotify:track:"] ||
        ![player respondsToSelector:@selector(skipToNextTrackWithOptions:)] ||
        ![player respondsToSelector:@selector(pause:)] || ![player respondsToSelector:@selector(resume:)]) {
        [pair restore];
        return;
    }
    UIView *save = SGRFindByIdentifier(bar, @"Components.UI.AddToButton", &kSave);
    UIView *play = SGRFindByIdentifier(bar, @"now-playing-bar-play-button", &kPlay);
    if (pair && (save != pair.save || play != pair.play)) [pair restore];
    if (!save || !play || save.hidden || play.hidden || !bar.window) {
        [pair restore];
        return;
    }
    CGRect a = SGFrameIn(save, bar), b = SGFrameIn(play, bar);
    CGFloat gap = CGRectGetMidX(b) - CGRectGetMidX(a);
    CGFloat midY = CGRectGetMidY(b);
    if (gap < 38 || gap > 60 || fabs(CGRectGetMidY(a) - midY) > 5 ||
        a.size.width < 18 || b.size.width < 18 || CGRectGetMidX(a) < bar.bounds.size.width / 2 ||
        midY < 20 || midY > bar.bounds.size.height - 20) {
        [pair restore];
        return;
    }
    if (!pair) {
        pair = [SGRMusicTransport new];
        objc_setAssociatedObject(bar, &kTransport, pair, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    pair.save = save;
    pair.play = play;
    [pair playerStateDidChange:state];
    if (pair.superview != bar) [bar addSubview:pair];
    else if (bar.subviews.lastObject != pair) [bar bringSubviewToFront:pair];
    CGFloat slot = MIN(gap, 46);
    pair.frame = CGRectMake(CGRectGetMidX(a) - slot / 2, midY - 22, gap + slot, 44);
    pair.toggle.frame = CGRectMake(0, 0, slot, 44);
    pair.next.frame = CGRectMake(gap, 0, slot, 44);
    for (UIView *view in @[play, save]) {
        if (view.layer.opacity != 0) view.layer.opacity = 0;
        view.accessibilityElementsHidden = YES;
    }
}
