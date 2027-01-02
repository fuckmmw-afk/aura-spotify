// The pages of Mod Settings that bring the layers together: what each look offers is its own
// (Shared/, Native/, Redesigned/), and which of it a page shows is decided here, from the stored
// Redesigned UI switch, so a page opened after flipping it shows what the restart will bring.
#import <UIKit/UIKit.h>

@class SGModRow;

// Redesigned UI, the one switch between the two looks, and what its ⓘ reads out.
void SGSetRedesignedUI(BOOL on);
extern NSString *const SGRedesignedUIInfo;
// Below iOS 26: what turning the redesign on risks there, for the switch's alert and the tour.
NSString *SGRedesignUntestedWarning(void);

// Redesigned UI as a glowing switch with its ⓘ, offering to restart Spotify when flipped; below iOS 26 it
// warns first. It ends the Appearance page.
SGModRow *SGRedesignedUIRow(void);
// A row that leads to a page: its symbol, and a line under its title saying what is there.
SGModRow *SGHubRow(NSString *title, NSString *subtitle, NSString *symbol, UIViewController *(^page)(void));
// What the main page's rows open (App/ModSettings.x). Each leads to short pages of one thing.
UIViewController *SGAppearancePage(void);   // the theme, the accent and icons, the tab bar, the glass, the app icon, the look
UIViewController *SGPlayerSettingsPage(void);
UIViewController *SGPlayerBackgroundPage(void);
UIViewController *SGPlayerControlsPage(void);
UIViewController *SGSoundPage(void);        // effects, Karaoke, AutoMix, the DJ
UIViewController *SGScreensPage(void);      // Spotify's own pages, SoundCloud in Search, the stats
UIViewController *SGHandPage(void);         // taps on the player, AirPods, vibrations
UIViewController *SGSystemPage(void);       // the build, the models, the load, the menu itself, Labs and the flags
UIViewController *SGDJSettingsPage(void);
UIViewController *SGLyricsSettingsPage(void);
UIViewController *SGNavbarPage(void);       // the tab editor of whichever look is stored
// App language: the language of the mod's settings pages (Core/SGLanguage.h), and the name of the one chosen.
UIViewController *SGLanguagePage(void);
NSString *SGLanguageSummary(void);
