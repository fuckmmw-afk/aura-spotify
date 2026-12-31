// Original Aura contributions © 2026 fuckmmw. See /NOTICE for the GPL v3 §7(b) attribution term.
#import "AUHost.h"
#import "AUCore.h"
#import "AUManifest.h"
#import "Core/SGCore.h"
#import "Core/SGUIMode.h"
#import "Redesigned/Kit/SGRBridges.h"
#import "Redesigned/Player/Player.h"
#import "Shared/Player/NowPlayingExtras.h"
#import "Shared/Player/PlayerState.h"
#import <mach-o/dyld.h>

BOOL AUHostRedesigned(void) {
    return SGRedesignedUI();
}

BOOL AUHostOldAuraLoaded(void) {
    static BOOL loaded;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        for (uint32_t i = 0; i < _dyld_image_count(); i++) {
            const char *path = _dyld_get_image_name(i), *name = path ? strrchr(path, '/') : NULL;
            if (name && (!strcmp(name, "/Aura.dylib") || !strcmp(name, "/AuraLite.dylib") || !strcmp(name, "/Aura-Lite.dylib"))) loaded = YES;
        }
    });
    return loaded;
}

UIImage *AUHostArtwork(NSString **trackURI, NSString **pictureKey, BOOL *exact) {
    NSString *uri = nil, *identity = nil;
    UIImage *image = SGRNowPlayingArtwork(&uri, &identity);
    BOOL isExact = NO;
    NSString *key = identity.length ? AUPictureKeyFromIdentity(identity, &isExact) : nil;
    if (trackURI) *trackURI = uri;
    if (pictureKey) *pictureKey = key;
    if (exact) *exact = isExact;
    return image;
}

NSNotificationName AUHostArtworkNotification(void) {
    return SGRNowPlayingArtworkDidChangeNotification;
}

BOOL AUHostFollowsCover(void) {
    return SGRPlayerFollowsCover();
}

void AUHostSetCoverAccent(UIColor *color) {
    SGRPlayerSetCoverAccent(color);
}

void AUHostSetSwitch(NSString *key, BOOL on) {
    SGSetEnabled(key, on);
}

void AUHostSetExtras(NSString *owner, NSDictionary *extras, NSString *title) {
    SGNowPlayingSetExtras(owner, extras, title);
}

NSString *AUHostName(void) {
    return @"Spotify";
}

UIViewController *AUMakePage(NSString *title, NSString *intro, NSArray *sections, NSString *footer) {
    return [[SGModPage alloc] initWithTitle:title intro:intro sections:sections footer:footer];
}

#pragma mark - rows

SGModRow *AURowSwitch(NSString *title, NSString *subtitle, NSString *key) {
    return SGSwitchRow(title, subtitle, key);
}

SGModRow *AURowOption(NSString *title, NSString *subtitle, NSString *key) {
    return SGOptionRow(title, subtitle, key);
}

SGModRow *AURowStat(NSString *title, NSString * (^value)(void)) {
    return SGStatRow(title, value);
}

SGModRow *AURowAction(NSString *title, NSString *subtitle, void (^action)(void)) {
    return SGActionRow(title, subtitle, action);
}

SGModRow *AURowStatAction(NSString *title, NSString *subtitle, NSString * (^value)(void), void (^action)(void)) {
    return SGStatActionRow(title, subtitle, value, action);
}

SGModRow *AURowPage(NSString *title, UIViewController * (^page)(void)) {
    return SGPageRow(title, page);
}

SGModRow *AURowSlider(NSString *title, NSString *subtitle, double minimum, double maximum, double step,
                      double (^get)(void), void (^set)(double value), NSString * (^format)(double value)) {
    return SGSliderRow(title, subtitle, minimum, maximum, step, get, set, format);
}

SGModRow *AURowChoice(NSString *title, NSString *subtitle, NSString *key, NSArray<NSString *> *choices, NSInteger fallback) {
    return SGChoiceRow(title, subtitle, key, choices, fallback);
}

SGModRow *AURowSymbol(SGModRow *row, NSString *symbol) {
    return SGWithSymbol(row, symbol);
}

SGModSection *AUSection(NSString *title, NSArray<SGModRow *> *rows, NSString *footer) {
    return footer ? SGNotedSection(title, rows, footer) : SGSection(title, rows);
}

#pragma mark - the player

NSNotificationName const AUTrackDidChangeNotification = @"AUTrackDidChangeNotification";

NSString *AUHostTrackURI(void) {
    return SGURIString(SGPlayerState().track.URI);
}

NSString *AUHostTrackTitle(void) {
    return SGPlayerState().track.trackTitle;
}

BOOL AUHostPaused(void) {
    return SGPlayerState().isPaused;
}

// The largest image the metadata names; every size of one picture shares the id's last 24 digits.
NSString *AUHostTrackPictureKey(void) {
    NSDictionary *metadata = SGPlayerState().track.metadata;
    if (![metadata isKindOfClass:NSDictionary.class]) return nil;
    for (NSString *field in @[@"image_xlarge_url", @"image_large_url", @"image_url", @"image_small_url"]) {
        id value = metadata[field];
        if (![value isKindOfClass:NSString.class] || ![value length]) continue;
        NSString *identifier = nil;
        if ([value hasPrefix:@"spotify:image:"]) identifier = [value substringFromIndex:@"spotify:image:".length];
        else if ([value hasPrefix:@"https://"]) identifier = [value lastPathComponent];
        if (!identifier.length) continue;
        return identifier.length == 40 ? [identifier substringFromIndex:16] : identifier;
    }
    return nil;
}

@interface AUTrackFollower : NSObject <SGPlayerStateObserver>
@property (nonatomic, copy) NSString *uri;
@end

@implementation AUTrackFollower
- (void)playerStateDidChange:(SPTPlayerState *)state {
    NSString *uri = AUHostTrackURI();
    if (!uri.length || [uri isEqualToString:self.uri]) return;
    self.uri = uri;
    [NSNotificationCenter.defaultCenter postNotificationName:AUTrackDidChangeNotification object:nil userInfo:@{@"uri": uri}];
}
@end

void AUHostFollowTrack(void) {
    static AUTrackFollower *follower;
    if (follower) return;
    follower = [AUTrackFollower new];
    follower.uri = AUHostTrackURI();
    SGAddPlayerStateObserver(follower);
}
