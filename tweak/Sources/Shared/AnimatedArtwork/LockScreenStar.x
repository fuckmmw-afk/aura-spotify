// The star uses the collection subscription also used by ArtistFollow.
// Only Spotify's confirmed state should light it. Keep the optional artwork
// action separate, and leave the remote commands alone in Spotify mode.
#import <MediaPlayer/MediaPlayer.h>
#import <stdatomic.h>
#import "Core/SGCore.h"
#import "AnimatedArtwork.h"
#import "Shared/Player/PlayerState.h"
#import "Shared/HeadGestures/HeadGestures.h"

@protocol SGStarCollection <NSObject>
- (id)stateProvider;
- (id)subscribeCollectionStateForURL:(NSURL *)url completion:(void (^)(id, NSError *))handler;
- (void)removeURL:(NSURL *)url showUIConfirmation:(BOOL)show completion:(id)completion;
+ (id)saved;
- (BOOL)contains:(id)state;
@end

static NSString *const kLikeDislikeFlag = @"ios-feature-lockscreen.like_dislike_enabled";
static BOOL sg_artwork;
static MPFeedbackCommand *sg_like;
static id sg_target, sg_subscription;
static NSString *sg_track;
static NSUInteger sg_generation, sg_request;
static BOOL sg_known, sg_saved, sg_pending;
static _Atomic bool sg_enabled, sg_active;

static void paintStar(void);
static void observeTrack(BOOL refresh, NSUInteger attempt);

static NSString *currentTrack(void) {
    NSString *uri = SGURIString(SGPlayerState().track.URI);
    return [uri hasPrefix:@"spotify:track:"] ? uri : nil;
}

static void observeTrack(BOOL refresh, NSUInteger attempt) {
    NSString *uri = currentTrack();
    BOOL changed = ![sg_track isEqual:uri] && (sg_track || uri);
    if (!changed && !refresh && (sg_subscription || !uri)) return;
    if (changed) {
        sg_track = [uri copy];
        sg_known = sg_saved = sg_pending = NO;
        sg_request++;
    }
    NSUInteger generation = ++sg_generation;
    if ([sg_subscription respondsToSelector:@selector(cancel)]) [sg_subscription cancel];
    sg_subscription = nil;
    if (!uri) return;
    id<SGStarCollection> platform = SGTrackCollectionPlatform();
    id<SGStarCollection> provider = [platform respondsToSelector:@selector(stateProvider)] ? [platform stateProvider] : nil;
    Class cls = NSClassFromString(@"SPTCollectionPlatformState");
    id saved = [cls respondsToSelector:@selector(saved)] ? [(Class<SGStarCollection>)cls saved] : nil;
    if (saved && [provider respondsToSelector:@selector(subscribeCollectionStateForURL:completion:)]) {
        sg_subscription = [provider subscribeCollectionStateForURL:[NSURL URLWithString:uri] completion:^(id state, NSError *error) {
            BOOL readable = !error && [state respondsToSelector:@selector(contains:)];
            BOOL liked = readable && [(id<SGStarCollection>)state contains:saved];
            dispatch_async(dispatch_get_main_queue(), ^{
                if (generation != sg_generation || ![uri isEqual:currentTrack()]) return;
                if (readable) {
                    if (sg_pending && (!sg_known || liked != sg_saved)) sg_pending = NO;
                    sg_known = YES;
                    sg_saved = liked;
                    paintStar();
                } else if (attempt < 4) {
                    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC), dispatch_get_main_queue(), ^{
                        if (generation == sg_generation) observeTrack(YES, attempt + 1);
                    });
                }
            });
        }];
    }
    // A cold launch can deliver the track before the collection platform.
    if (!sg_subscription && attempt < 6) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * (attempt + 1) * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            if (generation != sg_generation) return;
            observeTrack(YES, attempt + 1);
            paintStar();
        });
    }
}

static void toggleStar(void) {
    if (sg_artwork) {
        SGLockArtwork choice = SGLockScreenArtwork();
        if (choice == SGLockArtworkOff) return;
        BOOL lyrics = SGLockArtworkShowsLyrics(choice);
        SGLockArtwork back = (SGLockArtwork)SGInt(SGKeyLockScreenStarBack, SGLockArtworkOff);
        BOOL valid = back > SGLockArtworkOff && back <= SGLockArtworkMotionLyrics && SGLockArtworkShowsLyrics(back) != lyrics;
        SGSetInt(SGKeyLockScreenStarBack, choice);
        SGSetInt(SGKeyLockScreenArtwork, valid ? back : lyrics ? SGLockArtworkMotion : SGLockArtworkLyrics);
        paintStar();
        return;
    }
    if (sg_pending || ![sg_track isEqual:currentTrack()]) return;
    id<SGStarCollection> platform = SGTrackCollectionPlatform();
    if (!platform) return;
    NSUInteger request = ++sg_request;
    sg_pending = YES;
    // Without a confirmed state a tap may add the track, never remove it.
    if (sg_known && sg_saved) {
        if (![platform respondsToSelector:@selector(removeURL:showUIConfirmation:completion:)]) {
            sg_pending = NO;
            return;
        }
        [platform removeURL:[NSURL URLWithString:sg_track] showUIConfirmation:NO completion:^{}];
    } else if (!SGLikePlayingTrack()) {
        sg_pending = NO;
        return;
    }
    // Missed updates (including rejected changes) are reconciled via a
    // fresh subscription. Never synthesize success from the button press.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 2 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        if (request != sg_request || !sg_pending) return;
        sg_pending = NO;
        observeTrack(YES, 0);
        paintStar();
    });
}

static void paintStar(void) {
    BOOL enabled = sg_artwork ? SGLockScreenArtwork() != SGLockArtworkOff : sg_track && SGTrackCollectionPlatform();
    BOOL active = enabled && (sg_artwork ? SGLockArtworkShowsLyrics(SGLockScreenArtwork()) : sg_known && sg_saved);
    atomic_store(&sg_enabled, enabled);
    atomic_store(&sg_active, active);
    if (!sg_like) sg_like = MPRemoteCommandCenter.sharedCommandCenter.likeCommand;
    if (!sg_target) {
        sg_target = [sg_like addTargetWithHandler:^MPRemoteCommandHandlerStatus(MPRemoteCommandEvent *event) {
            if (!atomic_load(&sg_enabled)) return MPRemoteCommandHandlerStatusNoActionableNowPlayingItem;
            if (NSThread.isMainThread) toggleStar();
            else dispatch_async(dispatch_get_main_queue(), ^{ toggleStar(); });
            return MPRemoteCommandHandlerStatusSuccess;
        }];
        sg_like.localizedTitle = sg_artwork ? SGL(@"Lock screen lyrics") : SGL(@"Liked Songs");
    }
    if (sg_like.enabled != enabled) sg_like.enabled = enabled;
    if (sg_like.active != active) sg_like.active = active;
}

// Spotify resets MediaPlayer while rebuilding the player, sometimes with
// no subsequent track change. Restore only our own target after a reset.
%hook MPRemoteCommand
- (void)setEnabled:(BOOL)enabled {
    if (sg_like && self == sg_like) enabled = atomic_load(&sg_enabled);
    %orig(enabled);
}
- (void)removeTarget:(id)target {
    id removed = sg_like && self == sg_like && (!target || target == sg_target) ? sg_target : nil;
    %orig;
    if (removed) dispatch_async(dispatch_get_main_queue(), ^{
        if (sg_target != removed) return;
        sg_target = nil;
        paintStar();
    });
}
%end

%hook MPFeedbackCommand
- (void)setActive:(BOOL)active {
    if (sg_like && self == sg_like) active = atomic_load(&sg_active);
    %orig(active);
}
%end

@interface SGLockScreenStar : NSObject <SGPlayerStateObserver>
@end
@implementation SGLockScreenStar
- (void)playerStateDidChange:(SPTPlayerState *)state {
    if (!sg_artwork) observeTrack(NO, 0);
    paintStar();
}
@end

%ctor {
    if (@available(iOS 26.0, *)) {
        NSInteger mode = SGInt(SGKeyLockScreenStarAction, 0);
        if (mode == 2) return;
        sg_artwork = mode == 1;
        SGRegisterFlagForcer(YES, ^id(NSString *key) {
            return [key isEqual:kLikeDislikeFlag] ? @NO : nil;
        }, ^id(NSString *key) {
            return SGInt(SGKeyLockScreenStarAction, 0) != 2 && [key isEqual:kLikeDislikeFlag] ? @NO : nil;
        });
        %init;
        static SGLockScreenStar *observer;
        observer = [SGLockScreenStar new];
        SGAddPlayerStateObserver(observer);
        [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidBecomeActiveNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
            if (!sg_artwork) observeTrack(YES, 0);
            paintStar();
        }];
        if (sg_artwork) {
            [NSNotificationCenter.defaultCenter addObserverForName:NSUserDefaultsDidChangeNotification object:nil queue:nil usingBlock:^(NSNotification *note) {
                SGPrefsChanged();
                dispatch_async(dispatch_get_main_queue(), ^{ paintStar(); });
            }];
        }
    }
}
