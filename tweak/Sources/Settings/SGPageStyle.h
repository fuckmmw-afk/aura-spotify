// The look of every page of the mod's, the one its What's New sheet has: one flat ground with no cards on it, a large
// bold title in the middle over a gray line, bold section headings, 17pt rows over 13pt gray subtitles in the system's
// typeface, a plain outlined symbol leading a row, switches in the look's accent color. Dark gray with white ink, or
// white with black ink under the redesign's light theme. The text follows Dynamic Type through the accessibility sizes.
#import <UIKit/UIKit.h>

// Whether the mod's pages are light this launch: the redesign's theme, read by its key as the accent is.
BOOL SGPageLight(void);
// White on a dark page and black on a light one. Follows the view it is given to, so a panel that stays dark over the
// player, and a dark picture on a light page, keep their white.
UIColor *SGInk(void);
UIColor *SGInkAlpha(CGFloat alpha);
// The same for a layer, which is given one color for good: the pages' own, whatever the view it is drawn in.
CGColorRef SGInkLayer(CGFloat alpha);
UIColor *SGFieldBackground(void);   // a control or a picture's ground, where it has to stand off the page
UIColor *SGPageTone(UIColor *color);   // a fixed color as the pages' theme draws it: a system color resolved
// Presented as the pages are: light or dark whatever the phone is set to (SGPresentDark is for what is over the player).
void SGPresentPage(UIViewController *controller);
void SGDressPage(UIView *view);   // the same for a view's own tree
// Whether the pages may move: "Menu animations" is on and Reduce Motion is not.
#define SGKeyMenuMotion @"aura.menu.motion"
BOOL SGMenuMotion(void);
#define SGKeyMenuTaps @"aura.menu.taps"
void SGMenuTap(void);      // the light tap a control of the pages gives, unless it is switched off
void SGMenuTick(void);     // the lighter one of a value going past a step

UIColor *SGGrey(void);   // the secondary label's gray
UIColor *SGGreen(void);
UIColor *SGOnAccent(void); // black or white text on the accent
UIColor *SGAccentMark(void); // a visible accent mark on a page
UIColor *SGRed(void);
UIColor *SGPageBackground(void);
UIColor *SGCardBackground(void);
UIFont *SGTitleFont(void);      // a row's title and value, 17pt
UIFont *SGSubtitleFont(void);   // subtitles, footers and notes, 13pt
UIFont *SGHeadingFont(void);    // a section's heading, 20pt bold
UIFont *SGPageTitleFont(void);  // the page's own title, 28pt bold
// Both grow through the accessibility sizes with no cap. A control beside a row's title, or text inside a
// drawing of fixed size, caps its copy so the title keeps its room.
UIFont *SGCappedFont(UIFont *font, CGFloat largest);
BOOL SGAccessibilityTextSize(void);   // an accessibility size, where a row's value goes under its title
// A slider row's text, laid out by hand: the title with its value at the trailing edge, or at the accessibility
// sizes the title wrapped across the row with the value under it, then the subtitle when it has one. The
// layout returns the y under the text; the height is the same text measured at the same width.
CGFloat SGTextHeight(NSString *text, UIFont *font, CGFloat width);   // wrapped at `width`, 0 for none
CGFloat SGSliderTextHeight(NSString *title, NSString *subtitle, CGFloat width);
CGFloat SGLayOutSliderText(UILabel *title, UILabel *value, UILabel *subtitle, CGFloat x, CGFloat y, CGFloat width);
// Takes the rows' title font off Spotify's own settings list or side drawer, once for each, for the Mod Settings row
// the mod adds to it (App/ModSettings.x), which reads as one of Spotify's rows; SGSpotifyListFont hands it out. YES
// on the call that found it.
BOOL SGAdoptFonts(UIView *list, UIView *exclude, BOOL drawer);
UIFont *SGSpotifyListFont(BOOL drawer);

UIImageView *SGSymbolView(NSString *name, CGFloat size, UIImageSymbolWeight weight, CGFloat box);
// `name` without its fill where the system has that: the rows' symbols are outlines.
NSString *SGOutlineSymbol(NSString *name);
// The leading symbol of a row, in the page's ink; it takes the same room whatever its width, so titles line up.
UIImage *SGRowSymbol(NSString *name);
// The chevron of a row that opens a page, in the tertiary label's gray.
UIImageView *SGChevronView(void);
// The one edge everything on a page stands on, either side: words, cards, demos, notes, the switches and chevrons. A row's
// own content is SGRowEdge in from its cell, and the cells are as far from the screen as makes up the rest.
#define SGPageEdge 20.0
#define SGRowEdge 16.0
// Where the title of a row led by a symbol starts.
extern const CGFloat SGTileRowInset;
// A gray note in a wrapper view, for a table header or footer; SGFitNote sizes it to its text.
UIView *SGNote(NSString *text);
void SGFitNote(UITableView *table, UIView *wrapper, CGFloat top, CGFloat bottom);
// The now playing bar and the tab bar float over the content, so a page insets itself under them.
void SGInsetForBars(UITableView *table);

CGFloat SGSectionHeaderHeight(void);   // grows with the header's text
extern const CGFloat SGSectionGap;   // above a section with no header, so its card does not touch the one before
void SGFillCell(UITableViewCell *cell, NSString *title, NSString *subtitle, UIColor *color, NSString *symbolName);
UIView *SGSectionHeader(UITableView *table, NSString *title);
// SGSectionHeader for a title in the app language already (put together from SGL'd parts): not looked up again.
UIView *SGSectionHeaderAsIs(UITableView *table, NSString *title);
UIView *SGSectionFooter(UITableView *table, NSString *text);
CGFloat SGSectionFooterHeight(UITableView *table, NSString *text);
UITableViewCell *SGDequeueCell(UITableView *table, NSString *identifier);

void SGOpenURL(NSString *url);
extern NSString *const SGRepoURL;
// The controller on top of the key window, through whatever is presented over it.
UIViewController *SGTopController(void);
// "Restart Spotify" with `message`, Later and Restart now: for a switch that only takes effect at launch and changes
// enough of the app that it should not be left half in the old state.
void SGOfferRestart(NSString *message);

// A controller of the mod that stands in for a UIAlertController (Redesigned/Kit/SGRAlertScreen.h) adopts this,
// so the places that wait for an alert to go (the tour, What's new, the update notice) and the ones that leave an
// alert alone (the ⋯ menu's takeover) see it as one.
@protocol SGAlertScreen <NSObject>
@end
// Whether `controller` is a system alert or action sheet, or the mod's stand-in for one.
BOOL SGIsAlertController(UIViewController *controller);

// `panel` as a dark popover from `from`, at its preferredContentSize, a popover on iPhone too. Picked from a
// system menu, which is still going away, it waits for the menu.
void SGPresentPopover(UIViewController *panel, UIView *from);
