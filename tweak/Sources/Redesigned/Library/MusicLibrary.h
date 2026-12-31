// Original Aura contributions © 2026 fuckmmw. See /NOTICE for the GPL v3 §7(b) attribution term.
#import <UIKit/UIKit.h>

// Four rows scroll with the collection in its top inset. The header retains
// Spotify's controls, including filters that have no Music equivalent.
@interface SGRMusicLibrary : UIView
@property(nonatomic, weak) UIView *header, *page, *filters;
@property(nonatomic, readonly) UIButton *toggle;
@property(nonatomic, readonly) BOOL expanded;
- (void)placeIn:(UIScrollView *)list;
- (void)prepareControls:(NSMutableArray<UIView *> *)controls plus:(UIView *)plus;
- (void)placeToggleAt:(CGFloat)middle;
@end
