// Original Aura contributions © 2026 fuckmmw. See /NOTICE for the GPL v3 §7(b) attribution term.
// Aura's defaults: what a fresh install starts with, before anything is switched on the settings pages.
// They are the owner's own choices, taken from a settings export, plus ad blocking and upsell hiding on.
// Registered defaults sit under whatever is stored, so a switch someone flips keeps their value; "Reset all
// settings" sweeps the stored keys and lands back here. Keys are spelt out rather than imported, as Core may
// not import the feature headers that declare them (scripts/check-layers.sh).
#import <Foundation/Foundation.h>

__attribute__((constructor(101))) static void SGRegisterAuraDefaults(void) {
    [NSUserDefaults.standardUserDefaults registerDefaults:@{
        // Ads & privacy
        @"spotifyglass.adblock.ads": @YES,
        @"spotifyglass.adblock.upsells": @YES,

        // The look: the redesigned pages, Music red with artwork-driven player colours.
        @"spotifyglass.redesign": @YES,
        @"spotifyglass.redesign.accent": @0xFA2D48,
        @"spotifyglass.redesign.tabbar.accent": @YES,
        @"spotifyglass.redesign.hide.barConnect": @YES,
        @"spotifyglass.redesign.fullBleedCovers": @NO,
        @"spotifyglass.redesign.artist.logo": @NO,
        @"spotifyglass.redesign.home.playingColor": @NO,
        @"spotifyglass.redesign.search.resultColor": @NO,
        @"spotifyglass.redesign.player.hideShuffle": @YES,
        @"spotifyglass.redesign.player.hideRepeat": @YES,
        @"spotifyglass.redesign.player.followsCover": @NO,
        // The Canvas or Apple Music's animated cover behind the player (SGRPlayerBackgroundAnimated).
        @"spotifyglass.redesign.player.background": @3,

        // Home
        @"spotifyglass.redesign.home.hide.dj": @YES,
        @"spotifyglass.redesign.home.hide.shortcuts": @YES,
        @"spotifyglass.redesign.home.topPicks": @YES,
        @"spotifyglass.redesign.home.songSuggestions": @YES,

        // Lyrics
        @"spotifyglass.redesign.lyricsLook": @{@"blur": @1, @"glow": @1, @"size": @30, @"spacing": @24, @"wave": @1},
        @"spotifyglass.redesign.lyrics.autoHide": @NO,
        @"spotifyglass.redesign.lyricsTranslation": @NO,
        @"spotifyglass.lockScreenLyrics": @NO,

        // Karaoke, with the voice held in place in front
        @"spotifyglass.sing": @YES,
        @"spotifyglass.redesign.sing": @YES,
        @"spotifyglass.sing.spatial": @YES,

        // Playback
        @"spotifyglass.automix": @YES,
        @"spotifyglass.lossless": @NO,

        // Audio effects: bass lifted by 5.5 dB, the limiter letting go over 55 ms
        @"spotifyglass.dsp": @YES,
        @"spotifyglass.dsp.bass": @YES,
        @"spotifyglass.dsp.bass.gain": @5.5,
        @"spotifyglass.dsp.limiterRelease": @55,
        @"spotifyglass.dsp.postGain": @0,
        @"spotifyglass.dsp.eq.gains": @"6.00;6.00;5.00;4.00;2.00;1.00;0.00;0.00;0.00;0.00;0.00;0.00;0.00;0.00;0.00",
        @"spotifyglass.dsp.reverb.amount": @100,
        @"spotifyglass.dsp.tube.drive": @4.5,

        // Vibrations
        @"spotifyglass.haptics.controls": @YES,
        @"spotifyglass.haptics.music": @NO,
        @"spotifyglass.haptics.music.background": @NO,

        // Lock screen: Apple Music's animated covers
        @"spotifyglass.lockscreen.artwork": @1,

        // Spotify's own flags: local files from the Files app, like and dislike on the lock screen
        @"spotifyglass.flag.ios-feature-localfiles.documents_enabled": @1,
        @"spotifyglass.flag.ios-feature-lockscreen.like_dislike_enabled": @1,
    }];
}
