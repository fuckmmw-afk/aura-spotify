// Original Aura contributions © 2026 fuckmmw. See /NOTICE for the GPL v3 §7(b) attribution term.
// Browse surfaces follow the library theme. Artwork fields and the player retain
// their own contrast pair, even while the rest of the app uses light materials.
#import "Core/SGCore.h"
#import "SGRKit.h"
#import "Headers/SPTEncoreIconView.h"

BOOL SGRMusicLight(void) {
    static BOOL light;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSInteger choice = SGInt(SGRKeyMusicTheme, 0);
        light = choice == 1 || (choice == 0 && UIScreen.mainScreen.traitCollection.userInterfaceStyle == UIUserInterfaceStyleLight);
    });
    return light;
}

UIColor *SGRMusicInk(void) { return SGRMusicLight() ? UIColor.blackColor : UIColor.whiteColor; }
UIColor *SGRMusicBase(void) { return SGRMusicLight() ? UIColor.whiteColor : UIColor.blackColor; }
UIColor *SGRMusicDetail(void) {
    return [SGRMusicInk() colorWithAlphaComponent:SGRIncreaseContrast() ? 0.78 : 0.60];
}
UIColor *SGRMusicFill(void) {
    return [UIColor colorWithWhite:SGRMusicLight() ? 0.936 : 0.115 alpha:1];
}
UIBlurEffect *SGRMusicBlur(void) {
    return [UIBlurEffect effectWithStyle:SGRMusicLight() ? UIBlurEffectStyleSystemChromeMaterialLight : UIBlurEffectStyleSystemChromeMaterialDark];
}

NSString *SGRMusicName(NSString *text) {
    if ([text isEqualToString:@"Моя медиатека"]) return @"Медиатека";
    if ([text isEqualToString:@"Your Library"]) return @"Library";
    return text;
}

// Keep timestamps, badges, attachments and highlighted search matches intact.
// Reused labels already at the target size need no new font or layout.
// The type a row was given is kept on its labels: Spotify writes its own bold back with every new text, and a row
// reused as the list scrolls gets no layout pass for it.
static char kRowFontKey;
static NSAttributedString *inRowFont(NSAttributedString *text, UIFont *font) {
    __block NSMutableAttributedString *adjusted = nil;
    [text enumerateAttribute:NSFontAttributeName inRange:NSMakeRange(0, text.length) options:0
                  usingBlock:^(UIFont *existing, NSRange range, BOOL *stop) {
        if (!existing || [existing isEqual:font] || existing.pointSize < 12 || existing.pointSize > 19) return;
        if (!adjusted) adjusted = [text mutableCopy];
        [adjusted addAttribute:NSFontAttributeName value:font range:range];
    }];
    return adjusted ?: text;
}

%hook UILabel
- (void)setFont:(UIFont *)font {
    UIFont *row = objc_getAssociatedObject(self, &kRowFontKey);
    %orig(row && font.pointSize >= 12 && font.pointSize <= 19 ? row : font);
}
- (void)setAttributedText:(NSAttributedString *)text {
    UIFont *row = text.length ? objc_getAssociatedObject(self, &kRowFontKey) : nil;
    %orig(row ? inRowFont(text, row) : text);
}
%end

void SGRMusicRow(UIView *root) {
    if (!root) return;
    BOOL shelf = [root.accessibilityIdentifier isEqual:@"Components.UI.HomeCard"];
    BOOL library = SGClassNamed(root.class, @"YourLibrarySwipeableCollectionViewCellContainer");
    SGForEachView(root, ^(UIView *view) {
        if (![view isKindOfClass:UILabel.class]) return;
        UILabel *label = (UILabel *)view;
        CGFloat size = label.font.pointSize;
        if (size < 12 || size > 19 || !label.text.length || label.bounds.size.width < 42) return;
        BOOL detail = size < 15;
        CGFloat target = shelf ? 13 : MIN(size, detail ? 13 : 17);
        UIFont *font = [UIFont systemFontOfSize:target weight:UIFontWeightRegular];
        if (label.bounds.size.height < floor(font.lineHeight) - 2) return;
        objc_setAssociatedObject(label, &kRowFontKey, library || shelf ? font : nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (![label.font isEqual:font]) label.font = font;
        if (!library && !shelf) return;
        NSAttributedString *original = label.attributedText;
        NSAttributedString *adjusted = original.length ? inRowFont(original, font) : original;
        if (adjusted != original) label.attributedText = adjusted;
    });
}

static char kSurface, kList, kDrawer;
static BOOL neutral(UIColor *color, CGFloat *value, CGFloat *alpha) {
    CGFloat r, g, b, a;
    if (![color getRed:&r green:&g blue:&b alpha:&a] || a <= 0.01 || MAX(MAX(r,g),b) - MIN(MIN(r,g),b) > 0.045) return NO;
    *value = g;
    *alpha = a;
    return YES;
}

static void styleSurface(UIView *v, BOOL drawer, NSUInteger depth) {
    if (!v || depth > 30 || v.hidden) return;
    if ([v isKindOfClass:UIVisualEffectView.class]) {
        // Only the small blur panes created by Aura. Never enter UIKit's effect tree.
        UIVisualEffectView *pane = (UIVisualEffectView *)v;
        if (!pane.userInteractionEnabled && pane.bounds.size.height <= 52 && [pane.effect isKindOfClass:UIBlurEffect.class])
            SGRLightPane(pane);
        return;
    }
    if ([v.accessibilityIdentifier isEqualToString:@"Components.UI.CategoryCardBrowse"] ||
        [v isKindOfClass:UISegmentedControl.class] || SGClassNamed(v.class, @"ChipView")) return;
    BOOL light = SGRMusicLight();
    CGFloat shade = 0, alpha = 0;
    if ([v isKindOfClass:UIImageView.class]) {
        UIImageView *icon = (UIImageView *)v;
        if (light && icon.image.renderingMode == UIImageRenderingModeAlwaysTemplate && !SGClassIs(icon.superview.class, @"SPTEncoreIconView")) {
            UIColor *ink = SGRLightInk(icon.tintColor, icon);
            if (ink != icon.tintColor) icon.tintColor = ink;
        }
        return;
    }
    if ([v isKindOfClass:UILabel.class]) {
        UILabel *label = (UILabel *)v;
        // Its colour is turned as it is set (SGRLight.x).
        if (drawer && label.font.pointSize >= 15 && label.font.pointSize <= 18) {
            UIFont *font = [UIFont systemFontOfSize:16 weight:UIFontWeightRegular];
            if (![label.font isEqual:font]) label.font = font;
        }
        return;
    }
    if (SGClassIs(v.class, @"SPTEncoreIconView")) {
        SPTEncoreIconView *icon = (SPTEncoreIconView *)v;
        if (drawer && neutral(icon.foregroundColor, &shade, &alpha) && shade > 0.55) icon.foregroundColor = SGRAccent();
        // With Apple icons on, the symbol takes its colour as it is drawn (SGRAppleIcons.x).
        else if (light && !drawer && !SGRAppleIconsOn()) {
            UIColor *ink = SGRLightInk(icon.foregroundColor, icon);
            if (ink != icon.foregroundColor) icon.foregroundColor = ink;
        }
        return;
    }
    if (light && [v isKindOfClass:UITextField.class] && ![((UITextField *)v).textColor isEqual:SGRMusicInk()])
        ((UITextField *)v).textColor = SGRMusicInk();
    if (light && [v isKindOfClass:UITextView.class] && ![((UITextView *)v).textColor isEqual:SGRMusicInk()])
        ((UITextView *)v).textColor = SGRMusicInk();
    if ((light || drawer) && neutral(v.backgroundColor, &shade, &alpha) && alpha > 0.92 && shade <= 0.24) {
        UIColor *next = shade < 0.105 || (drawer && shade < 0.14) ? SGRMusicBase() : SGRMusicFill();
        if (SGRSheetPaneOf(v) && !drawer) v.backgroundColor = v.backgroundColor;   // through the hook, which knows a sheet's bands
        else if (![next isEqual:v.backgroundColor]) v.backgroundColor = next;
    }
    if (drawer && v.bounds.size.width > 145 && v.layer.cornerRadius >= 6 && v.layer.cornerRadius < 16) {
        v.layer.cornerRadius = 16;
        v.layer.cornerCurve = kCACornerCurveContinuous;
    }
    // A list can change its cells without laying out the page again.
    if ([v isKindOfClass:UICollectionView.class] || [v isKindOfClass:UITableView.class]) {
        if (!objc_getAssociatedObject(v, &kList)) {
            objc_setAssociatedObject(v, &kList, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            if (drawer) objc_setAssociatedObject(v, &kDrawer, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
    }
    for (UIView *child in v.subviews) styleSurface(child, drawer, depth + 1);
}

static void drawPage(UIView *view, BOOL drawer) {
    if (!view || (!drawer && !SGRMusicLight())) return;
    // Marked before it is on screen, so Spotify's first paint already lands on white.
    if (view.bounds.size.height > 200) SGRLightPage(view);
    if (!view.window) return;
    if (view.bounds.size.height > 200 && !objc_getAssociatedObject(view, &kSurface)) {
        objc_setAssociatedObject(view, &kSurface, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        SGRRepeatViewPass(view, @[@0.0, @0.35], ^(UIView *root) { styleSurface(root, drawer, 0); });
    }
    styleSurface(view, drawer, 0);
}

void SGRMusicSurface(UIView *view) { drawPage(view, NO); }

static void bindCell(UIView *cell) {
    if (SGRLightIn(cell)) {
        styleSurface(cell, NO, 0);
        // A row is filled after it is put in.
        __weak UIView *weak = cell;
        dispatch_async(dispatch_get_main_queue(), ^{ if (weak.window) styleSurface(weak, NO, 0); });
    }
    for (UIView *v = cell.superview; v; v = v.superview) {
        if (![v isKindOfClass:UICollectionView.class] && ![v isKindOfClass:UITableView.class]) continue;
        if (objc_getAssociatedObject(v, &kList)) styleSurface(cell, objc_getAssociatedObject(v, &kDrawer) != nil, 0);
        break;
    }
}

%hook UICollectionViewCell
- (void)didMoveToWindow {
    %orig;
    if (((UIView *)self).window) bindCell((UIView *)self);
}
%end

%hook UITableViewCell
- (void)didMoveToWindow {
    %orig;
    if (((UIView *)self).window) bindCell((UIView *)self);
}
%end

%ctor {
    if (!SGRedesignedUI()) return;
    %init;
    SGRPassView(NSClassFromString(@"_TtC23SideDrawer_ListPageImpl22SideDrawerListRootView"), ^(UIView *view) {
        drawPage(view, YES);
    });
    SGRPassControllersNamed(@[
        @"_TtC18Search_FeatureImpl35SearchUIContainerViewControllerImpl",
        @"_TtC18Search_FeatureImpl25RecentsSERPViewController",
        @"_TtC18Search_FeatureImpl22MainSERPViewController",
        @"_TtC18Search_FeatureImpl30AutocompleteSERPViewController",
        @"_TtC21Settings_PlatformImpl26SettingsListViewController"
    ], ^(UIViewController *controller) { SGRMusicSurface(controller.viewIfLoaded); });
}
