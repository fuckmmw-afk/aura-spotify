#import <Foundation/Foundation.h>

#define AUAlignKey @"aura.type.alignWords"
void AUAlignTick(BOOL wanted);
NSArray *AUAlignedLines(NSString *track, NSArray *source);
NSString *AUAlignStatus(void);
void AUAlignForget(void);
BOOL AUHasVocalTiming(id line);
double AUAlignPlaybackTime(NSString *track, double ms, BOOL absolute);
