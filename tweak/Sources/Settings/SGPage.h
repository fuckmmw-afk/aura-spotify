// The base of every page of the mod's, pushable onto Spotify's own navigation stack.
#import <UIKit/UIKit.h>

// Under the bar every page opens with its own title, large and in the middle, over a gray line; both scroll away with
// the rows, and a small copy of the title comes in over a fade at the top of the screen as they do.
@interface SGPage : UITableViewController
// The gray line under the title, in the app language already. Nil shows the title alone.
@property (nonatomic, copy) NSString *pageNote;
// A view under the title and its line, the width of the page, at its own height: the root page's search field.
@property (nonatomic, strong) UIView *pageAccessory;
// A view kept under the bar while the rows scroll beneath it, shrinking from its full height to `least` (a live demo).
// Its full height is the one it is given with; it is laid out again at each height between the two.
@property (nonatomic, strong) UIView *pagePinned;
@property (nonatomic) CGFloat pinnedLeast;
// The title and its line put away, which leaves the accessory alone under the bar: a search being typed.
@property (nonatomic) BOOL headFolded;
// The title block's height changed (a new note, an accessory of another height).
- (void)layOutHead;
// How far the rows' top is from the top of the table once everything pinned is counted.
@property (nonatomic, readonly) CGFloat headHeight;
@end

// A row coming onto the page for the first time rises into its place; for a page that draws its own cells.
void SGRiseIn(UIView *view, NSUInteger order);

// Registers SGPage as one of Spotify's pages; called once, from the settings hook's %ctor.
void SGRegisterPages(void);
// Pushes the page if it can go on Spotify's stack, presents it otherwise.
void SGShowPage(UIViewController *owner, UIViewController *page);
// Mod Settings, pushed onto the selected tab's stack; `source` is any view on the tab bar.
void SGOpenModSettings(UIView *source);

// The redesign's bar over a page of the mod's that is on Spotify's own stack (Redesigned/Pages/ModPageBar.x): Spotify's blur
// behind the bar gone, Back on glass and the title on a glass capsule. Declared here and defined there, so Settings needs
// nothing of the redesign; these do nothing under the native look, on iOS 26 and for a page presented in a stack of its own.
// Legacy Glass extends this chrome to all SGPage subclasses on Spotify's stack.
// A page calls the first as it appears and lays out, and the second as it goes. Cheap to call again.
void SGDressPageBar(UIViewController *page);
void SGUndressPageBar(UIViewController *page);
// For a page that is its own table, as it scrolls: the pinned Back put back at the top of the screen, and nothing else of
// the bar made again.
void SGPlacePageBar(UIViewController *page);
// Whether the page has the top of the screen to itself (Back pinned to it, the bar's own title and blur gone). Where it
// has not, in a stack of its own or under the native look, the bar says the title once the page's own has scrolled off.
BOOL SGPageOwnsBar(UIViewController *page);
// The status bar over a light page, black rather than Spotify's white; the redesign's (Redesigned/Kit/SGRLight.x).
void SGPageLightStatus(UIView *page);
