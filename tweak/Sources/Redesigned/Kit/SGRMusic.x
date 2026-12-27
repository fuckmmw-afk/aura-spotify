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
        if (![label.font isEqual:font]) label.font = font;
        if (!library && !shelf) return;
        NSAttributedString *original = label.attributedText;
        if (!original.length) return;
        __block NSMutableAttributedString *adjusted = nil;
        [original enumerateAttribute:NSFontAttributeName inRange:NSMakeRange(0, original.length) options:0
                          usingBlock:^(UIFont *existing, NSRange range, BOOL *stop) {
            if (!existing || [existing isEqual:font] || existing.pointSize < 12 || existing.pointSize > 19) return;
            if (!adjusted) adjusted = [original mutableCopy];
            [adjusted addAttribute:NSFontAttributeName value:font range:range];
        }];
        if (adjusted) label.attributedText = adjusted;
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
        static char adapted;
        UIVisualEffectView *pane = (UIVisualEffectView *)v;
        if (SGRMusicLight() && !pane.userInteractionEnabled && pane.bounds.size.height <= 52 &&
            [pane.effect isKindOfClass:UIBlurEffect.class] && !objc_getAssociatedObject(pane, &adapted)) {
            objc_setAssociatedObject(pane, &adapted, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            pane.effect = SGRMusicBlur();
        }
        return;
    }
    if ([v.accessibilityIdentifier isEqualToString:@"Components.UI.CategoryCardBrowse"] ||
        [v isKindOfClass:UISegmentedControl.class] || SGClassNamed(v.class, @"ChipView")) return;
    BOOL light = SGRMusicLight();
    CGFloat shade = 0, alpha = 0;
    if ([v isKindOfClass:UIImageView.class]) {
        UIImageView *icon = (UIImageView *)v;
        if (light && icon.image.renderingMode == UIImageRenderingModeAlwaysTemplate &&
            neutral(icon.tintColor, &shade, &alpha) && shade > 0.55) icon.tintColor = SGRMusicInk();
        return;
    }
    if ([v isKindOfClass:UILabel.class]) {
        UILabel *label = (UILabel *)v;
        if (light && neutral(label.textColor, &shade, &alpha) && shade > 0.55)
            label.textColor = shade >= 0.92 && alpha >= 0.86 ? SGRMusicInk() : SGRMusicDetail();
        if (drawer && label.font.pointSize >= 15 && label.font.pointSize <= 18) {
            UIFont *font = [UIFont systemFontOfSize:16 weight:UIFontWeightRegular];
            if (![label.font isEqual:font]) label.font = font;
        }
        return;
    }
    if (SGClassIs(v.class, @"SPTEncoreIconView")) {
        SPTEncoreIconView *icon = (SPTEncoreIconView *)v;
        if (neutral(icon.foregroundColor, &shade, &alpha) && shade > 0.55 && (light || drawer))
            icon.foregroundColor = drawer ? SGRAccent() : SGRMusicInk();
        return;
    }
    if (light && [v isKindOfClass:UITextField.class] && ![((UITextField *)v).textColor isEqual:SGRMusicInk()])
        ((UITextField *)v).textColor = SGRMusicInk();
    if (light && [v isKindOfClass:UITextView.class] && ![((UITextView *)v).textColor isEqual:SGRMusicInk()])
        ((UITextView *)v).textColor = SGRMusicInk();
    if (neutral(v.backgroundColor, &shade, &alpha) && alpha > 0.92 && shade <= 0.24) {
        UIColor *next = shade < 0.105 || (drawer && shade < 0.14) ? SGRMusicBase() : SGRMusicFill();
        if (![next isEqual:v.backgroundColor]) v.backgroundColor = next;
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
    if (!view || !view.window || (!drawer && !SGRMusicLight())) return;
    if (view.bounds.size.height > 200 && !objc_getAssociatedObject(view, &kSurface)) {
        objc_setAssociatedObject(view, &kSurface, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        SGRRepeatViewPass(view, @[@0.0, @0.35], ^(UIView *root) { styleSurface(root, drawer, 0); });
    }
    styleSurface(view, drawer, 0);
}

void SGRMusicSurface(UIView *view) { drawPage(view, NO); }

static void bindCell(UIView *cell) {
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
