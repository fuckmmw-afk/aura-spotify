// Original Aura contributions © 2026 fuckmmw. See /NOTICE for the GPL v3 §7(b) attribution term.
// The live covers shown inside the settings: the playing cover's own scene (or a drawn one while nothing plays) on a
// small stage, as the player's cover, as Fill on a little phone and as the lock screen's flight, moving with the phone
// or under a finger. It reads the same numbers the real ones do every frame, so a control being dragged is seen at once.
#import <UIKit/UIKit.h>
#import "Aura/Features/AUScene.h"

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, AUDemoMode) {
    AUDemoCover,   // the cover in the middle of the player
    AUDemoFill,    // across the whole player
    AUDemoLock,    // the lock screen's flight
};

@interface AUSceneDemo : UIView
// With several modes they are picked beside the stage; with one the stage stands alone in the middle.
- (instancetype)initWithModes:(NSArray<NSNumber *> *)modes height:(CGFloat)height;
@property (nonatomic) AUDemoMode mode;
// The lock screen as it is set: the flight, the cover still, the cover over its blur, the ordinary one, the blur alone; and no words, a
// line being typed, lines.
@property (nonatomic) NSInteger lockGround, lockWords;
@property (nonatomic, copy, nullable) void (^picked)(AUDemoMode mode);   // by a tap on the demo itself
// A number of Core/AUTune's was just changed: its name and value are read out, and what it moves on the screen is marked.
- (void)showTune:(NSString *)name;
// Something else was changed: read out the same way.
- (void)showTitle:(NSString *)title value:(NSString *)value;
@end

// The cover of the demo while nothing plays, drawn here.
UIImage *AUSampleCover(CGFloat side);
// The playing cover, or the drawn one.
UIImage *AUDemoPicture(void);

NS_ASSUME_NONNULL_END
