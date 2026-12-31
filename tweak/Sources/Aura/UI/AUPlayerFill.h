// Original Aura contributions © 2026 fuckmmw. See /NOTICE for the GPL v3 §7(b) attribution term.
// The player's Fill background (SGRPlayerBackgroundFill): the cover across the width of the screen, melting into the
// player's colour above the controls, in place of the cover in the middle. It is a view of its own inside the player's
// field (Redesigned/Player/PlayerField.x), over the field's still backdrop.
//
// First the cover itself, its edges dissolving into a blurred copy of it; once the AI scene is made, UI/AUCoverEffects
// draws it into `fill` at the same place: the 3D cover with the room LaMa painted above and below it. With 3D covers
// switched off the still picture stays. Behind the lyrics it dissolves into the blurred copy, darkened.
//
// The numbers are Core/AUTune's "Плеер (Fill)". What the redesigned player calls is declared in Player.h.
// Threading: main thread only; the pictures are composed off it.
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

// A track with a moving cover of its own (Canvas, Apple Music) shows that over Fill. Off until switched on.
#define AUKeyFillAnimated @"aura.fill.animated"

@interface AUPlayerFillView : UIView
@property (nonatomic, strong, readonly) CALayer *fill;
@end

// The fill on screen that nothing covers, or nil.
AUPlayerFillView *_Nullable AUPlayerFillShown(void);

NS_ASSUME_NONNULL_END
