// Original Aura contributions © 2026 fuckmmw. See /NOTICE for the GPL v3 §7(b) attribution term.
#import "SPCEsperanto.h"
#import "SpotCloud/Core/SPCLog.h"
#import "SpotCloud/Core/SPCProto.h"
#import <objc/message.h>

static NSString *const kLocalFiles = @"spotify.local_files_esperanto.proto.LocalFiles";
static __weak id gTransport;
static id gStrongTransport;

void SPCEsperantoSetCosmosTransport(id transport) {
    if (!transport || gStrongTransport) return;
    gStrongTransport = transport;
    gTransport = transport;
    SPCLog(@"esperanto", @"cosmos transport captured (%@)", NSStringFromClass([transport class]));
}

BOOL SPCEsperantoReady(void) { return gStrongTransport != nil; }

void SPCEsperantoCall(NSString *service, NSString *method, NSData *payload, NSTimeInterval timeout, void (^completion)(NSData *)) {
    id transport = gStrongTransport;
    SEL single = @selector(callSingle:method:payload:onResponse:);
    if (!transport || ![transport respondsToSelector:single]) {
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{ completion(nil); });
        return;
    }
    __block BOOL done = NO;
    NSLock *lock = [NSLock new];
    void (^finish)(NSData *) = ^(NSData *data) {
        [lock lock];
        BOOL first = !done;
        done = YES;
        [lock unlock];
        if (first) dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{ completion(data); });
    };
    void (^onResponse)(NSData *) = ^(NSData *data) { finish([data isKindOfClass:NSData.class] ? data : nil); };
    @try {
        ((id (*)(id, SEL, id, id, id, id))objc_msgSend)(transport, single, service, method, payload ?: [NSData data], onResponse);
    } @catch (NSException *e) {
        SPCLog(@"esperanto", @"%@/%@ threw %@", service, method, e.reason);
        finish(nil);
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(timeout * NSEC_PER_SEC)), dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{ finish(nil); });
}

void SPCLocalFilesEnableDocuments(void) {
    // DefaultSource { id = IOS_DOCUMENTS (6), enabled = true }
    NSMutableData *source = [NSMutableData data];
    SPCProtoAppendVarintField(source, 1, 6);
    SPCProtoAppendVarintField(source, 2, 1);
    SPCEsperantoCall(kLocalFiles, @"MutateDefaultSource", source, 10, ^(NSData *response) {
        SPCLog(@"localfiles", @"documents source: %@", response ? [response description] : @"no answer");
    });
}

static NSString *decodedPart(NSString *part) {
    return [[part stringByReplacingOccurrencesOfString:@"+" withString:@" "] stringByRemovingPercentEncoding] ?: part;
}

static void findOnce(NSString *title, NSString *artist, NSDate *deadline, NSInteger attempt, void (^completion)(NSString *)) {
    // GetTracksRequest { query = Query { text_filter = title } }
    NSMutableData *query = [NSMutableData data], *request = [NSMutableData data];
    SPCProtoAppendStringField(query, 1, title);
    SPCProtoAppendBytesField(request, 1, query);
    if (attempt % 4 == 0) SPCEsperantoCall(kLocalFiles, @"NotifyDefaultSources", [NSData data], 5, ^(NSData *r) {});
    SPCEsperantoCall(kLocalFiles, @"GetTracks", request, 8, ^(NSData *response) {
        for (NSString *uri in response ? SPCProtoStringsWithPrefix(response, @"spotify:local:") : @[]) {
            NSArray *parts = [[uri substringFromIndex:14] componentsSeparatedByString:@":"];
            if (parts.count >= 3 && [decodedPart(parts[2]) isEqualToString:title]) {
                completion(uri);
                return;
            }
        }
        if ([deadline timeIntervalSinceNow] <= 0) {
            SPCLog(@"localfiles", @"\"%@\" is not in Spotify's local files yet", title);
            completion(nil);
            return;
        }
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 700 * NSEC_PER_MSEC), dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
            findOnce(title, artist, deadline, attempt + 1, completion);
        });
    });
}

void SPCLocalFilesFindURI(NSString *title, NSString *artist, NSTimeInterval timeout, void (^completion)(NSString *)) {
    findOnce(title, artist, [NSDate dateWithTimeIntervalSinceNow:timeout], 0, completion);
}
