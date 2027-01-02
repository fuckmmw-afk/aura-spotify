// Original Aura contributions © 2026 fuckmmw. See /NOTICE for the GPL v3 §7(b) attribution term.
// The typefaces of the two big lyric styles, «По буквам» and «По одному слову»: San Francisco as they came, the system's
// other designs, the families iOS carries, and files of the user's own (.ttf, .otf, .ttc), kept in Application
// Support/Vitrine/LyricFonts and registered for this process. Apart from the app's own font (Shared/Fonts), and applied
// at once. Thread safe: the lock screen's clips are drawn off the main queue.
#import <CoreText/CoreText.h>
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

// A choice is a string: empty for San Francisco, "system:rounded|serif|mono", or "family:<name>".
NSArray<NSString *> *AULyricFontSystemChoices(void);
NSArray<NSString *> *AULyricFontPhoneChoices(void);   // the families of this iPhone, those with Russian letters first
NSArray<NSString *> *AULyricFontOwnChoices(void);     // the imported ones
NSString *AULyricFontName(NSString *_Nullable choice);
BOOL AULyricFontHasCyrillic(NSString *_Nullable choice);
// How many weights the choice tells apart, 1 for a single file: then there is no weight to pick.
NSUInteger AULyricFontWeights(NSString *_Nullable choice);

// «Толщина»: 0 thin, 1 regular, 2 bold, 3 black.
// A choice at a weight as a small number, which settings carry; the same number is the same font until the files change.
// Never 0, which the styles keep for the font they came with.
NSInteger AULyricFontHandle(NSString *_Nullable choice, NSInteger weight);
// The font, with `matrix` if any, its capitals as tall as San Francisco's at `size` when `evened`. NULL for handle 0.
CTFontRef _Nullable AULyricFontCreate(NSInteger handle, CGFloat size, const CGAffineTransform *_Nullable matrix, BOOL evened) CF_RETURNS_RETAINED;
// The same choice said in words, for the name of a picture that is kept on disk.
NSString *AULyricFontIdentity(NSInteger handle);

// Copies the files in. Answers the choices they brought, in order, and how many files were no fonts.
NSArray<NSString *> *AULyricFontImport(NSArray<NSURL *> *files, NSUInteger *_Nullable refused);
void AULyricFontDelete(NSString *choice);

NS_ASSUME_NONNULL_END
