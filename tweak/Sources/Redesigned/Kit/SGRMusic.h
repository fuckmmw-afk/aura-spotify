#import <UIKit/UIKit.h>

#define SGRKeyMusicTheme @"spotifyglass.redesign.music.theme"
void SGRBindTabCaption(UIView *icon, UILabel *caption, NSNumber *selection);
BOOL SGRMusicLight(void);
UIColor *SGRMusicInk(void);
UIColor *SGRMusicDetail(void);
UIColor *SGRMusicBase(void);
UIColor *SGRMusicFill(void);
UIBlurEffect *SGRMusicBlur(void);
void SGRMusicRow(UIView *root);
void SGRMusicSurface(UIView *view);
NSString *SGRMusicName(NSString *text);
