// Original Aura contributions © 2026 fuckmmw. See /NOTICE for the GPL v3 §7(b) attribution term.
#import <UIKit/UIKit.h>

#define SGRKeyMusicTheme @"spotifyglass.redesign.music.theme"
void SGRBindTabCaption(UIView *icon, UILabel *caption, NSNumber *selection);
// Whether Spotify shows the tab as the open one: it hands that tab the filled glyph.
BOOL SGRTabGlyphFilled(UIView *icon);
BOOL SGRMusicLight(void);
UIColor *SGRMusicInk(void);
UIColor *SGRMusicDetail(void);
UIColor *SGRMusicBase(void);
UIColor *SGRMusicFill(void);
UIBlurEffect *SGRMusicBlur(void);
void SGRMusicRow(UIView *root);
void SGRMusicSurface(UIView *view);
NSString *SGRMusicName(NSString *text);

#pragma mark - light pages (SGRLight.x)

// Makes `page` a light page: everything in it, now and later, is painted for a white ground. Nothing in the dark theme.
void SGRLightPage(UIView *page);
// The same for a sheet with a pane of the mod's own under it: the wide greys of its rows and bars go clear.
void SGRLightSheet(UIView *pane);
// One control of a page that paints itself for white (the mod's settings): its glass and glyph go light, and nothing else.
void SGRLightControl(UIView *control);
// Whether `view` stands in a light page or sheet. The player, and sheets and pages never marked, answer NO.
BOOL SGRLightIn(UIView *view);
// `light` in a light page, `dark` anywhere else; `dark` itself in the dark theme.
UIColor *SGRLightPair(UIColor *light, UIColor *dark);
// What a neutral light colour made for black becomes on white: `color` itself for any other, and over a picture.
UIColor *SGRLightInk(UIColor *color, UIView *view);
// The plain gray a control stands on in a light page in place of a dark blur. NO outside of one.
BOOL SGRLightPane(UIView *pane);
// The ground a page is painted with: Spotify's base surface, or the white it was turned into. What a page with a field
// of its own takes off its lists and rows.
BOOL SGRIsPageGround(CGColorRef color);
