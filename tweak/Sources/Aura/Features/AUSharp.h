// SHARP scenes: the cover as a real 3D scene of Gaussians (Apple's SHARP), made on the server.
//
// The phone sends the cover to `<server>/aura/sharp/api/request`; GitHub Actions turns it into a scene
// (server/sharp/), and the phone fetches `<server>/aura/sharp/g/<key>.gsz` once it is there (a few minutes the
// first time, at once after). Scenes are kept in Caches/Aura/Sharp. The renderer is UI/AUSharpRenderer.
#import <Foundation/Foundation.h>
#import <Metal/Metal.h>

@class AUArtwork;

NS_ASSUME_NONNULL_BEGIN

#define AUKeySharp @"aura.sharp"                     // on until switched off
#define AUKeySharpSwing @"aura.sharp.swing"          // ×, how far the camera goes at a full tilt
#define AUKeySharpZoom @"aura.sharp.zoom"            // the picture a touch bigger, so its edges never show
#define AUKeySharpSway @"aura.sharp.sway"            // on until switched off: the camera drifts by itself
#define AUKeySharpSwayPeriod @"aura.sharp.swayPeriod"
#define AUKeySharpSwayAmount @"aura.sharp.swayAmount"
#define AUKeySharpDensity @"aura.sharp.density"      // share of the scene's Gaussians drawn (the most visible first)
#define AUKeySharpSmooth @"aura.sharp.smooth"        // the low-pass every Gaussian gets, px²

// The live cover is on and SHARP is chosen for it.
BOOL AUSharpOn(void);

// One scene, ready to draw: its Gaussians far to near in a GPU buffer (AUSharpRenderer's layout).
@interface AUSharpScene : NSObject
@property (nonatomic, copy, readonly) NSString *key;
@property (nonatomic, readonly) NSUInteger total, count;     // in the file, in the buffer
@property (nonatomic, readonly) double width, height, focal;  // the picture SHARP saw, its focal length in px
@property (nonatomic, readonly) double zNear, zFocus;         // depth quantiles (0.1 %, 10 %), metres
@property (nonatomic, readonly) double density;
@property (nonatomic, readonly) uint64_t fileBytes;
@property (nonatomic, readonly) double buildMs;
@property (nonatomic, strong, readonly) id<MTLBuffer> buffer;
@end

// Posted on the main queue when a scene became ready (or its state changed); object is the artwork's key.
extern NSNotificationName const AUSharpDidChangeNotification;

@interface AUSharp : NSObject
+ (instancetype)shared;
+ (nullable id<MTLDevice>)device;
// The ready scene for this artwork, or nil — then it is fetched, or asked for, and the notification says when.
- (nullable AUSharpScene *)sceneFor:(AUArtwork *)artwork;
// The current cover's state in words, for the settings page.
- (NSString *)statusText;
- (void)retryCurrent;
- (uint64_t)cacheBytes;
- (void)clearCache;
@end

NS_ASSUME_NONNULL_END
