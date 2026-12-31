// The queue's sheet and the ⋯ menu, mocked under Spotify's class names, with the whole tweak loaded. Words on the
// launch line: `queue` or `menu`, `dark`, and `drag` for a finger dragged up the long menu, which must scroll it and
// pick nothing (the log says what it did).
#import <UIKit/UIKit.h>
#import <dlfcn.h>
#import <os/log.h>

#define HLog(fmt, ...) os_log(OS_LOG_DEFAULT, "[harness] %{public}s", [NSString stringWithFormat:(fmt), ##__VA_ARGS__].UTF8String)
void SGHarnessDrag(UIWindow *window, CGPoint from, CGPoint to, NSTimeInterval seconds);

static UIColor *gray(CGFloat white) { return [UIColor colorWithRed:white green:white blue:white alpha:1]; }
static BOOL told(NSString *word) { return [NSProcessInfo.processInfo.arguments containsObject:word]; }

@interface _TtCOOO17NowPlaying_ECMKit11QueueHeader2UI7Private10PillButton : UIButton @end
@implementation _TtCOOO17NowPlaying_ECMKit11QueueHeader2UI7Private10PillButton
- (void)layoutSubviews { [super layoutSubviews]; }
- (void)setHidden:(BOOL)hidden { [super setHidden:hidden]; }
@end

@interface _TtC28EncoreConsumerMobile_BaseKit14PlayButtonView : UIView @end
@implementation _TtC28EncoreConsumerMobile_BaseKit14PlayButtonView
- (void)layoutSubviews { [super layoutSubviews]; }
@end

@interface _TtC14Queue_ViewImpl20SessionModifiersView : UIView @end
@implementation _TtC14Queue_ViewImpl20SessionModifiersView
- (void)layoutSubviews { [super layoutSubviews]; }
- (void)setHidden:(BOOL)hidden { [super setHidden:hidden]; }
@end

static UILabel *words(UIView *parent, NSString *text, CGRect frame, UIFont *font, UIColor *color) {
    UILabel *label = [[UILabel alloc] initWithFrame:frame];
    label.text = text;
    label.font = font;
    label.textColor = color;
    [parent addSubview:label];
    return label;
}

@interface _TtC14Queue_ViewImpl9QueueCell : UITableViewCell @end
@implementation _TtC14Queue_ViewImpl9QueueCell
- (void)layoutSubviews { [super layoutSubviews]; }
- (void)didMoveToWindow { [super didMoveToWindow]; }
- (void)didMoveToSuperview { [super didMoveToSuperview]; }
- (void)setBackgroundColor:(UIColor *)color { [super setBackgroundColor:color]; }
- (void)setSelected:(BOOL)selected animated:(BOOL)animated { [super setSelected:selected animated:animated]; }
- (void)setHighlighted:(BOOL)highlighted animated:(BOOL)animated { [super setHighlighted:highlighted animated:animated]; }
- (void)addSubview:(UIView *)view { [super addSubview:view]; }
@end

@interface _TtC14Queue_ViewImpl19QueueViewController : UIViewController <UITableViewDataSource> @end
@implementation _TtC14Queue_ViewImpl19QueueViewController
- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = gray(0.12);
    CGFloat wide = UIScreen.mainScreen.bounds.size.width;
    words(self.view, @"Очередь", CGRectMake(16, 24, 200, 28), [UIFont boldSystemFontOfSize:22], UIColor.whiteColor);
    UIView *play = [[_TtC28EncoreConsumerMobile_BaseKit14PlayButtonView alloc] initWithFrame:CGRectMake(wide - 56, 70, 40, 40)];
    play.accessibilityIdentifier = @"header-play-button";
    play.backgroundColor = UIColor.whiteColor;
    play.layer.cornerRadius = 20;
    UIImageView *pause = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"pause.fill"]];
    pause.tintColor = UIColor.blackColor;
    pause.frame = CGRectMake(12, 11, 16, 18);
    [play addSubview:pause];
    [self.view addSubview:play];
    words(self.view, @"mewtwo", CGRectMake(80, 70, 220, 20), [UIFont systemFontOfSize:16], [UIColor colorWithRed:0.12 green:0.84 blue:0.38 alpha:1]);
    words(self.view, @"Ken Carson", CGRectMake(80, 92, 220, 18), [UIFont systemFontOfSize:13], gray(0.7));
    CGFloat x = wide - 160;
    for (NSString *title in @[@"Clear", @"Edit"]) {
        UIButton *pill = [[_TtCOOO17NowPlaying_ECMKit11QueueHeader2UI7Private10PillButton alloc] initWithFrame:CGRectMake(x, 124, 66, 32)];
        [pill setTitle:title forState:UIControlStateNormal];
        pill.titleLabel.font = [UIFont boldSystemFontOfSize:13];
        pill.backgroundColor = [UIColor colorWithWhite:1 alpha:0.1];
        pill.layer.cornerRadius = 16;
        [self.view addSubview:pill];
        x += 76;
    }
    words(self.view, @"Далее в очереди", CGRectMake(16, 128, 200, 24), [UIFont boldSystemFontOfSize:16], UIColor.whiteColor);
    UITableView *table = [[UITableView alloc] initWithFrame:CGRectMake(0, 164, wide, 420)];
    table.backgroundColor = gray(0.12);
    table.separatorStyle = UITableViewCellSeparatorStyleNone;
    table.rowHeight = 64;
    [table registerClass:_TtC14Queue_ViewImpl9QueueCell.class forCellReuseIdentifier:@"cell"];
    table.dataSource = self;
    [self.view addSubview:table];
    UIView *bar = [[_TtC14Queue_ViewImpl20SessionModifiersView alloc] initWithFrame:CGRectMake(0, 584, wide, 96)];
    bar.backgroundColor = gray(0.12);
    NSArray *names = @[@"Shuffle", @"Repeat", @"Timer"], *glyphs = @[@"shuffle", @"repeat", @"timer"];
    for (int i = 0; i < 3; i++) {
        UIView *tile = [[UIView alloc] initWithFrame:CGRectMake(16 + i * (wide - 32) / 3, 8, (wide - 56) / 3, 60)];
        tile.backgroundColor = [UIColor colorWithWhite:1 alpha:0.1];
        tile.layer.cornerRadius = 8;
        UIImageView *glyph = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:glyphs[i]]];
        glyph.tintColor = UIColor.whiteColor;
        glyph.frame = CGRectMake(tile.bounds.size.width / 2 - 10, 10, 20, 18);
        [tile addSubview:glyph];
        words(tile, names[i], CGRectMake(0, 34, tile.bounds.size.width, 18), [UIFont systemFontOfSize:12], UIColor.whiteColor).textAlignment = NSTextAlignmentCenter;
        [bar addSubview:tile];
    }
    [self.view addSubview:bar];
}
- (void)viewDidLayoutSubviews { [super viewDidLayoutSubviews]; }
- (void)viewDidAppear:(BOOL)animated { [super viewDidAppear:animated]; }
- (NSInteger)tableView:(UITableView *)table numberOfRowsInSection:(NSInteger)section { return 20; }
- (UITableViewCell *)tableView:(UITableView *)table cellForRowAtIndexPath:(NSIndexPath *)path {
    UITableViewCell *cell = [table dequeueReusableCellWithIdentifier:@"cell" forIndexPath:path];
    cell.backgroundColor = gray(0.12);
    if (cell.contentView.subviews.count) return cell;
    UIView *stack = [[UIView alloc] initWithFrame:CGRectMake(0, 0, table.bounds.size.width, 64)];
    stack.backgroundColor = gray(0.12);
    UIView *art = [[UIView alloc] initWithFrame:CGRectMake(16, 8, 48, 48)];
    art.accessibilityIdentifier = @"Encore.ImageView";
    art.backgroundColor = [UIColor colorWithHue:fmod(path.row * 0.17, 1) saturation:0.5 brightness:0.7 alpha:1];
    [stack addSubview:art];
    words(stack, [NSString stringWithFormat:@"Песня %ld", (long)path.row + 1], CGRectMake(80, 11, 220, 21), [UIFont systemFontOfSize:16], UIColor.whiteColor);
    words(stack, @"Destroy Lonely", CGRectMake(80, 33, 220, 18), [UIFont systemFontOfSize:13], gray(0.7));
    UIImageView *grip = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"line.3.horizontal"]];
    grip.tintColor = gray(0.7);
    grip.frame = CGRectMake(table.bounds.size.width - 40, 24, 20, 14);
    [stack addSubview:grip];
    [cell.contentView addSubview:stack];
    return cell;
}
@end

@interface MenusDelegate : UIResponder <UIApplicationDelegate>
@property (nonatomic, strong) UIWindow *window;
@end
@implementation MenusDelegate
- (UIMenu *)menu {
    NSMutableArray *rows = [NSMutableArray array];
    NSArray *names = @[@"Перейти к альбому", @"Перейти к артисту", @"Скорость и тон", @"Источник текста", @"Таймер сна", @"Поделиться", @"Добавить в очередь",
                       @"Добавить в плейлист", @"Радио по треку", @"Об авторах", @"Показать код Spotify", @"Скрыть трек", @"Качество", @"Устройства", @"Сообщить", @"Настройки"];
    for (NSString *name in names) {
        UIAction *row = [UIAction actionWithTitle:name image:[UIImage systemImageNamed:@"music.note"] identifier:nil
                                          handler:^(UIAction *action) { HLog(@"FAIL picked %@", name); }];
        if (rows.count == 2) row.subtitle = @"1.0×";
        if (rows.count == 4) row.state = UIMenuElementStateOn;
        if (rows.count == 11) row.attributes = UIMenuElementAttributesDestructive;
        [rows addObject:row];
    }
    return [UIMenu menuWithTitle:@"" children:rows];
}
- (void)look:(NSString *)moment {
    for (UIWindowScene *scene in UIApplication.sharedApplication.connectedScenes) for (UIWindow *window in scene.windows) {
        NSMutableArray *left = [NSMutableArray arrayWithObject:window];
        while (left.count) {
            UIView *view = left.lastObject;
            [left removeLastObject];
            [left addObjectsFromArray:view.subviews];
            if (![NSStringFromClass(view.class) isEqualToString:@"SGRDropdownScrollView"]) continue;
            UIScrollView *scroll = (id)view;
            HLog(@"%@: the menu stands at %.0f of %.0f, %.0f tall", moment, scroll.contentOffset.y, scroll.contentSize.height, scroll.bounds.size.height);
        }
    }
}
- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)options {
    self.window = [[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
    UIViewController *root = [UIViewController new];
    CGRect all = self.window.bounds;
    root.view.backgroundColor = [UIColor colorWithRed:0.35 green:0.2 blue:0.25 alpha:1];
    UIView *stripe = [[UIView alloc] initWithFrame:CGRectMake(0, 200, all.size.width, 160)];
    stripe.backgroundColor = [UIColor colorWithRed:0.9 green:0.6 blue:0.3 alpha:1];
    [root.view addSubview:stripe];
    self.window.rootViewController = root;
    [self.window makeKeyAndVisible];
    if (told(@"queue")) {
        UIView *pane = [[UIView alloc] initWithFrame:CGRectMake(0, 120, all.size.width, all.size.height - 120)];
        pane.accessibilityIdentifier = @"sheet-view";
        pane.backgroundColor = gray(0.12);
        pane.clipsToBounds = YES;
        [root.view addSubview:pane];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC), dispatch_get_main_queue(), ^{
            UIViewController *queue = [_TtC14Queue_ViewImpl19QueueViewController new];
            [root addChildViewController:queue];
            queue.view.frame = pane.bounds;
            [pane addSubview:queue.view];
            [queue didMoveToParentViewController:root];
        });
        return YES;
    }
    UIButton *more = [[UIButton alloc] initWithFrame:CGRectMake(all.size.width - 60, 70, 44, 44)];
    [more setImage:[UIImage systemImageNamed:@"ellipsis"] forState:UIControlStateNormal];
    [root.view addSubview:more];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 2 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        BOOL (*present)(UIView *, UIMenu *, void (^)(UIMenuElement *)) = dlsym(RTLD_DEFAULT, "SGRDropdownPresent");
        BOOL shown = present && present(more, [self menu], ^(UIMenuElement *picked) { if (picked) HLog(@"FAIL picked %@", picked.title); });
        HLog(@"menu shown: %d (%d)", shown, present != NULL);
    });
    if (told(@"drag")) dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 5 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        [self look:@"before the drag"];
        UIWindow *top = nil;
        for (UIWindow *window in self.window.windowScene.windows) if (!window.hidden && window.windowLevel > top.windowLevel) top = window;
        SGHarnessDrag(top ?: self.window, CGPointMake(all.size.width - 140, 420), CGPointMake(all.size.width - 140, 200), 0.6);
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 2 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{ [self look:@"after the drag"]; });
    });
    return YES;
}
@end

int main(int argc, char *argv[]) {
    @autoreleasepool { return UIApplicationMain(argc, argv, nil, NSStringFromClass(MenusDelegate.class)); }
}
