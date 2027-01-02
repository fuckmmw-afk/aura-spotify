// Original Aura contributions © 2026 fuckmmw. See /NOTICE for the GPL v3 §7(b) attribution term.
// The lock screen's full-screen artwork (iOS 26: a local 3:4 video through MPMediaItemAnimatedArtwork): the cover's scene
// there too, its painted background with the objects on their layers, either still, or as a looping "3D flight" with the
// camera circling, since the lock screen gives no gyroscope. It rides on Spotify's now playing info under the "motion"
// extras (Shared/Player/NowPlayingExtras.h), taking turns with Shared/AnimatedArtwork/LockScreenMotion.x, which owns them.
#import <CoreGraphics/CoreGraphics.h>
#import <Foundation/Foundation.h>
#import "Aura/Features/AUScene.h"

NS_ASSUME_NONNULL_BEGIN

#define AUKeyLockScreen @"aura.lock"   // 0 the 3D flight, 1 stretched, 2 off
// A track with a moving cover of its own (Canvas, Apple Music) keeps that, the flight takes the others. On until switched off.
#define AUKeyLockClipFirst @"aura.lock.clipFirst"

// One frame of the clip at `phase` (0...1 round the loop). Caller releases.
CGImageRef _Nullable AULockClipFrame(AUScene *scene, CGSize size, double phase, BOOL moving) CF_RETURNS_RETAINED;
// Writes the clip as H.264 (6 s loop at 30 fps when moving, 1 s still otherwise); NO if it was not written.
BOOL AULockClipWrite(NSURL *file, AUScene *scene, CGSize size, BOOL moving);

void AULockScreenStart(void);
// Whether the lock screen is the flight's for the playing track (LockScreenMotion.x shares it).
BOOL AULockScreenTurn(void);

// For the typewriter's lyrics clips (UI/AUTypeLyrics): the size of a clip, the now playing key the lock screen takes a
// 3:4 animated artwork under (nil where it takes none), the plain clip already written for a track (its loop is the
// lyrics clips' background), and the plain artwork offered again once the lyrics clips give the lock screen back.
CGSize AULockClipSize(void);
NSString *_Nullable AULockArtworkKey(void);
NSURL *_Nullable AULockScreenClipFor(NSString *uri);
BOOL AULockScreenClipStill(NSString *uri);   // that clip is the cover, not moving
void AULockScreenOfferPlain(void);

NS_ASSUME_NONNULL_END
