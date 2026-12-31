// Original Aura contributions © 2026 fuckmmw. See /NOTICE for the GPL v3 §7(b) attribution term.
// What the AI effects (Sources/Aura) take from the rest of the mod, in one place: the now playing artwork, the player's
// track and accent, the lock screen's extras and the settings rows. Aura was an add-on of its own before and looked all
// of this up at run time; here it is called directly.
#import <UIKit/UIKit.h>
#import "Settings/SGModPage.h"

NS_ASSUME_NONNULL_BEGIN

BOOL AUHostRedesigned(void);
// The stand-alone Aura add-on is injected next to this build: both would draw the same effects twice, so this one rests.
BOOL AUHostOldAuraLoaded(void);

// The now playing artwork, with the picture's own key (Spotify's image id: stable for a cover) and whether it is the
// exact picture the track names rather than one read off a screen.
UIImage *_Nullable AUHostArtwork(NSString *_Nullable *_Nullable trackURI, NSString *_Nullable *_Nullable pictureKey, BOOL *_Nullable exact);
NSNotificationName AUHostArtworkNotification(void);

// The player's accent from the cover (Follow the cover paints the buttons, the like and the progress bar).
BOOL AUHostFollowsCover(void);
void AUHostSetCoverAccent(UIColor *color);
#define AUHostKeyFollowsCover @"spotifyglass.redesign.player.followsCover"
void AUHostSetSwitch(NSString *key, BOOL on);
// The lock screen's extras on the now playing info under `owner` (Shared/Player/NowPlayingExtras.h).
void AUHostSetExtras(NSString *owner, NSDictionary *_Nullable extras, NSString *_Nullable title);
NSString *AUHostName(void);
UIViewController *AUMakePage(NSString *title, NSString *_Nullable intro, NSArray *sections, NSString *_Nullable footer);

#pragma mark - the player

// The track playing now: its URI ("spotify:track:…") and title. nil before the player reports.
NSString *_Nullable AUHostTrackURI(void);
NSString *_Nullable AUHostTrackTitle(void);
BOOL AUHostPaused(void);
// The picture the playing track names, keyed as the Kit keys its artwork (an album's songs share it), or nil.
NSString *_Nullable AUHostTrackPictureKey(void);
// Posted on the main queue when the playing track's URI changes; userInfo "uri".
extern NSNotificationName const AUTrackDidChangeNotification;
void AUHostFollowTrack(void);

#pragma mark - settings rows (Settings/SGModPage.h)

SGModRow *AURowSwitch(NSString *title, NSString *_Nullable subtitle, NSString *key);   // on until switched off
SGModRow *AURowOption(NSString *title, NSString *_Nullable subtitle, NSString *key);   // off until switched on
SGModRow *AURowStat(NSString *title, NSString * (^value)(void));
SGModRow *AURowAction(NSString *title, NSString *_Nullable subtitle, void (^action)(void));
SGModRow *AURowStatAction(NSString *title, NSString *_Nullable subtitle, NSString * (^value)(void), void (^action)(void));
SGModRow *AURowPage(NSString *title, UIViewController * (^page)(void));
SGModRow *AURowSlider(NSString *title, NSString *_Nullable subtitle, double minimum, double maximum, double step,
                      double (^get)(void), void (^set)(double value), NSString * (^format)(double value));
SGModRow *AURowChoice(NSString *title, NSString *_Nullable subtitle, NSString *key, NSArray<NSString *> *choices, NSInteger fallback);
SGModRow *AURowSymbol(SGModRow *row, NSString *symbol);
SGModSection *AUSection(NSString *_Nullable title, NSArray<SGModRow *> *rows, NSString *_Nullable footer);

NS_ASSUME_NONNULL_END
