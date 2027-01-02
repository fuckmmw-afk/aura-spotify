// Original Aura contributions © 2026 fuckmmw. See /NOTICE for the GPL v3 §7(b) attribution term.
// The numbers of the live covers (Core/AUTune), a short page for each thing they make, under a live demo of it that stays
// on the screen. Each page is opened from where the thing itself is set. And the characters, the few numbers that make a
// scene calm or wild, set together.
#import <UIKit/UIKit.h>
#import "Aura/UI/AUSceneDemo.h"
#import "Settings/SGModPage.h"

NS_ASSUME_NONNULL_BEGIN

UIViewController *AUCameraPage(void);       // «Камера и глубина»
UIViewController *AUTiltPage(void);         // «Наклон телефона»
UIViewController *AUScenePage(void);        // «Сборка сцены»
UIViewController *AUFillPage(void);         // «Настройка Fill»
UIViewController *AULockFlightPage(void);   // «Облёт обложки», the lock screen's

// A page under a view that stays on the screen while its rows scroll, shrinking to `least`.
UIViewController *AUDemoPage(NSString *title, UIView *demo, CGFloat least, NSArray *sections);
// «Сила движения», the multiple over all of them.
SGModRow *AUStrengthRow(AUSceneDemo *_Nullable demo);
// The characters as cards, each with layers swinging as far as it makes them.
SGModRow *AUCharacterRow(AUSceneDemo *_Nullable demo);

NS_ASSUME_NONNULL_END
