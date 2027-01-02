// Original Aura contributions © 2026 fuckmmw. See /NOTICE for the GPL v3 §7(b) attribution term.
// The settings of the lyrics' three styles, one picked at a time by its picture on the Lyrics page: the ordinary lines
// (Redesigned/Lyrics), the typewriter and the poster (UI/AUTypeLyrics), each with a page of its own under the lyrics
// playing in it. And of their timing: the ear, the words and the recognition.
#import <UIKit/UIKit.h>

@class SGModRow, SGModSection;

// «Стиль текста» as cards, with the link to the chosen style's page.
SGModSection *AULyricStyleSection(void);
// The lyrics playing in the chosen style on a card across the page, to be kept over its rows.
UIView *AULyricStageView(void);
UIViewController *AULyricTimingPage(void);   // «Тайминг»
NSArray<SGModRow *> *AUTypeLockRows(void);   // the typewriter's numbers on the lock screen
