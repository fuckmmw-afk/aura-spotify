// Original Aura contributions © 2026 fuckmmw. See /NOTICE for the GPL v3 §7(b) attribution term.
// Aura is in Russian everywhere, not only on the settings pages. Alerts, menus, buttons and labels the mod
// draws outside Mod Settings were written in English and set their text directly; these hooks pass each such
// text through SGL on its way in. SGL answers only for exact English lines of Core/Languages/ru.m and
// returns everything else untouched, so Spotify's own text is not changed.
#import <UIKit/UIKit.h>
#import "Core/SGLanguage.h"

static inline NSString *ru(NSString *text) {
    return [text isKindOfClass:NSString.class] && text.length ? SGL(text) : text;
}

%hook UILabel
- (void)setText:(NSString *)text { %orig(ru(text)); }
%end

%hook UIButton
- (void)setTitle:(NSString *)title forState:(UIControlState)state { %orig(ru(title), state); }
%end

%hook UIAlertController
+ (instancetype)alertControllerWithTitle:(NSString *)title message:(NSString *)message preferredStyle:(UIAlertControllerStyle)style {
    return %orig(ru(title), ru(message), style);
}
- (void)setTitle:(NSString *)title { %orig(ru(title)); }
- (void)setMessage:(NSString *)message { %orig(ru(message)); }
%end

%hook UIAlertAction
+ (instancetype)actionWithTitle:(NSString *)title style:(UIAlertActionStyle)style handler:(void (^)(UIAlertAction *))handler {
    return %orig(ru(title), style, handler);
}
%end

%hook UIAction
+ (instancetype)actionWithTitle:(NSString *)title image:(UIImage *)image identifier:(UIActionIdentifier)identifier handler:(UIActionHandler)handler {
    return %orig(ru(title), image, identifier, handler);
}
- (void)setTitle:(NSString *)title { %orig(ru(title)); }
- (void)setSubtitle:(NSString *)subtitle { %orig(ru(subtitle)); }
%end

%hook UIMenu
+ (instancetype)menuWithTitle:(NSString *)title image:(UIImage *)image identifier:(UIMenuIdentifier)identifier options:(UIMenuOptions)options children:(NSArray<UIMenuElement *> *)children {
    return %orig(ru(title), image, identifier, options, children);
}
%end

%hook UIViewController
- (void)setTitle:(NSString *)title { %orig(ru(title)); }
%end

%hook UINavigationItem
- (void)setTitle:(NSString *)title { %orig(ru(title)); }
%end
