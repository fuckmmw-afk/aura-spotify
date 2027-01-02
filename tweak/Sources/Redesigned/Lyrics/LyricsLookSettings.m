// The look of the lyrics' ordinary lines: a preset from a menu and the five numbers under it, with the lyrics playing in
// them kept over the page (the caller's view), so every change shows as it is made.
#import "Core/SGCore.h"
#import "Settings/SGModPage.h"
#import "LyricsLook.h"

typedef void (^SGRLookChange)(SGRLyricsLook *look, double value);

static NSString *share(double value) {
    return value <= 0 ? @"Off" : [NSString stringWithFormat:@"%.0f%%", value * 100];
}

static NSString *points(double value) {
    return [NSString stringWithFormat:@"%.0f pt", value];
}

static SGModRow *lookSlider(NSString *title, double least, double most, double step, CGFloat (^read)(SGRLyricsLook look),
                            SGRLookChange change, NSString *(^format)(double value)) {
    return SGSliderRow(title, nil, least, most, step, ^double { return read(SGRLyricsLookNow()); }, ^(double value) {
        SGRLyricsLook look = SGRLyricsLookNow();
        change(&look, value);
        SGRSetLyricsLook(look, nil);
    }, format);
}

NSString *SGRLyricsLookName(void) {
    NSInteger chosen = SGRLyricsLookPresetIndex(SGRLyricsLookNow());
    return chosen < 0 ? @"Custom" : SGRLyricsLookPresetNames()[(NSUInteger)chosen];
}

UIViewController *SGRLyricsLinesPage(UIView *stage) {
    SGModRow *preset = SGMenuRow(@"Preset", SGRLyricsLookPresetNames(), ^NSString *{ return SGRLyricsLookName(); },
                                 ^(NSInteger index) { SGRSetLyricsLook(SGRLyricsLookPreset((NSUInteger)index), nil); });
    NSArray<SGModRow *> *rows = @[
        lookSlider(@"Text size", 22, 40, 1, ^CGFloat(SGRLyricsLook l) { return l.size; },
                   ^(SGRLyricsLook *l, double v) { l->size = v; }, ^NSString *(double v) { return points(v); }),
        lookSlider(@"Line spacing", 12, 40, 2, ^CGFloat(SGRLyricsLook l) { return l.spacing; },
                   ^(SGRLyricsLook *l, double v) { l->spacing = v; }, ^NSString *(double v) { return points(v); }),
        lookSlider(@"Blur", 0, 2, 0.1, ^CGFloat(SGRLyricsLook l) { return l.blur; },
                   ^(SGRLyricsLook *l, double v) { l->blur = v; }, ^NSString *(double v) { return share(v); }),
        lookSlider(@"Glow", 0, 2, 0.1, ^CGFloat(SGRLyricsLook l) { return l.glow; },
                   ^(SGRLyricsLook *l, double v) { l->glow = v; }, ^NSString *(double v) { return share(v); }),
        lookSlider(@"Wave", 0, 2, 0.1, ^CGFloat(SGRLyricsLook l) { return l.wave; },
                   ^(SGRLyricsLook *l, double v) { l->wave = v; }, ^NSString *(double v) { return share(v); }),
    ];
    SGModPage *page = [[SGModPage alloc] initWithTitle:@"Вид строк" intro:nil sections:@[
        SGSection(nil, @[preset]),
        SGNotedSection(nil, rows, @"Blur is how much the lines away from the one sung soften. Glow and Wave are how strongly a held "
                                  @"word glows and its letters rise. 100% is Apple Music's."),
    ] footer:nil];
    page.pinnedLeast = 150;
    page.pagePinned = stage;
    return page;
}
