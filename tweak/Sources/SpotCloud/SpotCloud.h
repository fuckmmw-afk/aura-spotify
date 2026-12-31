// Original Aura contributions © 2026 fuckmmw. See /NOTICE for the GPL v3 §7(b) attribution term.
// SoundCloud inside Spotify: a second search under Spotify's field (UI/SPCSearchPane.m), its tracks played by Spotify's
// own player as local files, and, for those who want it, its tracks among Spotify's own results. It was a tweak of its
// own before; while that one is injected too, this one rests.
//
//     Core/        the flags with their crash guard, the log, protobuf's wire format, method swaps
//     SoundCloud/  api-v2: search, streams, what can be played, duplicates
//     Media/       a track streamed into an .m4a Spotify can play while it still downloads
//     Library/     the saved tracks and the calls to Spotify's local files
//     Hooks/       Spotify's search responses and the player's commands; SPCStart.x starts it all
//     UI/          the tabs, SoundCloud's results, the settings page
#import <UIKit/UIKit.h>
#import "SpotCloud/SoundCloud/SPCModels.h"

NS_ASSUME_NONNULL_BEGIN

// All of it, read at launch. On until switched off.
#define SPCKeyOn @"spotcloud.enabled"
// The tabs under the search field. On until switched off.
#define SPCKeyTabs @"spotcloud.tabs"
// The tab a search opens on: 0 Spotify, 1 SoundCloud, 2 the last one used.
#define SPCKeyFirstTab @"spotcloud.tabs.first"
#define SPCKeyLastTab @"spotcloud.tabs.last"
// The same song uploaded several times shows once. On until switched off.
#define SPCKeyMerge @"spotcloud.search.merge"
extern NSString *const SPCSearchCountKey;    // how many tracks are mixed into Spotify's results
extern NSString *const SPCSuggestionsKey;    // also into what shows while typing, on until switched off

// Whether it runs in this launch.
BOOL SPCRunning(void);
// The stand-alone SpotCloud tweak is injected next to this build.
BOOL SPCStandaloneLoaded(void);

// Plays the track, or puts it in the queue, once enough of it has arrived. Main queue; `problem` is nil when it went well.
void SPCPlay(SPCTrack *track, void (^completion)(NSString *_Nullable problem));
void SPCQueue(SPCTrack *track, void (^completion)(NSString *_Nullable problem));

void SPCSearchHookStart(void);
void SPCPlaybackHookStart(void);
void SPCSearchPaneStart(void);
void SPCToast(NSString *text);
UIViewController *SPCSettingsPage(void);

NS_ASSUME_NONNULL_END
