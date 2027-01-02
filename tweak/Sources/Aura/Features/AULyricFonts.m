// Original Aura contributions © 2026 fuckmmw. See /NOTICE for the GPL v3 §7(b) attribution term.
#import "AULyricFonts.h"
#import "Aura/Core/AUCore.h"

static NSString *const kFamily = @"family:";
static const CGFloat kCapitals = 0.705;   // San Francisco's capitals, in em

static NSObject *guard(void) {
    static NSObject *guard;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ guard = [NSObject new]; });
    return guard;
}

#pragma mark - the files

static NSURL *folder(void) {
    NSURL *support = [NSFileManager.defaultManager URLsForDirectory:NSApplicationSupportDirectory inDomains:NSUserDomainMask].firstObject;
    return [[support URLByAppendingPathComponent:@"Vitrine" isDirectory:YES] URLByAppendingPathComponent:@"LyricFonts" isDirectory:YES];
}

static NSArray<NSURL *> *storedFiles(void) {
    NSArray<NSURL *> *files = [NSFileManager.defaultManager contentsOfDirectoryAtURL:folder() includingPropertiesForKeys:nil
                                                                            options:NSDirectoryEnumerationSkipsHiddenFiles error:nil];
    return [files sortedArrayUsingComparator:^NSComparisonResult(NSURL *a, NSURL *b) { return [a.lastPathComponent compare:b.lastPathComponent]; }] ?: @[];
}

// The families in a file, none when Core Text finds no font in it.
static NSOrderedSet<NSString *> *familiesIn(NSURL *file) {
    NSMutableOrderedSet<NSString *> *names = [NSMutableOrderedSet orderedSet];
    for (id face in CFBridgingRelease(CTFontManagerCreateFontDescriptorsFromURL((__bridge CFURLRef)file))) {
        NSString *name = CFBridgingRelease(CTFontDescriptorCopyAttribute((__bridge CTFontDescriptorRef)face, kCTFontFamilyNameAttribute));
        if (name.length) [names addObject:name];
    }
    return names;
}

// The imported families by name, each with its files. Registers what is not registered yet. Under the guard.
static NSMutableDictionary<NSString *, NSMutableArray<NSURL *> *> *gOwn;
static NSUInteger gRevision;   // counts the changes of the files: a handle made before one may hold faces that are gone

static NSDictionary<NSString *, NSArray<NSURL *> *> *own(void) {
    if (gOwn) return gOwn;
    gOwn = [NSMutableDictionary dictionary];
    for (NSURL *file in storedFiles()) {
        CFErrorRef error = NULL;
        // A face that is there already, from iOS or the app's own font, is refused as a duplicate and can be used all the same.
        if (!CTFontManagerRegisterFontsForURL((__bridge CFURLRef)file, kCTFontManagerScopeProcess, &error)) {
            NSError *failure = CFBridgingRelease(error);
            AULog(@"lyric fonts: %@ not registered: %@", file.lastPathComponent, failure.localizedDescription);
        }
        for (NSString *family in familiesIn(file)) {
            if (!gOwn[family]) gOwn[family] = [NSMutableArray array];
            [gOwn[family] addObject:file];
        }
    }
    return gOwn;
}

static void filesChanged(void) {
    gOwn = nil;
    gRevision++;
}

NSArray<NSString *> *AULyricFontImport(NSArray<NSURL *> *files, NSUInteger *refused) {
    NSMutableOrderedSet<NSString *> *brought = [NSMutableOrderedSet orderedSet];
    NSUInteger bad = 0;
    @synchronized (guard()) {
        NSFileManager *manager = NSFileManager.defaultManager;
        [manager createDirectoryAtURL:folder() withIntermediateDirectories:YES attributes:nil error:nil];
        for (NSURL *file in files) {
            BOOL scoped = [file startAccessingSecurityScopedResource];
            NSOrderedSet<NSString *> *families = familiesIn(file);
            NSData *data = families.count ? [NSData dataWithContentsOfURL:file] : nil;
            // Two fonts can come in files of one name ("Regular.ttf"), so a file is kept under what it holds too.
            NSString *name = [NSString stringWithFormat:@"%lu-%08lx-%@", (unsigned long)data.length, (unsigned long)(data.hash & 0xffffffff), file.lastPathComponent];
            BOOL kept = data && [data writeToURL:[folder() URLByAppendingPathComponent:name] options:NSDataWritingAtomic error:nil];
            if (scoped) [file stopAccessingSecurityScopedResource];
            if (!kept) {
                bad++;
                continue;
            }
            for (NSString *family in families) [brought addObject:[kFamily stringByAppendingString:family]];
        }
        filesChanged();
        own();
    }
    AULog(@"lyric fonts: %lu files brought %@, %lu refused", (unsigned long)files.count, [brought.array componentsJoinedByString:@", "], (unsigned long)bad);
    if (refused) *refused = bad;
    return brought.array;
}

static NSString *familyOf(NSString *choice) {
    return [choice hasPrefix:kFamily] ? [choice substringFromIndex:kFamily.length] : nil;
}

void AULyricFontDelete(NSString *choice) {
    NSString *family = familyOf(choice);
    @synchronized (guard()) {
        for (NSURL *file in family ? own()[family] : nil) {
            CTFontManagerUnregisterFontsForURL((__bridge CFURLRef)file, kCTFontManagerScopeProcess, NULL);
            [NSFileManager.defaultManager removeItemAtURL:file error:nil];
        }
        filesChanged();
    }
}

#pragma mark - the choices

NSArray<NSString *> *AULyricFontSystemChoices(void) {
    return @[@"", @"system:rounded", @"system:serif", @"system:mono"];
}

NSArray<NSString *> *AULyricFontOwnChoices(void) {
    NSArray<NSString *> *names;
    @synchronized (guard()) {
        names = [own().allKeys sortedArrayUsingSelector:@selector(localizedCaseInsensitiveCompare:)];
    }
    NSMutableArray *choices = [NSMutableArray arrayWithCapacity:names.count];
    for (NSString *name in names) [choices addObject:[kFamily stringByAppendingString:name]];
    return choices;
}

NSArray<NSString *> *AULyricFontPhoneChoices(void) {
    static NSArray<NSString *> *choices;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSMutableArray<NSString *> *russian = [NSMutableArray array], *latin = [NSMutableArray array];
        for (NSString *family in @[@"Arial", @"Arial Rounded MT Bold", @"American Typewriter", @"Avenir Next", @"Avenir Next Condensed", @"Baskerville", @"Bodoni 72",
                                   @"Chalkboard SE", @"Chalkduster", @"Charter", @"Copperplate", @"Courier New", @"DIN Alternate", @"DIN Condensed",
                                   @"Didot", @"Futura", @"Georgia", @"Gill Sans", @"Helvetica Neue", @"Hoefler Text", @"Impact", @"Marker Felt", @"Menlo", @"Noteworthy",
                                   @"Optima", @"Palatino", @"Papyrus", @"Rockwell", @"Snell Roundhand", @"Times New Roman", @"Trebuchet MS", @"Verdana"]) {
            if (![UIFont fontNamesForFamilyName:family].count) continue;
            NSString *choice = [kFamily stringByAppendingString:family];
            [AULyricFontHasCyrillic(choice) ? russian : latin addObject:choice];
        }
        choices = [russian arrayByAddingObjectsFromArray:latin];
    });
    return choices;
}

NSString *AULyricFontName(NSString *choice) {
    if (!choice.length) return @"San Francisco";
    if ([choice isEqualToString:@"system:rounded"]) return @"SF Rounded";
    if ([choice isEqualToString:@"system:serif"]) return @"New York";
    if ([choice isEqualToString:@"system:mono"]) return @"SF Mono";
    return familyOf(choice) ?: choice;
}

#pragma mark - the faces

static CGFloat weightOf(NSInteger weight) {
    return weight <= 0 ? UIFontWeightLight : weight == 1 ? UIFontWeightRegular : weight == 2 ? UIFontWeightBold : UIFontWeightBlack;
}

static double traitOf(CTFontDescriptorRef face, CFStringRef trait) {
    NSDictionary *traits = CFBridgingRelease(CTFontDescriptorCopyAttribute(face, kCTFontTraitsAttribute));
    return [traits[(__bridge NSString *)trait] doubleValue];
}

// The family's face nearest the weight, upright and of the plain width where it has one.
static NSString *faceOf(NSString *family, NSInteger weight) {
    NSString *best = nil;
    double least = INFINITY;
    for (NSString *name in [UIFont fontNamesForFamilyName:family]) {
        CTFontDescriptorRef face = CTFontDescriptorCreateWithNameAndSize((__bridge CFStringRef)name, 12);
        if (!face) continue;
        double away = fabs(traitOf(face, kCTFontWeightTrait) - weightOf(weight)) + 2 * (fabs(traitOf(face, kCTFontSlantTrait)) > 0.01)
            + fabs(traitOf(face, kCTFontWidthTrait));
        CFRelease(face);
        if (away < least) {
            least = away;
            best = name;
        }
    }
    return best;
}

static CTFontRef create(NSString *choice, NSInteger weight, CGFloat size, const CGAffineTransform *matrix) CF_RETURNS_RETAINED {
    NSString *family = familyOf(choice);
    if (family) {
        if (![UIFont fontNamesForFamilyName:family].count) own();   // one of the imported, asked for before the list was
        NSString *face = faceOf(family, weight);
        if (face) return CTFontCreateWithName((__bridge CFStringRef)face, size, matrix);
    }
    UIFont *system = [UIFont systemFontOfSize:size weight:weightOf(weight)];
    UIFontDescriptorSystemDesign design = [choice isEqualToString:@"system:rounded"] ? UIFontDescriptorSystemDesignRounded
        : [choice isEqualToString:@"system:serif"] ? UIFontDescriptorSystemDesignSerif
        : [choice isEqualToString:@"system:mono"] ? UIFontDescriptorSystemDesignMonospaced : nil;
    UIFontDescriptor *descriptor = design ? [system.fontDescriptor fontDescriptorWithDesign:design] : nil;
    return CTFontCreateWithFontDescriptor((__bridge CTFontDescriptorRef)(descriptor ?: system.fontDescriptor), size, matrix);
}

BOOL AULyricFontHasCyrillic(NSString *choice) {
    if (!familyOf(choice)) return YES;
    @synchronized (guard()) {
        CTFontRef font = create(choice, 1, 12, NULL);
        if (!font) return NO;
        const UniChar letters[] = {0x0416, 0x042F, 0x042B, 0x0429};   // Ж Я Ы Щ
        CGGlyph glyphs[4];
        BOOL all = CTFontGetGlyphsForCharacters(font, letters, glyphs, 4);
        CFRelease(font);
        return all;
    }
}

NSUInteger AULyricFontWeights(NSString *choice) {
    NSString *family = familyOf(choice);
    if (!family) return 4;
    @synchronized (guard()) {
        own();
        NSMutableSet<NSString *> *faces = [NSMutableSet set];
        for (NSInteger weight = 0; weight < 4; weight++) {
            NSString *face = faceOf(family, weight);
            if (face) [faces addObject:face];
        }
        return MAX((NSUInteger)1, faces.count);
    }
}

#pragma mark - handles

@interface AULyricFace : NSObject
@property (nonatomic, copy) NSString *choice;
@property (nonatomic) NSInteger weight;
@property (nonatomic, strong) id font;       // at 100 pt: its copies are made from it
@property (nonatomic) CGFloat evening;       // × the size, for capitals as tall as San Francisco's
@end
@implementation AULyricFace
@end

static NSMutableArray<AULyricFace *> *gFaces;                     // by handle − 1
static NSMutableDictionary<NSString *, NSNumber *> *gHandles;

NSInteger AULyricFontHandle(NSString *choice, NSInteger weight) {
    choice = choice ?: @"";
    weight = MIN(3, MAX(0, weight));
    @synchronized (guard()) {
        NSString *key = [NSString stringWithFormat:@"%lu|%ld|%@", (unsigned long)gRevision, (long)weight, choice];
        NSNumber *kept = gHandles[key];
        if (kept) return kept.integerValue;
        if (!gFaces) {
            gFaces = [NSMutableArray array];
            gHandles = [NSMutableDictionary dictionary];
        }
        AULyricFace *face = [AULyricFace new];
        face.choice = choice;
        face.weight = weight;
        CTFontRef font = create(choice, weight, 100, NULL);
        CGFloat capitals = font ? CTFontGetCapHeight(font) / 100 : 0;
        face.evening = capitals > 0.2 ? MIN(1.5, MAX(0.7, kCapitals / capitals)) : 1;
        face.font = CFBridgingRelease(font);
        [gFaces addObject:face];
        gHandles[key] = @(gFaces.count);
        AULog(@"lyric fonts: %@ at weight %ld is %@, capitals %.2f em", AULyricFontName(choice), (long)weight,
              face.font ? CFBridgingRelease(CTFontCopyPostScriptName((__bridge CTFontRef)face.font)) : @"nothing", capitals);
        return (NSInteger)gFaces.count;
    }
}

static AULyricFace *faceAt(NSInteger handle) {
    @synchronized (guard()) {
        return handle > 0 && handle <= (NSInteger)gFaces.count ? gFaces[(NSUInteger)handle - 1] : nil;
    }
}

CTFontRef AULyricFontCreate(NSInteger handle, CGFloat size, const CGAffineTransform *matrix, BOOL evened) {
    AULyricFace *face = faceAt(handle);
    if (!face.font) return NULL;
    return CTFontCreateCopyWithAttributes((__bridge CTFontRef)face.font, size * (evened ? face.evening : 1), matrix, NULL);
}

NSString *AULyricFontIdentity(NSInteger handle) {
    AULyricFace *face = faceAt(handle);
    return face ? [NSString stringWithFormat:@"%@|%ld", face.choice, (long)face.weight] : @"-";
}
