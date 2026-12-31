// Original Aura contributions © 2026 fuckmmw. See /NOTICE for the GPL v3 §7(b) attribution term.
// The redesigned player's artwork with the AI effects, in either of the two places the player draws it:
//
// - The cover (any background but Fill; PlayerArtwork.x): CoverArtCellImpl > ... > CoverArtTiltView (354 x 354) > an
//   ElementView the same size (the cover, rounded and shrunk while paused) > ImageViewProxy > ...
//   The scene goes inside the ElementView (so it takes its corners and its shrink); the subject goes in the tilt view
//   above it, unclipped, so it steps out of the frame.
// - Fill (UI/AUPlayerFill): the view's `fill` layer, over the still picture and inside its fade.
//
// Nothing is drawn while an animated artwork lies over the cover, and nothing moves behind the lyrics. The pictures
// underneath stay as they are.
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

void AUCoverEffectsStart(void);
void AUCoverEffectsTiltLaidOut(UIView *tilt);
void AUCoverEffectsFieldLaidOut(UIView *field);
// What lies over the player's cover changed: an animated artwork came or went, the lyrics opened or closed.
void AUCoverEffectsCoverChanged(void);
UIView *_Nullable AUCoverEffectsPlayerRoot(void);

NS_ASSUME_NONNULL_END
