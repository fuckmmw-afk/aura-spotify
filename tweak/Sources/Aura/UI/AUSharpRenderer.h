// A SHARP scene (Features/AUSharp) drawn on Metal: every Gaussian a small quad, far to near, blended over black —
// the same arithmetic as gsplat's classic rasterizer that SHARP renders with (server/sharp/splat.py on the CPU).
// The camera is SHARP's own: it moves in the picture's plane and looks at a point behind the scene, so near things
// slide more than far ones and what was behind them shows.
#import <CoreGraphics/CoreGraphics.h>
#import <QuartzCore/QuartzCore.h>
#import "Aura/Features/AUSharp.h"

NS_ASSUME_NONNULL_BEGIN

@interface AUSharpRenderer : NSObject
@property (nonatomic, readonly) CAMetalLayer *layer;
@property (nonatomic, strong, nullable) AUSharpScene *scene;
@property (nonatomic) CGPoint tilt;          // -1...1 each axis, from the gyroscope
@property (nonatomic) CGFloat strength;      // the parallax slider's multiple; 0 holds the camera still
- (void)layoutForScale:(CGFloat)scale;
- (void)render;
// The camera drifts by itself (aura.sharp.sway): the link has to keep running.
+ (BOOL)swaying;
@end

NS_ASSUME_NONNULL_END
