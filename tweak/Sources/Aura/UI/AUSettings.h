// Original Aura contributions © 2026 fuckmmw. See /NOTICE for the GPL v3 §7(b) attribution term.
// The settings pages of Aura's own features (App/ModSettings.x lists them). Each choice has one place: how a cover moves
// is on «Живые обложки» and its numbers on «Тонкая настройка» (AUTuningPage.h), Fill is one of the player's backgrounds,
// and all of the lock screen is on one page.
#import <UIKit/UIKit.h>

@class SGModRow, SGModSection;

UIViewController *AUDepthPage(void);         // «Живые обложки»
UIViewController *AUThemePage(void);         // «Цвет под трек»
UIViewController *AULockScreenPage(void);    // «Обложка и текст»: the lock screen's ground, lyrics and card
UIViewController *AUModelsPage(void);        // «Модели и кеш»
UIViewController *AUDiagnosticsPage(void);   // «Нагрузка и диагностика»

// What goes under the player's background while it is Fill.
SGModSection *AUFillSection(void);
// Something keeps Aura's effects from showing at all: on top of the main page while it is so.
NSArray<SGModRow *> *AUWarningRows(void);
// What the two pages with a value read out in the menu.
NSString *AUThemeSummary(void);
NSString *AULockSummary(void);
