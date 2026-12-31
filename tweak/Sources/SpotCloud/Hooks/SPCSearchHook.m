// Original Aura contributions © 2026 fuckmmw. See /NOTICE for the GPL v3 §7(b) attribution term.
// SoundCloud's tracks among Spotify's own search results, for those who switch it on ("spotcloud.feature.search").
//
// Spotify 9.1.90 fetches search through Connectivity_HttpClientKit.HttpClientURLSession (an NSURLSession delegate) from
// spclient's /searchview/: .../search for the results, .../autocomplete for what shows while typing. When a response
// starts, SoundCloud is searched for the same query; the body is held back, SoundCloud's playable tracks, duplicates
// merged, are added to its list of entities, and the body is handed on. The list is found by what is in it rather than
// by its number: the top-level field whose messages name a spotify: URI first, a track's (with the track's own message
// in field 5) where there is one, since the two responses number theirs differently. Each track's URI is the
// spotify:local: URI its saved file will have, so a tap and the queue treat it like any local file (SPCPlaybackHook).
#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import "SpotCloud/Core/SPCFeatures.h"
#import "SpotCloud/Core/SPCLog.h"
#import "SpotCloud/Core/SPCProto.h"
#import "SpotCloud/Core/SPCSwizzle.h"
#import "SpotCloud/Library/SPCLibrary.h"
#import "SpotCloud/SoundCloud/SPCClient.h"
#import "SpotCloud/SoundCloud/SPCDedup.h"
#import "SpotCloud/SoundCloud/SPCFilter.h"

NSString *const SPCSearchCountKey = @"spotcloud.search.count";
NSString *const SPCSuggestionsKey = @"spotcloud.search.suggestions";

#pragma mark - SoundCloud results, cached per query

@interface SPCSearchJob : NSObject
@property (nonatomic, copy) NSString *query;
@property (nonatomic, copy) NSString *pageToken;
@property (nonatomic, strong) NSMutableData *body;
@property (nonatomic, strong) NSDate *started;
@property (nonatomic) BOOL suggestions;   // what shows while typing: held for less
@end
@implementation SPCSearchJob
@end

static dispatch_queue_t gQueue;
static NSMutableDictionary<NSString *, NSArray<SPCTrack *> *> *gResults;      // query -> tracks
static NSMutableDictionary<NSString *, NSDate *> *gResultTimes;
static NSMutableDictionary<NSString *, NSMutableArray *> *gPending;           // query -> waiters
static NSMutableDictionary<NSString *, NSNumber *> *gFilteredInjected;        // query -> a filtered page got SC

static NSUInteger resultCount(void) {
    NSInteger n = [NSUserDefaults.standardUserDefaults integerForKey:SPCSearchCountKey];
    return n > 0 ? (NSUInteger)MIN(n, 20) : 6;
}

// Completion on gQueue.
static void soundCloudResults(NSString *query, void (^completion)(NSArray<SPCTrack *> *)) {
    dispatch_async(gQueue, ^{
        NSArray *cached = gResults[query];
        if (cached && [gResultTimes[query] timeIntervalSinceNow] > -600) { completion(cached); return; }
        NSMutableArray *waiters = gPending[query];
        if (waiters) { [waiters addObject:completion]; return; }
        gPending[query] = [NSMutableArray arrayWithObject:completion];
        [SPCClient.shared searchTracks:query limit:40 completion:^(NSArray<SPCTrack *> *tracks, NSError *error) {
            NSMutableArray *playable = [NSMutableArray array];
            for (SPCTrack *t in tracks) if (SPCTrackIsPlayable(t)) [playable addObject:t];
            NSArray *kept = SPCDeduplicate(playable);
            if (kept.count > resultCount()) kept = [kept subarrayWithRange:NSMakeRange(0, resultCount())];
            if (error) SPCLog(@"search", @"SoundCloud search \"%@\" failed: %@", query, error.localizedDescription);
            else SPCLog(@"search", @"\"%@\": %lu from SoundCloud, %lu playable, %lu after merging duplicates", query,
                       (unsigned long)tracks.count, (unsigned long)playable.count, (unsigned long)kept.count);
            dispatch_async(gQueue, ^{
                if (!error) {
                    gResults[query] = kept;
                    gResultTimes[query] = [NSDate date];
                }
                NSArray *all = gPending[query];
                [gPending removeObjectForKey:query];
                for (void (^waiter)(NSArray *) in all) waiter(kept ?: @[]);
            });
        }];
    });
}

#pragma mark - the response

static BOOL hasTrackFields(SPCProtoField *entity) {
    for (SPCProtoField *f in SPCProtoParse(entity.value) ?: @[]) if (f.number == 5 && f.wireType == 2) return YES;
    return NO;
}

// Whether a message is one of the entities: its first field is a URI. `track` says whether it is a track's.
static BOOL isEntity(SPCProtoField *f, BOOL *track) {
    if (f.wireType != 2) return NO;
    SPCProtoField *first = SPCProtoParse(f.value).firstObject;
    if (first.number != 1 || first.wireType != 2) return NO;
    NSString *uri = [[NSString alloc] initWithData:first.value encoding:NSUTF8StringEncoding];
    if (![uri hasPrefix:@"spotify:"]) return NO;
    *track = [uri hasPrefix:@"spotify:track:"] && hasTrackFields(f);
    return YES;
}

// One search entity for an SC track, shaped like `template` (one of Spotify's own track entities).
static NSData *entityFor(SPCTrack *track, SPCEntry *entry, SPCProtoField *template) {
    NSMutableData *details = [NSMutableData data];
    NSData *templateDetails = nil;
    for (SPCProtoField *f in SPCProtoParse(template.value) ?: @[]) if (f.number == 5) templateDetails = f.value;
    BOOL wroteAlbum = NO;
    for (SPCProtoField *f in SPCProtoParse(templateDetails ?: [NSData data]) ?: @[]) {
        switch (f.number) {
            case 1: break;  // explicit
            case 3: case 4: case 18: {
                if (f.number == 3 && !wroteAlbum) {
                    NSMutableData *album = [NSMutableData data];
                    SPCProtoAppendStringField(album, 1, @"");
                    SPCProtoAppendStringField(album, 2, SPCAlbumName);
                    SPCProtoAppendBytesField(details, 3, album);
                    NSMutableData *artist = [NSMutableData data];
                    SPCProtoAppendStringField(artist, 1, @"");
                    SPCProtoAppendStringField(artist, 2, entry.artist);
                    SPCProtoAppendBytesField(details, 4, artist);
                    wroteAlbum = YES;
                }
                break;
            }
            default: [details appendData:f.raw];
        }
    }
    if (!wroteAlbum) {
        NSMutableData *album = [NSMutableData data], *artist = [NSMutableData data];
        SPCProtoAppendStringField(album, 1, @"");
        SPCProtoAppendStringField(album, 2, SPCAlbumName);
        SPCProtoAppendBytesField(details, 3, album);
        SPCProtoAppendStringField(artist, 1, @"");
        SPCProtoAppendStringField(artist, 2, entry.artist);
        SPCProtoAppendBytesField(details, 4, artist);
    }
    NSMutableData *duration = [NSMutableData data];
    SPCProtoAppendVarintField(duration, 1, (uint64_t)MAX(entry.seconds, 1));
    SPCProtoAppendBytesField(details, 18, duration);

    NSMutableData *entity = [NSMutableData data];
    SPCProtoAppendStringField(entity, 1, entry.indexedURI ?: entry.uri);
    SPCProtoAppendStringField(entity, 2, entry.title);
    SPCProtoAppendStringField(entity, 3, track.artworkURL ?: @"");
    SPCProtoAppendBytesField(entity, 5, details);
    return entity;
}

static NSData *inject(NSData *body, NSArray<SPCTrack *> *tracks, SPCSearchJob *job) {
    NSArray<SPCProtoField *> *fields = SPCProtoParse(body);
    if (!fields || !tracks.count) return nil;
    SPCProtoField *template = nil;
    NSUInteger entities = 0;
    uint32_t list = 0;
    for (SPCProtoField *f in fields) {
        BOOL track = NO;
        if ((list && f.number != list) || !isEntity(f, &track)) continue;
        list = f.number;
        entities++;
        if (!template && track) template = f;
    }
    // Only views that list tracks: the main results, the first page of the Tracks filter, the suggestions.
    if (!list || (!template && !job.suggestions)) return nil;
    if (job.suggestions) {
    } else if (job.pageToken.length) {
        if ([gFilteredInjected[job.query] boolValue]) return nil;
        gFilteredInjected[job.query] = @YES;
    } else {
        [gFilteredInjected removeObjectForKey:job.query];
    }
    NSMutableArray<NSData *> *added = [NSMutableArray array];
    for (SPCTrack *track in tracks) {
        SPCEntry *entry = [SPCLibrary.shared registerTrack:track];
        [added addObject:entityFor(track, entry, template)];
    }
    NSUInteger insertAfter = MIN((NSUInteger)2, entities), seen = 0;
    BOOL inserted = NO;
    NSMutableData *out = [NSMutableData dataWithCapacity:body.length + 4096];
    for (SPCProtoField *f in fields) {
        if (!inserted && f.number == list && seen == insertAfter) {
            for (NSData *e in added) SPCProtoAppendBytesField(out, list, e);
            inserted = YES;
        }
        if (f.number == list) seen++;
        [out appendData:f.raw];
    }
    if (!inserted) {
        // No entity after the insertion point: at the end, where a repeated field still continues its list.
        for (NSData *e in added) SPCProtoAppendBytesField(out, list, e);
    }
    return out;
}

#pragma mark - the delegate hooks

typedef void (*DidReceiveResponse)(id, SEL, NSURLSession *, NSURLSessionDataTask *, NSURLResponse *, id);
typedef void (*DidReceiveData)(id, SEL, NSURLSession *, NSURLSessionDataTask *, NSData *);
typedef void (*DidComplete)(id, SEL, NSURLSession *, NSURLSessionTask *, NSError *);
static DidReceiveResponse gOrigResponse;
static DidReceiveData gOrigData;
static DidComplete gOrigComplete;
static const void *kJobKey = &kJobKey;

static SPCSearchJob *jobFor(NSURLSessionTask *task) { return objc_getAssociatedObject(task, kJobKey); }

static void searchDidReceiveResponse(id self, SEL _cmd, NSURLSession *session, NSURLSessionDataTask *task, NSURLResponse *response, id handler) {
    SPCGuard(SPCFeatureSearch, @"response", ^{
        NSURL *url = task.currentRequest.URL;
        NSHTTPURLResponse *http = [response isKindOfClass:NSHTTPURLResponse.class] ? (NSHTTPURLResponse *)response : nil;
        if (![url.path containsString:@"/searchview/"] || http.statusCode != 200 || !SPCFeatureEnabled(SPCFeatureSearch)) return;
        static NSMutableSet *seenPaths;
        @synchronized (SPCSearchJob.class) {
            if (!seenPaths) seenPaths = [NSMutableSet set];
            if (![seenPaths containsObject:url.path]) SPCLog(@"search", @"Spotify searches through %@", url.path);
            [seenPaths addObject:url.path];
        }
        NSString *kind = url.path.lastPathComponent.lowercaseString;
        BOOL suggestions = [kind containsString:@"autocomplete"] || [kind containsString:@"suggest"];
        if (!suggestions && ![kind isEqualToString:@"search"]) return;
        id mixed = [NSUserDefaults.standardUserDefaults objectForKey:SPCSuggestionsKey];
        if (suggestions && mixed && ![mixed boolValue]) return;
        NSURLComponents *components = [NSURLComponents componentsWithURL:url resolvingAgainstBaseURL:NO];
        NSString *query = nil, *pageToken = nil;
        for (NSURLQueryItem *q in components.queryItems) {
            if ([q.name isEqualToString:@"query"]) query = q.value;
            if ([q.name isEqualToString:@"page_token"]) pageToken = q.value;
        }
        query = [query stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
        if (query.length < 2) return;
        SPCSearchJob *job = [SPCSearchJob new];
        job.query = query;
        job.pageToken = pageToken;
        job.suggestions = suggestions;
        job.body = [NSMutableData data];
        job.started = [NSDate date];
        objc_setAssociatedObject(task, kJobKey, job, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        soundCloudResults(query, ^(NSArray *tracks) {});  // start now; the body is held until it is done
    });
    gOrigResponse(self, _cmd, session, task, response, handler);
}

static void searchDidReceiveData(id self, SEL _cmd, NSURLSession *session, NSURLSessionDataTask *task, NSData *data) {
    SPCSearchJob *job = jobFor(task);
    if (job) {
        [job.body appendData:data];
        return;
    }
    gOrigData(self, _cmd, session, task, data);
}

static void searchDidComplete(id self, SEL _cmd, NSURLSession *session, NSURLSessionTask *task, NSError *error) {
    SPCSearchJob *job = jobFor(task);
    if (!job) {
        gOrigComplete(self, _cmd, session, task, error);
        return;
    }
    objc_setAssociatedObject(task, kJobKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    NSData *original = [job.body copy];
    NSOperationQueue *delegateQueue = session.delegateQueue;
    void (^deliver)(NSData *) = ^(NSData *body) {
        void (^hand)(void) = ^{
            if (body.length) gOrigData(self, _cmd, session, (NSURLSessionDataTask *)task, body);
            gOrigComplete(self, _cmd, session, task, error);
        };
        if (delegateQueue) [delegateQueue addOperationWithBlock:hand];
        else hand();
    };
    if (error || !original.length) {
        deliver(original);
        return;
    }
    // SoundCloud is waited for 2.5 s after the response began at most, 1 s while typing.
    __block BOOL delivered = NO;
    NSLock *lock = [NSLock new];
    void (^once)(NSData *) = ^(NSData *body) {
        [lock lock];
        BOOL first = !delivered;
        delivered = YES;
        [lock unlock];
        if (first) deliver(body);
    };
    double wait = MAX(0.2, (job.suggestions ? 1.0 : 2.5) + [job.started timeIntervalSinceNow]);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(wait * NSEC_PER_SEC)), gQueue, ^{
        if (!delivered) SPCLog(@"search", @"\"%@\": SoundCloud too slow, Spotify's results shown alone", job.query);
        once(original);
    });
    soundCloudResults(job.query, ^(NSArray<SPCTrack *> *tracks) {
        __block NSData *patched = nil;
        SPCGuard(SPCFeatureSearch, @"inject", ^{ patched = inject(original, tracks, job); });
        if (patched) {
            SPCLog(@"search", @"\"%@\"%@: %lu SC tracks added", job.query, job.suggestions ? @" (while typing)" : job.pageToken.length ? @" (filtered page)" : @"", (unsigned long)tracks.count);
        }
        once(patched ?: original);
    });
}

void SPCSearchHookStart(void) {
    gQueue = dispatch_queue_create("spotcloud.search", DISPATCH_QUEUE_SERIAL);
    gResults = [NSMutableDictionary dictionary];
    gResultTimes = [NSMutableDictionary dictionary];
    gPending = [NSMutableDictionary dictionary];
    gFilteredInjected = [NSMutableDictionary dictionary];
    Class cls = objc_getClass("Connectivity_HttpClientKit.HttpClientURLSession");
    if (!cls) {
        SPCLog(@"search", @"HttpClientURLSession is not in this build; search stays Spotify-only");
        return;
    }
    SEL selectors[] = {@selector(URLSession:dataTask:didReceiveResponse:completionHandler:), @selector(URLSession:dataTask:didReceiveData:),
                       @selector(URLSession:task:didCompleteWithError:)};
    for (int i = 0; i < 3; i++) {
        if (!class_getInstanceMethod(cls, selectors[i])) {
            SPCLog(@"search", @"HttpClientURLSession lacks %@; search stays Spotify-only", NSStringFromSelector(selectors[i]));
            return;
        }
    }
    gOrigResponse = (DidReceiveResponse)SPCSwizzle(cls, @selector(URLSession:dataTask:didReceiveResponse:completionHandler:), (IMP)searchDidReceiveResponse);
    gOrigData = (DidReceiveData)SPCSwizzle(cls, @selector(URLSession:dataTask:didReceiveData:), (IMP)searchDidReceiveData);
    gOrigComplete = (DidComplete)SPCSwizzle(cls, @selector(URLSession:task:didCompleteWithError:), (IMP)searchDidComplete);
    if (!gOrigResponse || !gOrigData || !gOrigComplete) {
        SPCLog(@"search", @"could not hook HttpClientURLSession (%d %d %d)", gOrigResponse != NULL, gOrigData != NULL, gOrigComplete != NULL);
        return;
    }
    // A client_id ready before the first search, whichever of the two it is.
    if (![NSUserDefaults.standardUserDefaults stringForKey:SPCClientIDKey].length) {
        [SPCClient.shared refreshClientID:^(NSString *clientID, NSError *error) {}];
    }
    SPCLog(@"search", @"results %@", SPCFeatureEnabled(SPCFeatureSearch) ? @"get SoundCloud tracks" : @"stay Spotify's own");
}
