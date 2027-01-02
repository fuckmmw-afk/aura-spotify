// What the lock screen fills the screen with, the lyrics' style and whether the downloads run in Low Data
// Mode. iOS 26 and up only.
#import "Core/SGCore.h"
#import "Settings/SGModPage.h"
#import "Settings/SGPageStyle.h"
#import "AnimatedArtwork.h"
#import "Shared/Haptics/SGHapticRelay.h"

SGLockArtwork SGLockScreenArtwork(void) {
    if (@available(iOS 26.0, *)) {
        // The old switch's YES and NO read as Moving artwork and Off, the enum's first two.
        static dispatch_once_t once;
        dispatch_once(&once, ^{ SGMigrateKey(SGKeyLockScreenMotion, SGKeyLockScreenArtwork); });
        return (SGLockArtwork)SGInt(SGKeyLockScreenArtwork, SGLockArtworkOff);
    }
    return SGLockArtworkOff;
}

SGModRow *SGLockScreenLyricsStyleRow(void) {
    return SGChoiceRow(@"Lyrics style", @"Still draws each line once; Animated breathes the cover behind it. "
                                        @"With moving artwork, for songs that have none",
                       SGKeyLockScreenLyricsStyle, @[@"Still", @"Animated"], 0);
}

SGModRow *SGLockScreenStarRow(void) {
    return SGChoiceRow(@"Star action", @"Choose what the star does, then restart Spotify.",
                       SGKeyLockScreenStarAction, @[@"Liked Songs", @"Switch artwork and lyrics", @"Spotify"], 0);
}

// Where the moving covers come from and when they may be fetched: one page for the player, the albums and the lock screen,
// which all show them.
SGModRow *SGMotionDownloadsRow(void) {
    SGModRow *row = SGIndexedPageRow(@"Загрузка видео", ^UIViewController *{
        return [[SGModPage alloc] initWithTitle:@"Загрузка видео" intro:@"Canvas и анимированные обложки: в плеере, в альбомах и на экране блокировки" sections:@[
            SGSection(nil, @[SGMotionSourcesRow(),
                             SGWithSymbol(SGOptionRow(@"Download in Low Data Mode", @"Up to about 7 MB a song", SGKeyMotionLowData), @"arrow.down.circle")]),
        ] footer:nil];
    });
    row.value = SGMotionSourcesRow().value;
    return SGWithSymbol(row, @"arrow.down.circle");
}

// Spotify's own look, which Aura's flight is not drawn under, and below iOS 26. The redesign's page is Aura/UI/AUSettings.m.
NSArray *SGLockScreenMotionRows(void) {
    if (@available(iOS 26.0, *)) {
        SGLockScreenArtwork();   // moves the old switch over before the row reads the new key
        SGModRow *style = SGLockScreenLyricsStyleRow();
        style.visible = ^BOOL { return SGLockArtworkShowsLyrics(SGLockScreenArtwork()); };
        return @[
            SGChoiceRow(@"Full-screen artwork", @"The Canvas or Apple Music's animated cover, or the lyrics a line at a time. "
                                                 @"Every song puts the cover over a moving blur of it where a song has neither. "
                                                 @"Moving artwork with lyrics puts the lines over the Canvas or animated cover",
                        SGKeyLockScreenArtwork, @[@"Off", @"Moving artwork", @"Lyrics", @"Every song", @"Moving artwork with lyrics"],
                        SGLockArtworkOff),
            style,
            SGMotionDownloadsRow(),
        ];
    }
    // Below iOS 26 with a jailbreak the add-on in SpringBoard draws the cover full screen itself, in place of the row that
    // says the lock screen needs iOS 26. iOS 26 and later never come here: their own lock screen artwork is the rows above.
    if (SGHapticEverywhereOffered()) {
        SGModRow *cover = SGOptionRow(@"Canvas for the large cover", @"Tap the lock screen player's cover: it opens the screen's width across, the widgets under the clock hidden, with the Canvas or Apple Music's animated cover in its place where the song has one. Drawn by Vitrine Addon", SGKeyLockCoverAddon);
        cover.changed = ^(BOOL on) {
            SGHapticRelaySendLockArt();
            if (on && !SGHapticRelayAvailable()) SGHapticAddonExplain(SGL(@"The full-screen artwork"));
        };
        SGModRow *lyrics = SGSwitchRow(@"Lyrics on the large cover", @"A button in the lock screen player, while the large cover is open, puts the song's lyrics over the Canvas, and takes them away again", SGKeyLockCoverLyrics);
        lyrics.changed = ^(BOOL on) { SGHapticRelaySendLockArt(); };
        lyrics.visible = ^BOOL { return SGFlag(SGKeyLockCoverAddon, NO); };
        // The add-on's update, offered here as on the Vibrations page: it draws this screen too.
        SGModRow *update = SGActionRow(@"Update Vitrine Addon", @"A newer add-on comes with this Vitrine", ^{ SGHapticAddonShareSoon(); });
        update.visible = ^BOOL { return SGHapticAddonOutdated(); };
        return @[cover, lyrics, update];
    }
    return @[SGLockScreenArtworkNeedsRow()];
}

// Below iOS 26 the section stays, with one row that says why there is nothing to pick.
SGModRow *SGLockScreenArtworkNeedsRow(void) {
    return SGStatActionRow(@"Full-screen artwork", nil, ^NSString *{ return @"Needs iOS 26"; }, ^{
        NSString *message = [NSString stringWithFormat:SGL(@"This iPhone has iOS %@. The lock screen takes moving artwork "
                                                       @"from apps from iOS 26 on, so the Canvas and Apple Music's animated "
                                                       @"covers can show there once the iPhone is updated."), UIDevice.currentDevice.systemVersion];
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:SGL(@"Needs iOS 26") message:message
                                                                preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:SGL(@"OK") style:UIAlertActionStyleCancel handler:nil]];
        [SGTopController() presentViewController:alert animated:YES completion:nil];
    });
}
