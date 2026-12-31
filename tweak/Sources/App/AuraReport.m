// Original Aura contributions © 2026 fuckmmw. See /NOTICE for the GPL v3 §7(b) attribution term.
// Reports for the developer, sent straight to the server: a tap with three fingers anywhere in Spotify, or the row
// on the Mod page. A report is the screen as it is (a picture and its view tree), the diagnostics text, this launch's
// log and the two launches before it, and the settings. The server (fuckmmw.space/aura/api/report, aura-logs.service)
// answers with a short id, which is shown, so the report can be named in a message.
#import <UIKit/UIKit.h>
#import <sys/utsname.h>
#import "Core/SGCore.h"
#import "Diagnostics/Diagnostics.h"
#import "Settings/SGPageStyle.h"
#import "AuraReport.h"

static NSString *const kReportURL = @"https://fuckmmw.space/aura/api/report";
static NSString *const kReportKey = @"aura-diag-7f3c9e";

NSURL *SGWriteDiagnosticsFile(void);   // App/About/Backup.m

static NSString *readFile(NSString *path, NSUInteger keepBytes) {
    NSData *data = [NSData dataWithContentsOfFile:path];
    if (!data.length) return nil;
    if (data.length > keepBytes) data = [data subdataWithRange:NSMakeRange(data.length - keepBytes, keepBytes)];
    return [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding]
        ?: [[NSString alloc] initWithData:data encoding:NSISOLatin1StringEncoding];
}

static UIWindow *keyWindow(void) {
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class]) continue;
        for (UIWindow *window in ((UIWindowScene *)scene).windows) if (window.isKeyWindow) return window;
    }
    return nil;
}

static NSData *screenPicture(void) {
    UIWindow *window = keyWindow();
    if (!window) return nil;
    UIGraphicsImageRendererFormat *format = [UIGraphicsImageRendererFormat preferredFormat];
    format.scale = MIN(2, window.screen.scale);
    UIImage *image = [[[UIGraphicsImageRenderer alloc] initWithBounds:window.bounds format:format]
        imageWithActions:^(UIGraphicsImageRendererContext *context) {
            [window drawViewHierarchyInRect:window.bounds afterScreenUpdates:NO];
        }];
    return UIImageJPEGRepresentation(image, 0.6);
}

static void appendPart(NSMutableData *body, NSString *boundary, NSString *name, NSString *file, NSString *type, NSData *data) {
    [body appendData:[[NSString stringWithFormat:@"--%@\r\n", boundary] dataUsingEncoding:NSUTF8StringEncoding]];
    if (file) {
        [body appendData:[[NSString stringWithFormat:@"Content-Disposition: form-data; name=\"%@\"; filename=\"%@\"\r\nContent-Type: %@\r\n\r\n",
                           name, file, type] dataUsingEncoding:NSUTF8StringEncoding]];
    } else {
        [body appendData:[[NSString stringWithFormat:@"Content-Disposition: form-data; name=\"%@\"\r\n\r\n", name] dataUsingEncoding:NSUTF8StringEncoding]];
    }
    [body appendData:data];
    [body appendData:[@"\r\n" dataUsingEncoding:NSUTF8StringEncoding]];
}

static void tell(NSString *title, NSString *message) {
    UIViewController *top = SGTopController();
    if (!top) return;
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:nil]];
    [top presentViewController:alert animated:YES completion:nil];
}

void SGAuraSendReport(NSString *reason) {
    static BOOL sending;
    if (sending) return;
    sending = YES;
    SGLog(@"report: sending (%@)", reason);
    // What is on screen is read now, on main, before anything else is drawn over it.
    NSData *picture = screenPicture();
    NSString *tree = SGScreenTree();
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        struct utsname machine;
        uname(&machine);
        NSMutableString *text = [NSMutableString string];
        [text appendFormat:@"Aura %s, Spotify %@, iOS %@, %s, reason: %@\n\n", SG_VERSION,
            [NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"] ?: @"?",
            UIDevice.currentDevice.systemVersion, machine.machine, reason];
        NSURL *diagnostics = SGWriteDiagnosticsFile();
        NSString *diag = diagnostics ? [NSString stringWithContentsOfURL:diagnostics encoding:NSUTF8StringEncoding error:nil] : nil;
        if (diag) [text appendFormat:@"%@\n\n", diag];
        NSArray<NSString *> *logs = SGLogFiles();
        NSString *names[] = {@"this launch", @"the launch before", @"two launches before"};
        for (NSUInteger i = 0; i < logs.count; i++) {
            NSString *log = readFile(logs[i], i == 0 ? 3 * 1024 * 1024 : 1024 * 1024);
            [text appendFormat:@"\n\n== log file, %@\n%@", names[i], log ?: @"(none)"];
        }

        NSString *boundary = [NSString stringWithFormat:@"aura-%@", NSUUID.UUID.UUIDString];
        NSMutableData *body = [NSMutableData data];
        appendPart(body, boundary, @"version", nil, nil, [@(SG_VERSION) dataUsingEncoding:NSUTF8StringEncoding]);
        appendPart(body, boundary, @"reason", nil, nil, [reason dataUsingEncoding:NSUTF8StringEncoding]);
        appendPart(body, boundary, @"report", @"report.txt", @"text/plain", [text dataUsingEncoding:NSUTF8StringEncoding]);
        appendPart(body, boundary, @"tree", @"tree.txt", @"text/plain", [tree ?: @"" dataUsingEncoding:NSUTF8StringEncoding]);
        if (picture) appendPart(body, boundary, @"screen", @"screen.jpg", @"image/jpeg", picture);
        [body appendData:[[NSString stringWithFormat:@"--%@--\r\n", boundary] dataUsingEncoding:NSUTF8StringEncoding]];

        NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:kReportURL]];
        request.HTTPMethod = @"POST";
        request.timeoutInterval = 60;
        [request setValue:kReportKey forHTTPHeaderField:@"X-Aura-Key"];
        [request setValue:[NSString stringWithFormat:@"multipart/form-data; boundary=%@", boundary] forHTTPHeaderField:@"Content-Type"];
        [[NSURLSession.sharedSession uploadTaskWithRequest:request fromData:body completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
            NSInteger status = [response isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)response).statusCode : 0;
            NSDictionary *answer = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
            NSString *rid = [answer isKindOfClass:NSDictionary.class] ? answer[@"id"] : nil;
            dispatch_async(dispatch_get_main_queue(), ^{
                sending = NO;
                if (rid) {
                    SGLog(@"report: sent as %@", rid);
                    tell(@"Отчёт отправлен", [NSString stringWithFormat:@"Номер отчёта: %@. Журнал, снимок и дерево экрана уже на сервере.", rid]);
                } else {
                    SGLog(@"report: failed, status %ld, %@", (long)status, error.localizedDescription);
                    tell(@"Отчёт не отправлен", error.localizedDescription ?: [NSString stringWithFormat:@"Сервер ответил %ld.", (long)status]);
                }
            });
        }] resume];
    });
}

// The three-finger tap, on every window that becomes key. It takes no touches from anything else: it only fires
// on three fingers at once, which Spotify uses for nothing.
@interface SGAuraReportTap : UITapGestureRecognizer
@end
@implementation SGAuraReportTap
- (void)fire {
    if (!SGEnabled(SGKeyReportGesture)) return;
    UIImpactFeedbackGenerator *haptic = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium];
    [haptic impactOccurred];
    SGAuraSendReport(@"three-finger tap");
}
@end

static void installTap(UIWindow *window) {
    if (!window || [NSStringFromClass(window.class) containsString:@"Keyboard"]) return;
    for (UIGestureRecognizer *g in window.gestureRecognizers) if ([g isKindOfClass:SGAuraReportTap.class]) return;
    SGAuraReportTap *tap = [[SGAuraReportTap alloc] init];
    [tap addTarget:tap action:@selector(fire)];
    tap.numberOfTouchesRequired = 3;
    tap.cancelsTouchesInView = NO;
    tap.delaysTouchesEnded = NO;
    [window addGestureRecognizer:tap];
}

__attribute__((constructor)) static void SGAuraReportStart(void) {
    [NSNotificationCenter.defaultCenter addObserverForName:UIWindowDidBecomeKeyNotification object:nil queue:NSOperationQueue.mainQueue
                                                usingBlock:^(NSNotification *note) { installTap(note.object); }];
    [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidFinishLaunchingNotification object:nil queue:NSOperationQueue.mainQueue
                                                usingBlock:^(NSNotification *note) {
        NSDictionary *info = NSBundle.mainBundle.infoDictionary;
        struct utsname machine;
        uname(&machine);
        SGLog(@"launch: Aura %s, Spotify %@, iOS %@, %s, redesign %d, UIDesignRequiresCompatibility %@",
              SG_VERSION, info[@"CFBundleShortVersionString"], UIDevice.currentDevice.systemVersion, machine.machine,
              SGRedesignedUIStored(), info[@"UIDesignRequiresCompatibility"]);
    }];
}
