#import "AUSharp.h"
#import "Aura/Core/AUCore.h"
#import "Aura/Core/AULite.h"
#import "Aura/Features/AUImage.h"
#import "Aura/Features/AUPipeline.h"
#import <UIKit/UIKit.h>
#import <zlib.h>

NSNotificationName const AUSharpDidChangeNotification = @"AUSharpDidChangeNotification";

BOOL AUSharpOn(void) {
    return AUEnabled(AUKeyDepth) && AUEnabled(AUKeySharp) && !AUThrottled();
}

// The server: AURA_MODELS_URL is ".../aura/models"; the scenes live beside the models, at ".../aura/sharp".
static NSString *serverBase(void) {
    static NSString *base;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSString *models = @AURA_MODELS_URL;
        while ([models hasSuffix:@"/"]) models = [models substringToIndex:models.length - 1];
        NSRange slash = [models rangeOfString:@"/" options:NSBackwardsSearch];
        base = models.length > 8 && slash.location != NSNotFound && slash.location > 8
                   ? [[models substringToIndex:slash.location] stringByAppendingString:@"/sharp"] : @"";
    });
    return base;
}

static NSString *cacheDir(void) {
    NSString *caches = NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES).firstObject;
    NSString *dir = [caches stringByAppendingPathComponent:@"Aura/Sharp"];
    [NSFileManager.defaultManager createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
    return dir;
}

static NSString *fileOf(NSString *key) {
    return [cacheDir() stringByAppendingPathComponent:[key stringByAppendingPathExtension:@"gsz"]];
}

static double densityWanted(void) {
    return MAX(0.1, MIN(1.0, AUNumber(AUKeySharpDensity, 1.0)));
}

#pragma mark - the scene

// What the shader reads for one Gaussian (AUSharpRenderer's `G`): 48 bytes.
typedef struct {
    float p[4];        // x y z, opacity
    float ca[4];       // covariance xx xy xz yy
    float cb[2];       // yz zz
    __fp16 color[4];   // linear RGB, 0
} AUGaussian;

_Static_assert(sizeof(AUGaussian) == 48, "AUGaussian is the shader's G");

typedef struct {
    char magic[4];
    uint32_t count, width, height;
    float focal, zNear, zFocus, scaleLo, scaleHi;
    uint32_t rawBytes, flags, reserved;
} AUGszHeader;

_Static_assert(sizeof(AUGszHeader) == 48, "pack.py's header");

@interface AUSharpScene ()
@property (nonatomic, copy) NSString *key;
@property (nonatomic) NSUInteger total, count;
@property (nonatomic) double width, height, focal, zNear, zFocus, density, buildMs;
@property (nonatomic) uint64_t fileBytes;
@property (nonatomic, strong) id<MTLBuffer> buffer;
@end

@implementation AUSharpScene
@end

typedef struct { float z; uint32_t index; } AUDepthIndex;

static int farFirst(const void *a, const void *b) {
    float za = ((const AUDepthIndex *)a)->z, zb = ((const AUDepthIndex *)b)->z;
    return za < zb ? 1 : za > zb ? -1 : 0;
}

// The file (server/sharp/pack.py) into a buffer: the first `density` of its Gaussians (they come most visible
// first), each with its 3D covariance, sorted far to near for back-to-front blending.
static AUSharpScene *buildScene(NSString *key, NSData *file, double density, NSString **error) {
    double started = AUNowMs();
    if (file.length < sizeof(AUGszHeader)) { *error = @"файл пустой"; return nil; }
    AUGszHeader h;
    memcpy(&h, file.bytes, sizeof h);
    if (memcmp(h.magic, "AGS1", 4) || !h.count || h.count > 4000000 || h.rawBytes != h.count * 17u) {
        *error = @"не тот формат";
        return nil;
    }
    NSMutableData *raw = [NSMutableData dataWithLength:h.rawBytes];
    uLongf rawLength = h.rawBytes;
    int z = uncompress(raw.mutableBytes, &rawLength, (const Bytef *)file.bytes + sizeof h, (uLong)(file.length - sizeof h));
    if (z != Z_OK || rawLength != h.rawBytes) {
        *error = [NSString stringWithFormat:@"zlib %d", z];
        return nil;
    }
    NSUInteger total = h.count, n = MAX(1, (NSUInteger)llround(total * density));
    const uint8_t *bytes = raw.bytes;
    const __fp16 *pos = (const __fp16 *)bytes;
    const uint8_t *scales = bytes + total * 6;
    const int8_t *rots = (const int8_t *)(scales + total * 3);
    const uint8_t *rgba = (const uint8_t *)(rots + total * 4);

    static float linear[256];
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        for (int i = 0; i < 256; i++) {
            float c = i / 255.0f;
            linear[i] = c <= 0.04045f ? c / 12.92f : powf((c + 0.055f) / 1.055f, 2.4f);
        }
    });

    NSMutableData *made = [NSMutableData dataWithLength:n * sizeof(AUGaussian)];
    AUGaussian *g = made.mutableBytes;
    AUDepthIndex *order = malloc(n * sizeof(AUDepthIndex));
    float span = h.scaleHi - h.scaleLo;
    for (NSUInteger i = 0; i < n; i++) {
        float depth = expf((float)pos[i * 3 + 2]);
        float x = (float)pos[i * 3] * depth, y = (float)pos[i * 3 + 1] * depth;
        float s0 = expf(h.scaleLo + scales[i * 3] / 255.0f * span);
        float s1 = expf(h.scaleLo + scales[i * 3 + 1] / 255.0f * span);
        float s2 = expf(h.scaleLo + scales[i * 3 + 2] / 255.0f * span);
        float w = rots[i * 4] / 127.0f, qx = rots[i * 4 + 1] / 127.0f, qy = rots[i * 4 + 2] / 127.0f, qz = rots[i * 4 + 3] / 127.0f;
        float norm = sqrtf(w * w + qx * qx + qy * qy + qz * qz);
        if (norm < 1e-6f) { w = 1; qx = qy = qz = 0; norm = 1; }
        w /= norm; qx /= norm; qy /= norm; qz /= norm;
        float r[3][3] = {
            {1 - 2 * (qy * qy + qz * qz), 2 * (qx * qy - w * qz), 2 * (qx * qz + w * qy)},
            {2 * (qx * qy + w * qz), 1 - 2 * (qx * qx + qz * qz), 2 * (qy * qz - w * qx)},
            {2 * (qx * qz - w * qy), 2 * (qy * qz + w * qx), 1 - 2 * (qx * qx + qy * qy)},
        };
        float m[3][3];
        for (int a = 0; a < 3; a++) {
            m[a][0] = r[a][0] * s0;
            m[a][1] = r[a][1] * s1;
            m[a][2] = r[a][2] * s2;
        }
        float cov[6];   // xx xy xz yy yz zz
        int k = 0;
        for (int a = 0; a < 3; a++) {
            for (int b = a; b < 3; b++) cov[k++] = m[a][0] * m[b][0] + m[a][1] * m[b][1] + m[a][2] * m[b][2];
        }
        AUGaussian *o = &g[i];
        o->p[0] = x; o->p[1] = y; o->p[2] = depth; o->p[3] = rgba[i * 4 + 3] / 255.0f;
        o->ca[0] = cov[0]; o->ca[1] = cov[1]; o->ca[2] = cov[2]; o->ca[3] = cov[3];
        o->cb[0] = cov[4]; o->cb[1] = cov[5];
        o->color[0] = (__fp16)linear[rgba[i * 4]];
        o->color[1] = (__fp16)linear[rgba[i * 4 + 1]];
        o->color[2] = (__fp16)linear[rgba[i * 4 + 2]];
        o->color[3] = 0;
        order[i] = (AUDepthIndex){depth, (uint32_t)i};
    }
    qsort(order, n, sizeof(AUDepthIndex), farFirst);
    id<MTLDevice> device = [AUSharp device];
    id<MTLBuffer> buffer = [device newBufferWithLength:n * sizeof(AUGaussian) options:MTLResourceStorageModeShared];
    if (!buffer) {
        free(order);
        *error = @"нет памяти под сцену";
        return nil;
    }
    AUGaussian *sorted = buffer.contents;
    for (NSUInteger i = 0; i < n; i++) sorted[i] = g[order[i].index];
    free(order);

    AUSharpScene *scene = [AUSharpScene new];
    scene.key = key;
    scene.total = total;
    scene.count = n;
    scene.width = h.width;
    scene.height = h.height;
    scene.focal = h.focal;
    scene.zNear = h.zNear;
    scene.zFocus = h.zFocus;
    scene.density = density;
    scene.fileBytes = file.length;
    scene.buffer = buffer;
    scene.buildMs = AUNowMs() - started;
    return scene;
}

#pragma mark - asking the server

typedef NS_ENUM(NSInteger, AUSharpState) {
    AUSharpIdle,
    AUSharpLoading,      // from the cache on disk
    AUSharpFetching,     // the scene from the server
    AUSharpSending,      // the cover to the server
    AUSharpQueued,
    AUSharpRunning,
    AUSharpReady,
    AUSharpFailed,
};

@interface AUSharpJob : NSObject
@property (nonatomic) AUSharpState state;
@property (nonatomic, copy, nullable) NSString *detail;
@property (nonatomic) CFTimeInterval since;
@property (nonatomic) NSInteger position, serverSeconds;
@property (nonatomic) BOOL busy;               // a request or a build is under way
@property (nonatomic, weak) AUArtwork *artwork;
@end

@implementation AUSharpJob
@end

@implementation AUSharp {
    NSMutableDictionary<NSString *, AUSharpJob *> *_jobs;
    NSMutableDictionary<NSString *, AUSharpScene *> *_scenes;
    NSMutableArray<NSString *> *_recent;           // the scenes in memory, last used last
    NSString *_wanted;                              // the key the player shows now
    NSURLSession *_session;
    dispatch_queue_t _work;
    NSTimer *_poll;
}

+ (instancetype)shared {
    static AUSharp *shared;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ shared = [AUSharp new]; });
    return shared;
}

+ (id<MTLDevice>)device {
    static id<MTLDevice> device;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ device = MTLCreateSystemDefaultDevice(); });
    return device;
}

- (instancetype)init {
    if (!(self = [super init])) return nil;
    _jobs = [NSMutableDictionary dictionary];
    _scenes = [NSMutableDictionary dictionary];
    _recent = [NSMutableArray array];
    NSURLSessionConfiguration *config = NSURLSessionConfiguration.ephemeralSessionConfiguration;
    config.timeoutIntervalForRequest = 30;
    config.timeoutIntervalForResource = 180;
    config.HTTPMaximumConnectionsPerHost = 2;
    _session = [NSURLSession sessionWithConfiguration:config];
    _work = dispatch_queue_create("aura.sharp", dispatch_queue_attr_make_with_qos_class(DISPATCH_QUEUE_SERIAL, QOS_CLASS_UTILITY, 0));
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(densityMaybeChanged) name:AUSettingsDidChangeNotification object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(shed) name:AUShedNotification object:nil];
    return self;
}

static NSString *keyOf(AUArtwork *artwork) {
    return artwork.key.length ? AUSHA1(artwork.key) : nil;
}

- (AUSharpJob *)jobFor:(NSString *)key {
    AUSharpJob *job = _jobs[key];
    if (!job) {
        job = [AUSharpJob new];
        job.since = CACurrentMediaTime();
        _jobs[key] = job;
    }
    return job;
}

- (void)setState:(AUSharpState)state detail:(NSString *)detail of:(NSString *)key {
    AUSharpJob *job = [self jobFor:key];
    if (job.state != state) job.since = CACurrentMediaTime();
    job.state = state;
    job.detail = detail;
    [NSNotificationCenter.defaultCenter postNotificationName:AUSharpDidChangeNotification object:key];
}

- (AUSharpScene *)sceneFor:(AUArtwork *)artwork {
    if (!AUSharpOn() || !serverBase().length) return nil;
    NSString *key = keyOf(artwork);
    if (!key) return nil;
    if (![_wanted isEqualToString:key]) {
        _wanted = key;
        [self stopPoll];
    }
    AUSharpScene *scene = _scenes[key];
    AUSharpJob *job = [self jobFor:key];
    job.artwork = artwork;
    if (scene) {
        [_recent removeObject:key];
        [_recent addObject:key];
        if (fabs(scene.density - densityWanted()) > 0.001 && !job.busy) [self load:key];
        return scene;
    }
    if (!job.busy && job.state != AUSharpFailed) [self begin:key];
    return nil;
}

- (void)begin:(NSString *)key {
    if ([NSFileManager.defaultManager fileExistsAtPath:fileOf(key)]) [self load:key];
    else [self fetch:key];
}

// From the disk into a buffer, off the main queue.
- (void)load:(NSString *)key {
    AUSharpJob *job = [self jobFor:key];
    job.busy = YES;
    if (!_scenes[key]) [self setState:AUSharpLoading detail:nil of:key];
    double density = densityWanted();
    dispatch_async(_work, ^{
        NSData *file = [NSData dataWithContentsOfFile:fileOf(key) options:NSDataReadingMappedIfSafe error:nil];
        NSString *error = nil;
        AUSharpScene *scene = file ? buildScene(key, file, density, &error) : nil;
        dispatch_async(dispatch_get_main_queue(), ^{
            job.busy = NO;
            if (!scene) {
                AULog(@"sharp: …%@ unreadable (%@), fetched again", [key substringToIndex:8], error ?: @"нет файла");
                [NSFileManager.defaultManager removeItemAtPath:fileOf(key) error:nil];
                [self setState:AUSharpFailed detail:error ?: @"файл пропал" of:key];
                return;
            }
            self->_scenes[key] = scene;
            [self->_recent removeObject:key];
            [self->_recent addObject:key];
            while (self->_recent.count > 2) {
                [self->_scenes removeObjectForKey:self->_recent.firstObject];
                [self->_recent removeObjectAtIndex:0];
            }
            AULog(@"sharp: …%@ ready, %lu of %lu Gaussians, %@, built in %.0f ms", [key substringToIndex:8],
                  (unsigned long)scene.count, (unsigned long)scene.total, AUBytes(scene.fileBytes), scene.buildMs);
            AUStatRecord(@"sharp.build", scene.buildMs);
            [self setState:AUSharpReady detail:nil of:key];
        });
    });
}

- (void)densityMaybeChanged {
    AUSharpScene *scene = _wanted ? _scenes[_wanted] : nil;
    if (scene && fabs(scene.density - densityWanted()) > 0.001 && !_jobs[_wanted].busy) [self load:_wanted];
}

- (void)shed {
    // In the background with little memory: only the scene on screen stays.
    for (NSString *key in _scenes.allKeys) {
        if (![key isEqualToString:_wanted]) [_scenes removeObjectForKey:key];
    }
    [_recent filterUsingPredicate:[NSPredicate predicateWithFormat:@"SELF == %@", _wanted ?: @""]];
}

- (NSURL *)url:(NSString *)path {
    return [NSURL URLWithString:[serverBase() stringByAppendingString:path]];
}

// The scene from the server: there already (another phone asked, or it was made before) or not yet.
- (void)fetch:(NSString *)key {
    AUSharpJob *job = [self jobFor:key];
    job.busy = YES;
    [self setState:AUSharpFetching detail:nil of:key];
    NSURL *url = [self url:[NSString stringWithFormat:@"/g/%@.gsz", key]];
    double started = AUNowMs();
    [[_session downloadTaskWithURL:url completionHandler:^(NSURL *location, NSURLResponse *response, NSError *error) {
        NSInteger code = [(NSHTTPURLResponse *)response statusCode];
        BOOL saved = NO;
        if (code == 200 && location) {
            [NSFileManager.defaultManager removeItemAtPath:fileOf(key) error:nil];
            saved = [NSFileManager.defaultManager moveItemAtURL:location toURL:[NSURL fileURLWithPath:fileOf(key)] error:nil];
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            job.busy = NO;
            if (saved) {
                AUStatRecord(@"sharp.fetch", AUNowMs() - started);
                [self load:key];
            } else if (code == 404) {
                [self send:key];
            } else {
                AULog(@"sharp: fetching …%@: %ld %@", [key substringToIndex:8], (long)code, error.localizedDescription ?: @"");
                [self setState:AUSharpFailed detail:error ? @"нет сети" : [NSString stringWithFormat:@"сервер ответил %ld", (long)code] of:key];
            }
        });
    }] resume];
}

// The cover to the server, which queues it for a run.
- (void)send:(NSString *)key {
    AUSharpJob *job = [self jobFor:key];
    AUArtwork *artwork = job.artwork;
    CGImageRef source = artwork.source.CGImage;
    if (!source) {
        [self setState:AUSharpFailed detail:@"нет картинки обложки" of:key];
        return;
    }
    job.busy = YES;
    [self setState:AUSharpSending detail:nil of:key];
    CGImageRetain(source);
    dispatch_async(_work, ^{
        CGImageRef small = AUImageNormalized(source, 1024);
        CGImageRelease(source);
        NSData *jpeg = small ? AUJPEGData(small, 0.92) : nil;
        if (small) CGImageRelease(small);
        NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:[self url:[NSString stringWithFormat:@"/api/request?key=%@", key]]];
        request.HTTPMethod = @"POST";
        [request setValue:@"image/jpeg" forHTTPHeaderField:@"Content-Type"];
        [[self->_session uploadTaskWithRequest:request fromData:jpeg ?: [NSData data] completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
            NSDictionary *reply = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
            NSInteger code = [(NSHTTPURLResponse *)response statusCode];
            dispatch_async(dispatch_get_main_queue(), ^{
                job.busy = NO;
                if (![reply isKindOfClass:NSDictionary.class]) {
                    AULog(@"sharp: sending …%@: %ld %@", [key substringToIndex:8], (long)code, error.localizedDescription ?: @"");
                    [self setState:AUSharpFailed detail:error ? @"нет сети" : [NSString stringWithFormat:@"сервер ответил %ld", (long)code] of:key];
                    return;
                }
                AULog(@"sharp: cover …%@ sent (%@), server: %@", [key substringToIndex:8], AUBytes(jpeg.length), reply[@"state"]);
                [self took:reply for:key];
            });
        }] resume];
    });
}

- (void)took:(NSDictionary *)reply for:(NSString *)key {
    NSString *state = reply[@"state"];
    AUSharpJob *job = [self jobFor:key];
    job.position = [reply[@"position"] integerValue];
    job.serverSeconds = [reply[@"since"] integerValue];
    if ([state isEqualToString:@"done"]) {
        [self stopPoll];
        [self fetch:key];
    } else if ([state isEqualToString:@"queued"] || [state isEqualToString:@"running"]) {
        [self setState:[state isEqualToString:@"queued"] ? AUSharpQueued : AUSharpRunning detail:nil of:key];
        [self startPoll];
    } else if ([state isEqualToString:@"none"]) {
        [self stopPoll];
        [self send:key];
    } else if ([state isEqualToString:@"busy"]) {
        [self setState:AUSharpFailed detail:@"очередь сервера полна" of:key];
    } else {
        [self stopPoll];
        [self setState:AUSharpFailed detail:@"сервер не смог посчитать" of:key];
    }
}

// While the player shows a cover the server is working on, its state every 15 s.
- (void)startPoll {
    if (_poll) return;
    _poll = [NSTimer scheduledTimerWithTimeInterval:15 target:self selector:@selector(pollTick) userInfo:nil repeats:YES];
    _poll.tolerance = 1.5;
}

- (void)stopPoll {
    [_poll invalidate];
    _poll = nil;
}

- (void)pollTick {
    NSString *key = _wanted;
    AUSharpJob *job = key ? _jobs[key] : nil;
    if (!job || (job.state != AUSharpQueued && job.state != AUSharpRunning)) {
        [self stopPoll];
        return;
    }
    if (UIApplication.sharedApplication.applicationState != UIApplicationStateActive || job.busy) return;
    job.busy = YES;
    NSURL *url = [self url:[NSString stringWithFormat:@"/api/status?key=%@", key]];
    [[_session dataTaskWithURL:url completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        NSDictionary *reply = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
        dispatch_async(dispatch_get_main_queue(), ^{
            job.busy = NO;
            if ([reply isKindOfClass:NSDictionary.class]) [self took:reply for:key];
        });
    }] resume];
}

- (void)retryCurrent {
    NSString *key = _wanted;
    if (!key) return;
    AUSharpJob *job = [self jobFor:key];
    if (job.busy) return;
    job.state = AUSharpIdle;
    [_scenes removeObjectForKey:key];
    [NSFileManager.defaultManager removeItemAtPath:fileOf(key) error:nil];
    [self fetch:key];
}

static NSString *minutesSeconds(NSInteger seconds) {
    return [NSString stringWithFormat:@"%ld:%02ld", (long)(seconds / 60), (long)(seconds % 60)];
}

- (NSString *)statusText {
    if (!AUEnabled(AUKeyDepth)) return @"живые обложки выключены";
    if (!AUEnabled(AUKeySharp)) return @"выключено";
    if (!serverBase().length) return @"в сборке нет адреса сервера";
    NSString *key = _wanted;
    if (!key) return @"откройте плеер";
    AUSharpScene *scene = _scenes[key];
    AUSharpJob *job = _jobs[key];
    NSInteger waited = (NSInteger)(CACurrentMediaTime() - job.since);
    switch (job.state) {
        case AUSharpReady:
            return scene ? [NSString stringWithFormat:@"готова · %lu тыс. · %@", (unsigned long)(scene.count / 1000), AUBytes(scene.fileBytes)] : @"готова";
        case AUSharpLoading: return @"открываю из кеша…";
        case AUSharpFetching: return @"качаю сцену…";
        case AUSharpSending: return @"отправляю обложку…";
        case AUSharpQueued:
            return job.position > 1 ? [NSString stringWithFormat:@"в очереди сервера, %ld-я", (long)job.position] : @"в очереди сервера";
        case AUSharpRunning: return [NSString stringWithFormat:@"считается на сервере · %@ (обычно 3–5 мин)", minutesSeconds(job.serverSeconds + waited)];
        case AUSharpFailed: return [NSString stringWithFormat:@"ошибка: %@ (тап — ещё раз)", job.detail ?: @"?"];
        case AUSharpIdle: return @"ждёт обложку";
    }
    return @"";
}

- (uint64_t)cacheBytes {
    uint64_t total = 0;
    for (NSString *name in [NSFileManager.defaultManager contentsOfDirectoryAtPath:cacheDir() error:nil]) {
        total += [[NSFileManager.defaultManager attributesOfItemAtPath:[cacheDir() stringByAppendingPathComponent:name] error:nil] fileSize];
    }
    return total;
}

- (void)clearCache {
    for (NSString *name in [NSFileManager.defaultManager contentsOfDirectoryAtPath:cacheDir() error:nil]) {
        [NSFileManager.defaultManager removeItemAtPath:[cacheDir() stringByAppendingPathComponent:name] error:nil];
    }
    [_scenes removeAllObjects];
    [_recent removeAllObjects];
    [_jobs removeAllObjects];
    [NSNotificationCenter.defaultCenter postNotificationName:AUSharpDidChangeNotification object:nil];
}

@end
