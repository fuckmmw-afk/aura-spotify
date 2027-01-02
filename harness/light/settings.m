// Aura's settings in the simulator with the whole tweak loaded: a page by its factory's name, as the menu opens it.
//   settings <factory|menu|whatsnew> [dark] [tab=N] [row=Title [then=Title]] [import=font,font] [scroll=Y] [search=words] [key:number ...] [key~string ...]
#import <UIKit/UIKit.h>
#import <dlfcn.h>

void SGOpenModSettings(UIView *source);
void SGShowWhatsNew(void);

@interface NSObject (AuraPages)
@property (nonatomic, readonly) NSArray *settingsSections, *rows;
@property (nonatomic, readonly) NSString *title;
@property (nonatomic, readonly) UIViewController *(^page)(void);
@property (nonatomic, readonly) UITableView *tableView;
@end

@interface SGRHarnessDelegate : UIResponder <UIApplicationDelegate>
@property (nonatomic, strong) UIWindow *window;
@end

static NSString *word(NSString *name) {
    for (NSString *each in NSProcessInfo.processInfo.arguments) if ([each hasPrefix:[name stringByAppendingString:@"="]]) return [each substringFromIndex:name.length + 1];
    return nil;
}

static UIScrollView *tableIn(UIView *view) {
    if ([view isKindOfClass:UITableView.class]) return (UIScrollView *)view;
    for (UIView *sub in view.subviews.reverseObjectEnumerator) {
        UIScrollView *found = tableIn(sub);
        if (found) return found;
    }
    return nil;
}

static UIView *fieldIn(UIView *view) {
    if ([view isKindOfClass:UITextField.class]) return view;
    for (UIView *sub in view.subviews) {
        UIView *found = fieldIn(sub);
        if (found) return found;
    }
    return nil;
}

static void after(double seconds, void (^then)(void)) {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(seconds * NSEC_PER_SEC)), dispatch_get_main_queue(), then);
}

static void importFonts(void) {
    NSMutableArray<NSURL *> *files = [NSMutableArray array];
    for (NSString *path in [word(@"import") componentsSeparatedByString:@","]) [files addObject:[NSURL fileURLWithPath:path]];
    NSArray *(*import)(NSArray *, NSUInteger *) = (NSArray *(*)(NSArray *, NSUInteger *))dlsym(RTLD_DEFAULT, "AULyricFontImport");
    if (!files.count || !import) return;
    NSUInteger refused = 0;
    NSArray *brought = import(files, &refused);
    NSLog(@"fonts imported: %@, %lu refused", [brought componentsJoinedByString:@", "], (unsigned long)refused);
}

// Spotify's own controller by its name: Aura's pages then draw their bar themselves (SGPageOwnsBar), as on the phone.
@interface SPNavigationController : UINavigationController
@end
@implementation SPNavigationController
@end

@implementation SGRHarnessDelegate
- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)options {
    self.window = [[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
    UIViewController *root = [UIViewController new];
    root.view.backgroundColor = UIColor.blackColor;
    SPNavigationController *nav = [[SPNavigationController alloc] initWithRootViewController:root];
    self.window.rootViewController = nav;
    [self.window makeKeyAndVisible];
    NSString *name = NSProcessInfo.processInfo.arguments[1];
    after(0.6, ^{
        if ([name isEqualToString:@"menu"]) SGOpenModSettings(root.view);
        else if ([name isEqualToString:@"whatsnew"]) SGShowWhatsNew();
        else {
            void *made = dlsym(RTLD_DEFAULT, name.UTF8String);
            if (!made) { NSLog(@"no page %@", name); return; }
            NSString *tab = word(@"tab"), *title = word(@"row");
            UIViewController *page = tab ? ((UIViewController *(*)(NSInteger))made)(tab.integerValue) : ((UIViewController *(*)(void))made)();
            importFonts();
            for (NSString *each in @[title ?: @"", word(@"then") ?: @""]) {
                UIViewController *from = page;
                if (each.length) for (NSObject *section in from.settingsSections) for (NSObject *row in section.rows) {
                    if ([row.title isEqualToString:each] && row.page) page = row.page();
                }
            }
            [nav pushViewController:page animated:NO];
        }
    });
    after(2.2, ^{
        NSString *scroll = word(@"scroll"), *search = word(@"search");
        UIView *top = nav.presentedViewController.view ?: nav.topViewController.view;
        if (scroll) [tableIn(top) setContentOffset:CGPointMake(0, scroll.doubleValue) animated:YES];
        UITextField *field = search ? (UITextField *)fieldIn(top) : nil;
        if (field) {
            [field becomeFirstResponder];
            after(0.6, ^{ [field insertText:search]; });
        }
    });
    return YES;
}
@end

__attribute__((constructor(102))) static void settings(void) {
    NSUserDefaults *store = NSUserDefaults.standardUserDefaults;
    [store removePersistentDomainForName:NSBundle.mainBundle.bundleIdentifier];
    NSArray<NSString *> *words = NSProcessInfo.processInfo.arguments;
    [store setBool:YES forKey:@"spotifyglass.redesign"];
    [store setInteger:[words containsObject:@"dark"] ? 2 : 1 forKey:@"spotifyglass.redesign.music.theme"];
    for (NSString *each in words) {
        NSArray<NSString *> *pair = [each componentsSeparatedByString:@":"];
        NSArray<NSString *> *text = [each componentsSeparatedByString:@"~"];
        if (text.count == 2) [store setObject:text[1] forKey:text[0]];
        else if (pair.count == 2) [store setObject:@(pair[1].doubleValue) forKey:pair[0]];
    }
}

int main(int argc, char *argv[]) {
    @autoreleasepool {
        return UIApplicationMain(argc, argv, nil, NSStringFromClass(SGRHarnessDelegate.class));
    }
}
