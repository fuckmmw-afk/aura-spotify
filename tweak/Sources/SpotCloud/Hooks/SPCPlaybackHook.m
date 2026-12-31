// Original Aura contributions © 2026 fuckmmw. See /NOTICE for the GPL v3 §7(b) attribution term.
// Plays SoundCloud tracks through Spotify's own player, as local files.
//
// Every player command Swift code sends goes through Spotify's Esperanto transports (Cosmos and the C++
// bridge). A command whose payload names a SoundCloud track's spotify:local: URI is looked at here:
//   * Play / PreparePlay / SkipToTrack: when the track it starts on (PreparePlayOptions.skip_to, else the
//     only SC track) has no file yet, the command is held: the track is downloaded, Spotify's local files
//     are rescanned until it shows up, its real URI replaces SpotCloud's in the payload, then the command
//     goes on. Spotify gets a cancellable lifetime at once, as it would from the transport.
//   * Every other command and every ContextPlayer state update: the next SC tracks are prefetched.
// The local files switch and the Documents source are turned on once.
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/message.h>
#import <objc/runtime.h>
#import "SpotCloud/SpotCloud.h"
#import "SpotCloud/Core/SPCFeatures.h"
#import "SpotCloud/Core/SPCLog.h"
#import "SpotCloud/Core/SPCProto.h"
#import "SpotCloud/Core/SPCSwizzle.h"
#import "SpotCloud/Library/SPCEsperanto.h"
#import "SpotCloud/Library/SPCLibrary.h"
#import "SpotCloud/Media/SPCDownloader.h"
#import "SpotCloud/Media/SPCStream.h"


static NSString *const kLocalPrefix = @"spotify:local:";
static dispatch_queue_t gQueue;

#pragma mark - which SC tracks a payload names

static NSArray<SPCEntry *> *entriesIn(NSData *payload) {
    if (![payload isKindOfClass:NSData.class] || !payload.length) return @[];
    static NSData *needle;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ needle = [kLocalPrefix dataUsingEncoding:NSUTF8StringEncoding]; });
    if ([payload rangeOfData:needle options:0 range:NSMakeRange(0, payload.length)].location == NSNotFound) return @[];
    NSMutableArray *entries = [NSMutableArray array];
    for (NSString *uri in SPCProtoStringsWithPrefix(payload, kLocalPrefix)) {
        SPCEntry *e = [SPCLibrary.shared entryForURI:uri];
        if (e && ![entries containsObject:e]) [entries addObject:e];
    }
    return entries;
}

static NSData *fieldValue(NSData *message, uint32_t number) {
    for (SPCProtoField *f in SPCProtoParse(message ?: [NSData data]) ?: @[]) if (f.number == number && f.wireType == 2) return f.value;
    return nil;
}

static NSString *const kPlaylistPlay = @"spotify.playlist_esperanto.proto.PlaylistPlayService";
static NSString *const kContextPlayer = @"spotify.player.esperanto.proto.ContextPlayer";

// The track a play command starts on: ContextPlayer PlayRequest.prepare_play_request(1).options(2).skip_to(3),
// PreparePlayRequest.options(2).skip_to(3), or PlaylistPlayRequest.prepare_play_options(5).skip_to(3).
static SPCEntry *startTrack(NSString *service, NSString *method, NSData *payload, NSArray<SPCEntry *> *entries) {
    NSData *options = nil;
    if ([service isEqualToString:kPlaylistPlay]) options = fieldValue(payload, 5);
    else options = fieldValue([method isEqualToString:@"Play"] ? fieldValue(payload, 1) : payload, 2);
    NSData *skipTo = fieldValue(options, 3);
    if (skipTo) {
        NSArray *named = entriesIn(skipTo);
        if (named.count) return named.firstObject;
    }
    if ([method isEqualToString:@"SkipToTrack"]) return entries.firstObject;
    return entries.count == 1 ? entries.firstObject : nil;
}

#pragma mark - downloading and indexing

// Streams the track into its file (when needed) until it can play, and waits for Spotify's local files to
// list it; completion on gQueue.
static void ready(SPCEntry *entry, BOOL announce, void (^completion)(BOOL ok)) {
    BOOL had = [SPCLibrary.shared pathForEntry:entry] != nil;
    if (!had && announce) SPCToast([NSString stringWithFormat:@"SoundCloud: «%@» — запускаю…", entry.title]);
    [SPCLibrary.shared evictKeeping:[NSSet setWithObject:@(entry.trackID)]];
    [SPCStream.shared startEntry:entry playable:^(NSString *path, NSError *error) {
        if (!path) {
            if (announce) SPCToast([NSString stringWithFormat:@"SoundCloud: не удалось загрузить (%@)", error.localizedDescription]);
            dispatch_async(gQueue, ^{ completion(NO); });
            return;
        }
        if (had && entry.indexedURI) { dispatch_async(gQueue, ^{ completion(YES); }); return; }
        SPCLocalFilesFindURI(entry.title, entry.artist, 25, ^(NSString *uri) {
            if (uri) {
                if (![uri isEqualToString:entry.uri]) SPCLog(@"playback", @"Spotify indexed %@ as %@", entry.uri, uri);
                [SPCLibrary.shared entry:entry indexedAs:uri];
            }
            dispatch_async(gQueue, ^{ completion(uri != nil); });
        });
    }];
}

static NSData *withIndexedURIs(NSData *payload, NSArray<SPCEntry *> *entries) {
    NSData *out = payload;
    for (SPCEntry *e in entries) {
        if (!e.indexedURI || [e.indexedURI isEqualToString:e.uri]) continue;
        NSData *replaced = SPCProtoReplaceString(out, e.uri, e.indexedURI);
        if (replaced) out = replaced;
    }
    return out;
}

static NSMutableSet<NSNumber *> *gPrefetching;
static NSMutableSet<NSNumber *> *gHolding;

static void prefetch(NSArray<SPCEntry *> *entries, NSUInteger count) {
    if (!SPCFeatureEnabled(SPCFeaturePrefetch)) return;
    NSUInteger started = 0;
    for (SPCEntry *e in entries) {
        if (started >= count) break;
        if ([SPCLibrary.shared pathForEntry:e] && e.indexedURI) continue;
        started++;
        dispatch_async(gQueue, ^{
            if ([gPrefetching containsObject:@(e.trackID)]) return;
            [gPrefetching addObject:@(e.trackID)];
            SPCLog(@"prefetch", @"%lld \"%@\"", e.trackID, e.title);
            ready(e, NO, ^(BOOL ok) { [gPrefetching removeObject:@(e.trackID)]; });
        });
    }
}

#pragma mark - playing one SC track

static NSData *contextField(NSData *payload) { return fieldValue(payload, 2); }

static NSString *contextURI(NSData *payload) {
    NSData *uri = fieldValue(contextField(payload), 3);
    return uri ? [[NSString alloc] initWithData:uri encoding:NSUTF8StringEncoding] : nil;
}

// Search plays a tapped track as a context of its own URI. For spotify:track: the server resolves that
// context; for spotify:local: nothing does, and the player stays silent. So the track is played through
// ContextPlayer.Play with the page given (context spotify:local-files, one track, skip_to it).
static NSData *contextPlayerRequest(NSData *playlistPlay, NSString *uri) {
    NSMutableData *track = [NSMutableData data], *page = [NSMutableData data], *context = [NSMutableData data];
    SPCProtoAppendStringField(track, 1, uri);
    SPCProtoAppendBytesField(page, 1, track);
    SPCProtoAppendBytesField(context, 1, page);
    for (SPCProtoField *f in SPCProtoParse(contextField(playlistPlay) ?: [NSData data]) ?: @[]) {
        if (f.number == 2) [context appendData:f.raw];  // metadata (reporting.uri = spotify:search, ...)
    }
    SPCProtoAppendStringField(context, 3, @"spotify:local-files");
    NSMutableData *skip = [NSMutableData data], *options = [NSMutableData data];
    SPCProtoAppendStringField(skip, 4, uri);
    for (SPCProtoField *f in SPCProtoParse(fieldValue(playlistPlay, 5) ?: [NSData data]) ?: @[]) {
        if (f.number != 3) [options appendData:f.raw];
    }
    SPCProtoAppendBytesField(options, 3, skip);
    NSMutableData *prepare = [NSMutableData data], *request = [NSMutableData data];
    SPCProtoAppendBytesField(prepare, 1, context);
    SPCProtoAppendBytesField(prepare, 2, options);
    NSData *origin = fieldValue(playlistPlay, 6);
    if (origin) SPCProtoAppendBytesField(prepare, 3, origin);
    SPCProtoAppendBytesField(request, 1, prepare);
    NSData *playOptions = fieldValue(playlistPlay, 3), *logging = fieldValue(playlistPlay, 4);
    if (playOptions) SPCProtoAppendBytesField(request, 2, playOptions);
    if (logging) SPCProtoAppendBytesField(request, 4, logging);
    return request;
}

// PlaylistPlayRequest with its context switched to spotify:local-files (how Spotify plays its local files list).
static NSData *localFilesPlaylistPlay(NSData *payload, NSString *uri) {
    NSData *context = contextField(payload);
    NSMutableData *newContext = [NSMutableData data];
    for (SPCProtoField *f in SPCProtoParse(context ?: [NSData data]) ?: @[]) if (f.number != 3 && f.number != 1) [newContext appendData:f.raw];
    SPCProtoAppendStringField(newContext, 3, @"spotify:local-files");
    NSMutableData *out = [NSMutableData data];
    for (SPCProtoField *f in SPCProtoParse(payload) ?: @[]) {
        if (f.number == 2) SPCProtoAppendBytesField(out, 2, newContext);
        else [out appendData:f.raw];
    }
    return out;
}

static void answer(id onResponse, NSData *data) {
    if (!onResponse) return;
    dispatch_async(dispatch_get_main_queue(), ^{ ((void (^)(NSData *))onResponse)(data); });
}

static NSData *playlistPlayOK(void) {
    NSMutableData *status = [NSMutableData data], *response = [NSMutableData data];
    SPCProtoAppendVarintField(status, 1, 200);
    SPCProtoAppendBytesField(response, 1, status);
    return response;
}

typedef id (*CallBlock)(id, SEL, id, id, id, id);

static void playSingle(SPCEntry *entry, NSData *payload, CallBlock orig, id transport, SEL cmd, id service, id onResponse) {
    NSString *uri = entry.indexedURI ?: entry.uri;
    NSData *request = contextPlayerRequest(withIndexedURIs(payload, @[entry]), uri);
    SPCEsperantoCall(kContextPlayer, @"Play", request, 10, ^(NSData *response) {
        uint64_t error = 0;
        for (SPCProtoField *f in SPCProtoParse(response ?: [NSData data]) ?: @[]) {
            if (f.number == 1 && f.wireType == 0) {
                const uint8_t *b = f.raw.bytes;
                error = f.raw.length > 1 ? b[1] : 0;
            }
        }
        if (response && error == 0) {
            SPCLog(@"playback", @"playing %lld \"%@\" via ContextPlayer", entry.trackID, entry.title);
            [SPCLibrary.shared touch:entry];
            answer(onResponse, playlistPlayOK());
            return;
        }
        SPCLog(@"playback", @"ContextPlayer.Play %@ (error %llu); trying the local files list", response ? @"refused" : @"did not answer", error);
        NSData *fallback = localFilesPlaylistPlay(withIndexedURIs(payload, @[entry]), uri);
        dispatch_async(dispatch_get_main_queue(), ^{ orig(transport, cmd, service, @"Play", fallback, onResponse); });
    });
}

#pragma mark - from SoundCloud's own list (UI/SPCSearchPane.m)

static void finish(void (^completion)(NSString *), NSString *problem) {
    dispatch_async(dispatch_get_main_queue(), ^{ completion(problem); });
}

// ResponseWithReasons.error (1), 0 when it is not there.
static uint64_t errorIn(NSData *response) {
    for (SPCProtoField *f in SPCProtoParse(response ?: [NSData data]) ?: @[]) {
        if (f.number == 1 && f.wireType == 0 && f.raw.length > 1) return ((const uint8_t *)f.raw.bytes)[1];
    }
    return 0;
}

static void send(SPCTrack *track, NSString *method, NSData *(^request)(NSString *uri), void (^completion)(NSString *problem)) {
    if (!gQueue || !SPCFeatureEnabled(SPCFeaturePlayback)) return finish(completion, @"Воспроизведение SoundCloud выключено в настройках");
    if (!SPCEsperantoReady()) return finish(completion, @"Плеер Spotify ещё не готов. Включи любой трек и попробуй снова");
    SPCEntry *entry = [SPCLibrary.shared registerTrack:track];
    ready(entry, NO, ^(BOOL ok) {
        if (!ok) return finish(completion, [SPCLibrary.shared pathForEntry:entry] ? @"Трек скачан, но Spotify не увидел файл. Попробуй ещё раз" : @"Не удалось загрузить трек с SoundCloud");
        SPCEsperantoCall(kContextPlayer, method, request(entry.indexedURI ?: entry.uri), 10, ^(NSData *response) {
            uint64_t error = errorIn(response);
            SPCLog(@"playback", @"%@ of %lld \"%@\" from the list: %@, error %llu", method, entry.trackID, entry.title, response ? @"answered" : @"no answer", error);
            if (response && !error) [SPCLibrary.shared touch:entry];
            finish(completion, response && !error ? nil : @"Плеер Spotify не принял трек");
        });
    });
}

static NSData *contextTrack(NSString *uri) {
    NSMutableData *track = [NSMutableData data];
    SPCProtoAppendStringField(track, 1, uri);
    return track;
}

void SPCPlay(SPCTrack *track, void (^completion)(NSString *problem)) {
    static NSUInteger asked;
    NSUInteger turn = ++asked;   // the last track tapped is the one that plays
    if (!gQueue || !SPCFeatureEnabled(SPCFeaturePlayback) || !SPCEsperantoReady()) return send(track, @"Play", ^NSData *(NSString *uri) { return NSData.data; }, completion);
    SPCEntry *entry = [SPCLibrary.shared registerTrack:track];
    ready(entry, NO, ^(BOOL ok) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (turn != asked) return completion(nil);
            send(track, @"Play", ^NSData *(NSString *uri) {
                // A PlaylistPlayRequest with only what contextPlayerRequest reads: where it was asked from.
                NSMutableData *origin = [NSMutableData data], *asPlaylist = [NSMutableData data];
                SPCProtoAppendStringField(origin, 1, @"local-files");
                SPCProtoAppendStringField(origin, 3, @"spotify:local-files");
                SPCProtoAppendBytesField(asPlaylist, 6, origin);
                return contextPlayerRequest(asPlaylist, uri);
            }, completion);
        });
    });
}

void SPCQueue(SPCTrack *track, void (^completion)(NSString *problem)) {
    send(track, @"AddToQueue", ^NSData *(NSString *uri) {
        NSMutableData *request = [NSMutableData data];
        SPCProtoAppendBytesField(request, 1, contextTrack(uri));
        return request;
    }, completion);
}

#pragma mark - the transport hooks

static CallBlock gCosmosSingle, gCosmosStream, gBridgeSingle, gBridgeStream;

static BOOL holdsFor(NSString *method) {
    return [method isEqualToString:@"Play"] || [method isEqualToString:@"PreparePlay"] || [method isEqualToString:@"SkipToTrack"];
}

static id newLifetime(void (^cancel)(void)) {
    Class factory = objc_getClass("SPTEsperantoFactory");
    SEL make = @selector(createSPTEsperantoLifetimeWithCancelBlock:);
    if (![factory respondsToSelector:make]) return nil;
    return ((id (*)(id, SEL, id))objc_msgSend)(factory, make, cancel);
}

static id single(CallBlock orig, id self, SEL _cmd, id service, id method, id payload, id onResponse) {
    if (orig == gCosmosSingle) SPCEsperantoSetCosmosTransport(self);
    if (!SPCFeatureEnabled(SPCFeaturePlayback) || ![method isKindOfClass:NSString.class]) return orig(self, _cmd, service, method, payload, onResponse);
    __block NSArray<SPCEntry *> *entries = @[];
    SPCGuard(SPCFeaturePlayback, @"payload", ^{ entries = entriesIn(payload); });
    if (!entries.count) return orig(self, _cmd, service, method, payload, onResponse);

    BOOL playerTraffic = [service isKindOfClass:NSString.class] && ([service hasPrefix:@"spotify.player."] || [service isEqualToString:kPlaylistPlay]);
    SPCEntry *start = holdsFor(method) && playerTraffic ? startTrack(service, method, payload, entries) : nil;
    BOOL missing = start && !([SPCLibrary.shared pathForEntry:start] && start.indexedURI);
    NSData *rewritten = withIndexedURIs(payload, entries);

    // A search tap: PlaylistPlayService.Play on a context that is the SC track itself.
    SPCEntry *single = [service isEqual:kPlaylistPlay] && [method isEqualToString:@"Play"] ? [SPCLibrary.shared entryForURI:contextURI(payload) ?: @""] : nil;
    if (single) {
        @synchronized (gHolding) {
            if ([gHolding containsObject:@(single.trackID)]) {
                SPCLog(@"playback", @"second tap on %lld ignored while it loads", single.trackID);
                return newLifetime(^{});
            }
            [gHolding addObject:@(single.trackID)];
        }
        __block BOOL cancelled = NO;
        id lifetime = newLifetime(^{ cancelled = YES; });
        if (lifetime) {
            SPCLog(@"playback", @"search tap on %lld \"%@\"%@", single.trackID, single.title, missing ? @", downloading" : @"");
            ready(single, YES, ^(BOOL ok) {
                @synchronized (gHolding) { [gHolding removeObject:@(single.trackID)]; }
                if (cancelled || !ok) return;
                playSingle(single, payload, orig, self, _cmd, service, onResponse);
            });
            return lifetime;
        }
        @synchronized (gHolding) { [gHolding removeObject:@(single.trackID)]; }
    }

    if (!missing) {
        if (start) [SPCLibrary.shared touch:start];
        // Only what the user queues is fetched ahead; search results never are.
        if (playerTraffic && ([method isEqualToString:@"AddToQueue"] || [method isEqualToString:@"PlayAsNextInQueue"])) prefetch(entries, 3);
        return orig(self, _cmd, service, method, rewritten, onResponse);
    }
    __block BOOL cancelled = NO;
    id lifetime = newLifetime(^{ cancelled = YES; });
    if (!lifetime) {
        // No way to hand Spotify a pending call: let it fail now and have the file ready for the next tap.
        ready(start, YES, ^(BOOL ok) { if (ok) SPCToast(@"SoundCloud: готово, нажми ещё раз"); });
        return orig(self, _cmd, service, method, rewritten, onResponse);
    }
    SPCLog(@"playback", @"%@ %@ held for %lld \"%@\"", service, method, start.trackID, start.title);
    ready(start, YES, ^(BOOL ok) {
        if (cancelled) return;
        NSData *now = withIndexedURIs(payload, entries);
        dispatch_async(dispatch_get_main_queue(), ^{
            SPCLog(@"playback", @"%@ released (%@)", method, ok ? @"ready" : @"download failed");
            orig(self, _cmd, service, method, now, onResponse);
        });
    });
    return lifetime;
}

// Streams are only watched to learn the Cosmos transport.
static id stream(CallBlock orig, id self, SEL _cmd, id service, id method, id payload, id onResponse) {
    if (orig == gCosmosStream) SPCEsperantoSetCosmosTransport(self);
    return orig(self, _cmd, service, method, payload, onResponse);
}

static id cosmosSingle(id self, SEL _cmd, id s, id m, id p, id r) { return single(gCosmosSingle, self, _cmd, s, m, p, r); }
static id bridgeSingle(id self, SEL _cmd, id s, id m, id p, id r) { return single(gBridgeSingle, self, _cmd, s, m, p, r); }
static id cosmosStream(id self, SEL _cmd, id s, id m, id p, id r) { return stream(gCosmosStream, self, _cmd, s, m, p, r); }
static id bridgeStream(id self, SEL _cmd, id s, id m, id p, id r) { return stream(gBridgeStream, self, _cmd, s, m, p, r); }

#pragma mark - local files switch

typedef id (*Obj0)(id, SEL);
static Obj0 gProvideModel;
static BOOL gEnableTried;

static id provideModel(id self, SEL _cmd) {
    id model = gProvideModel(self, _cmd);
    SPCGuard(SPCFeaturePlayback, @"local files switch", ^{
        if (gEnableTried || ![model respondsToSelector:@selector(enabled)] || ![model respondsToSelector:NSSelectorFromString(@"enable:")]) return;
        gEnableTried = YES;
        BOOL enabled = ((BOOL (*)(id, SEL))objc_msgSend)(model, @selector(enabled));
        if (enabled) return;
        SPCLog(@"localfiles", @"turning Spotify's local files on");
        dispatch_async(dispatch_get_main_queue(), ^{
            ((void (*)(id, SEL, id))objc_msgSend)(model, NSSelectorFromString(@"enable:"), ^{
                SPCLog(@"localfiles", @"local files switch answered");
            });
        });
    });
    return model;
}

void SPCPlaybackHookStart(void) {
    gQueue = dispatch_queue_create("spotcloud.playback", DISPATCH_QUEUE_SERIAL);
    gPrefetching = [NSMutableSet set];
    gHolding = [NSMutableSet set];
    SPCStreamGuardStart();
    Class cosmos = objc_getClass("SPTEsperantoCosmosTransport"), bridge = objc_getClass("SPTEsperantoTransportBridgeImpl");
    SEL s = @selector(callSingle:method:payload:onResponse:), st = @selector(callStream:method:payload:onResponse:);
    gCosmosSingle = (CallBlock)SPCSwizzle(cosmos, s, (IMP)cosmosSingle);
    gCosmosStream = (CallBlock)SPCSwizzle(cosmos, st, (IMP)cosmosStream);
    gBridgeSingle = (CallBlock)SPCSwizzle(bridge, s, (IMP)bridgeSingle);
    gBridgeStream = (CallBlock)SPCSwizzle(bridge, st, (IMP)bridgeStream);
    gProvideModel = (Obj0)SPCSwizzle(objc_getClass("LocalFiles_CoreImpl.LocalFilesAPIService"), @selector(provideLocalFilesSettingsModel), (IMP)provideModel);
    SPCLog(@"playback", @"transports: cosmos %d/%d bridge %d/%d, local files switch %d", gCosmosSingle != NULL, gCosmosStream != NULL,
          gBridgeSingle != NULL, gBridgeStream != NULL, gProvideModel != NULL);
    // Once the transport is known: Documents as a local files source.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 12 * NSEC_PER_SEC), gQueue, ^{
        if (SPCEsperantoReady()) SPCLocalFilesEnableDocuments();
        else SPCLog(@"localfiles", @"no Cosmos transport seen yet");
    });
}
