// Original Aura contributions © 2026 fuckmmw. See /NOTICE for the GPL v3 §7(b) attribution term.
// «Тонкая настройка»: every number of the live covers (Core/AUTune) under a live demo that stays on the screen, a tab for
// each place they are seen. And the characters, the few numbers that make a scene calm or wild, set together.
#import <UIKit/UIKit.h>
#import "Aura/UI/AUSceneDemo.h"
#import "Settings/SGModPage.h"

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, AUTuneTab) { AUTuneTabMove, AUTuneTabLean, AUTuneTabFill, AUTuneTabLock, AUTuneTabScene };

UIViewController *AUTuningPage(void);
UIViewController *AUTuningPageAt(AUTuneTab tab);

// A number's row: its slider or its switch, which tells `demo` what it changes and has the real covers follow once the
// hand has stopped.
SGModRow *_Nullable AUTuneRow(NSString *name, AUSceneDemo *_Nullable demo);
// «Сила параллакса», the multiple over all of them.
SGModRow *AUStrengthRow(AUSceneDemo *_Nullable demo);
// The characters as cards, each with layers swinging as far as it makes them.
SGModRow *AUCharacterRow(AUSceneDemo *_Nullable demo);

NS_ASSUME_NONNULL_END
