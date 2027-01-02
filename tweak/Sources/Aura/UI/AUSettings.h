// Original Aura contributions © 2026 fuckmmw. See /NOTICE for the GPL v3 §7(b) attribution term.
// The settings pages of Aura's own features; App/ lists them. Each choice has one place: how a cover moves is on «Живая
// обложка» with its numbers a page deeper (AUTuningPage.h), Fill is one of the player's backgrounds, and all of the lock
// screen is under one page.
#import <UIKit/UIKit.h>

@class SGModRow, SGModSection;

UIViewController *AUDepthPage(void);         // «Живая обложка»
UIViewController *AUThemePage(void);         // «Цвет из обложки»
UIViewController *AULockScreenPage(void);    // the lock screen's ground, lyrics, card and Live Activity
UIViewController *AUModelsPage(void);        // «Модели и кеш»
UIViewController *AUDiagnosticsPage(void);   // «Нагрузка»

// What goes under the player's background while it is Fill.
SGModSection *AUFillSection(void);
// Something keeps Aura's effects from showing at all: on top of the main page while it is so.
NSArray<SGModRow *> *AUWarningRows(void);
// What a page's row reads out beside it.
NSString *AUDepthSummary(void);
NSString *AUThemeSummary(void);
