// Original Aura contributions © 2026 fuckmmw. See /NOTICE for the GPL v3 §7(b) attribution term.
// Reuse the two adjacent Save and Play slots on a music track. The native
// controls stay in their stack so Spotify continues to own layout and swipes.
// A long press on Next invokes the original Save action.
#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Shared/Player/PlayerState.h"
#import "NowPlayingBar.h"
#import "Shared/Lyrics/Lyrics.h"
#import "Shared/HeadGestures/HeadGestures.h"

static id<SPTPlayer> transportPlayer(void) {
    id player = SGPlayer();
    return [player respondsToSelector:@selector(skipToNextTrackWithOptions:)] ? player : SGKaraokePlayer();
}

static char kTransport, kSave, kPlay;

@interface SGRMusicTransport : UIView <SGPlayerStateObserver>
@property(nonatomic, weak) UIView *save, *play, *bar;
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
    id<SPTPlayer> player = transportPlayer();
    if (SGPlayerState().isPaused) {
        if ([player respondsToSelector:@selector(resume:)]) [player resume:nil];
    } else if ([player respondsToSelector:@selector(pause:)]) [player pause:nil];
}

- (void)skipSong {
    id<SPTPlayer> player = transportPlayer();
    if ([player respondsToSelector:@selector(skipToNextTrackWithOptions:)]) [player skipToNextTrackWithOptions:nil];
}

- (void)held:(UILongPressGestureRecognizer *)press {
    if (press.state == UIGestureRecognizerStateBegan && !SGLikePlayingTrack()) SGRActivate(self.save);
}

- (void)playerStateDidChange:(SPTPlayerState *)state {
    [self reflectPlayback:state];
    if (_bar.window && SGEnabled(SGRKeyMusicTransport)) SGRMusicTransportIn(_bar);
    else [self restore];
}

- (void)reflectPlayback:(SPTPlayerState *)state {
    if (!_hasState || _paused != state.isPaused) {
        _hasState = YES;
        _paused = state.isPaused;
        [_toggle setImage:[UIImage systemImageNamed:_paused ? @"play.fill" : @"pause.fill"] forState:UIControlStateNormal];
        _toggle.accessibilityLabel = SGL(_paused ? @"Play" : @"Pause");
    }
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
    if (!SGEnabled(SGRKeyMusicTransport)) { [pair restore]; return; }
    // Register before the first track arrives. No page layout is guaranteed
    // when the initial paused state or a new type of content arrives.
    if (!pair) {
        pair = [SGRMusicTransport new];
        pair.bar = bar;
        objc_setAssociatedObject(bar, &kTransport, pair, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    id player = transportPlayer();
    SPTPlayerState *state = SGPlayerState();
    if (!bar.window || ![SGURIString(state.track.URI) hasPrefix:@"spotify:track:"] ||
        ![player respondsToSelector:@selector(skipToNextTrackWithOptions:)] ||
        ![player respondsToSelector:@selector(pause:)] || ![player respondsToSelector:@selector(resume:)]) {
        [pair restore];
        return;
    }
    UIView *save = SGRFindByIdentifier(bar, @"Components.UI.AddToButton", &kSave);
    UIView *play = SGRFindByIdentifier(bar, @"now-playing-bar-play-button", &kPlay);
    // Some releases label the inner glyph rather than its wrapper. Find the
    // last button on this same horizontal line, never a button in the Jam strip.
    CGFloat width = bar.bounds.size.width;
    if (play && (!save || !SGShownUnder(save, bar))) {
        CGRect anchor = SGFrameIn(play, bar);
        save = SGFirstView(bar, ^BOOL(UIView *v) {
            if ([v isDescendantOfView:pair] || !SGShownUnder(v, bar) || v.bounds.size.width < 14 ||
                v.bounds.size.width > 68 || !SGClassNamed(v.class, @"AddToButton")) return NO;
            CGRect frame = SGFrameIn(v, bar);
            CGFloat dx = CGRectGetMidX(anchor) - CGRectGetMidX(frame);
            return dx >= 32 && dx <= 70 && fabs(CGRectGetMidY(frame) - CGRectGetMidY(anchor)) < 10;
        });
    }
    if (save && (!play || !SGShownUnder(play, bar) || play.bounds.size.width < 1)) {
        CGRect anchor = SGFrameIn(save, bar);
        play = SGFirstView(bar, ^BOOL(UIView *v) {
            if (![v isKindOfClass:UIControl.class] || [v isDescendantOfView:pair] ||
                v.bounds.size.width > 68 || v.bounds.size.width < 16 || !SGShownUnder(v, bar)) return NO;
            CGRect frame = SGFrameIn(v, bar);
            CGFloat dx = CGRectGetMidX(frame) - CGRectGetMidX(anchor);
            return dx >= 32 && dx <= 70 && fabs(CGRectGetMidY(frame) - CGRectGetMidY(anchor)) < 10;
        });
    }
    if (save != pair.save || play != pair.play) [pair restore];
    if (!play || !save || !SGShownUnder(save, bar) || !SGShownUnder(play, bar)) { [pair restore]; return; }
    CGRect a = SGFrameIn(save, bar), b = SGFrameIn(play, bar);
    CGFloat gap = CGRectGetMidX(b) - CGRectGetMidX(a);
    CGFloat midY = CGRectGetMidY(b);
    if (gap < 32 || gap > 70 || fabs(CGRectGetMidY(a) - midY) > 10 ||
        CGRectGetMidX(a) < width / 2 || CGRectGetMidX(b) > width - 12 ||
        midY < 12 || midY > bar.bounds.size.height - 12) {
        [pair restore];
        return;
    }
    pair.save = save;
    pair.play = play;
    [pair reflectPlayback:state];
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
