// Original Aura contributions © 2026 fuckmmw. See /NOTICE for the GPL v3 §7(b) attribution term.
// The rows of a settings page that are neither a switch nor a slider: a band with two ends, a shelf of dials, a stepper
// for counts, cards to pick a look from by its picture, a line of colours, and a picture wiped between before and after.
// Each is an SGModRow with a cell of its own (SGModRow.cell); the numbers of the first two are slider rows (SGSliderRow),
// so they keep their ranges, steps, formats and search words.
#import "SGModPage.h"

// A stretch from `from` to `to` on one scale: the two ends are dragged apart and never pass each other. `rises` draws the
// band as something that comes in along it (a blur), else as something that goes out (a fade).
SGModRow *SGBandRow(NSString *title, NSString *subtitle, SGModRow *from, SGModRow *to, BOOL rises);
// Up to four round dials side by side, turned by a drag across them.
SGModRow *SGDialsRow(NSString *title, NSString *subtitle, NSArray<SGModRow *> *dials);
// − and + around a count.
SGModRow *SGStepperRow(SGModRow *number);
// A look picked by its picture: `names` under cards `columns` to a line that fill the page's width, each `aspect` times
// as tall as it is wide and filled by `picture`. Nothing scrolls sideways: more cards take more lines.
SGModRow *SGCardsRow(NSString *title, NSString *subtitle, NSArray<NSString *> *names, NSUInteger columns, CGFloat aspect,
                     UIView *(^picture)(NSUInteger index, CGSize size), NSInteger (^get)(void), void (^set)(NSInteger index));
// A colour picked from a line of them (0xRRGGBB each), with any other behind the last.
SGModRow *SGColorsRow(NSString *title, NSArray<NSNumber *> *colors, NSArray<NSString *> *names, NSInteger (^get)(void), void (^set)(NSInteger rgb));
// One picture over another, parted by a line a finger drags: `before` at its leading side.
SGModRow *SGWipeRow(CGFloat height, NSString *beforeName, NSString *afterName, UIImage *(^before)(void), UIImage *(^after)(void));

// Shared with the demos: the number of a slider row put on its step, its subtitle as shown, and figures that keep still.
double SGRowSnapped(SGModRow *row, double value);
NSString *SGRowSubtitle(SGModRow *row);
UIFont *SGFigures(UIFont *font);
NSString *SGRowNumberText(SGModRow *row, double value);

// A drag on a control inside a scrolling page: it takes the finger when it goes the control's way (sideways, or any way
// from a handle) and leaves it to the page otherwise, with neither waiting for the other.
@interface SGModDrag : UIPanGestureRecognizer <UIGestureRecognizerDelegate>
@property (nonatomic, copy) BOOL (^takesAnyWay)(CGPoint start);   // YES where a drag up or down is the control's as well
@end
