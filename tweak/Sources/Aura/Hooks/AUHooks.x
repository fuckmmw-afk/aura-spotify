// Original Aura contributions © 2026 fuckmmw. See /NOTICE for the GPL v3 §7(b) attribution term.
// The AI effects' hooks (Sources/Aura), installed on the first main queue turn, after every %ctor of the mod has run:
// the player's cover, the glass panes, the lyrics' lines. The Fill background brings itself (UI/AUPlayerFill.m).
#import "Core/SGCore.h"
#import "Aura/Core/AUCore.h"
#import "Aura/Core/AUHost.h"
#import "Aura/Core/AULite.h"
#import "Aura/Core/AUModelManager.h"
#import "Aura/Features/AUPipeline.h"
#import "Aura/Features/AUVoice.h"
#import "Aura/UI/AUCoverEffects.h"
#import "Aura/UI/AULockScreen.h"
#import "Aura/UI/AUTheme.h"
#import "Aura/UI/AUTypeLyrics.h"

%group AuraPlayer
%hook _TtC35CreativeWorkCommons_CoverArtTiltKit16CoverArtTiltView
- (void)layoutSubviews {
    %orig;
    AUCoverEffectsTiltLaidOut((UIView *)self);
}
- (void)didMoveToWindow {
    %orig;
    AUCoverEffectsTiltLaidOut((UIView *)self);
}
%end
%end

%group AuraGlass
%hook UIVisualEffectView
- (instancetype)initWithEffect:(UIVisualEffect *)effect {
    UIVisualEffectView *view = %orig;
    if (view) AUThemeRemember(view, effect);
    return view;
}
- (void)setEffect:(UIVisualEffect *)effect {
    %orig(AUThemeEffectFor((UIVisualEffectView *)self, effect));
}
- (void)didMoveToWindow {
    %orig;
    AUThemeViewMoved((UIVisualEffectView *)self);
}
%end
%end

%group AuraTypeLyrics
%hook SGRKaraokeView
- (void)layoutSubviews {
    %orig;
    AUTypeLyricsKaraokeLaidOut((UIView *)self);
}
- (void)didMoveToWindow {
    %orig;
    AUTypeLyricsKaraokeLaidOut((UIView *)self);
}
%end
%end

static void start(void) {
    double started = AUNowMs();
    AUSystemStart();
    AULiteStart();
    AUHostFollowTrack();
    [AUPipeline.shared start];
    if (NSClassFromString(@"_TtC35CreativeWorkCommons_CoverArtTiltKit16CoverArtTiltView")) %init(AuraPlayer);
    else AULog(@"no CoverArtTiltView in this Spotify: effects on the Fill background only");
    AUCoverEffectsStart();
    %init(AuraTypeLyrics);
    AUTypeLyricsStart();
    if (NSClassFromString(@"UIGlassEffect")) %init(AuraGlass);
    AUThemeStart();
    AULockScreenStart();
    AULog(@"AI effects started in %.1f ms on iOS %@, footprint %@, lite %d, models from %@", AUNowMs() - started,
          UIDevice.currentDevice.systemVersion, AUBytes(AUFootprint()), AULite(),
          AUModelManager.shared.serverConfigured ? @"the server" : @"nowhere (no URL in this build)");
}

%ctor {
    if (!AUHostRedesigned()) return;
    // The typewriter's ear on the audio output, before Spotify starts it (read only).
    AUVoiceInstall();
    dispatch_async(dispatch_get_main_queue(), ^{
        if (AUHostOldAuraLoaded()) {
            SGLog(@"aura: the stand-alone Aura.dylib is loaded too, the built-in effects stay off");
            return;
        }
        start();
    });
}
