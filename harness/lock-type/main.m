// The typewriter's lock screen clips (Aura/UI/AUTypeLyrics.m), drawn by the built tweak over backgrounds made here at
// 60 frames a second, and read back: no more than 30 frames a second, as long as the line, words in the middle, and
// the background going at its own speed. Writes the clips and their middle frames into Documents/clips and prints.
#import <AVFoundation/AVFoundation.h>
#import <UIKit/UIKit.h>
#import "Aura/UI/AUTypeLyrics.h"
#import "Shared/Lyrics/Lyrics.h"

static const int kWidth = 768, kHeight = 1024, kSourceFPS = 60;
static const double kLoop = 2;   // s; a bar crosses the top of the moving background once a loop
static int failures;

#define CHECK(ok, ...) do { BOOL good = (ok); printf("%s  ", good ? "ok  " : "FAIL"); printf(__VA_ARGS__); printf("\n"); fflush(stdout); if (!good) failures++; } while (0)

static CGContextRef over(CVPixelBufferRef pixels) {
    CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGContextRef context = CGBitmapContextCreate(CVPixelBufferGetBaseAddress(pixels), CVPixelBufferGetWidth(pixels), CVPixelBufferGetHeight(pixels), 8,
                                                 CVPixelBufferGetBytesPerRow(pixels), space, kCGImageAlphaPremultipliedFirst | kCGBitmapByteOrder32Little);
    CGColorSpaceRelease(space);
    return context;
}

static BOOL writeBackground(NSURL *file, BOOL moving) {
    [NSFileManager.defaultManager removeItemAtURL:file error:nil];
    AVAssetWriter *writer = [AVAssetWriter assetWriterWithURL:file fileType:AVFileTypeMPEG4 error:nil];
    AVAssetWriterInput *input = [AVAssetWriterInput assetWriterInputWithMediaType:AVMediaTypeVideo outputSettings:@{
        AVVideoCodecKey: AVVideoCodecTypeH264, AVVideoWidthKey: @(kWidth), AVVideoHeightKey: @(kHeight)}];
    AVAssetWriterInputPixelBufferAdaptor *adaptor = [AVAssetWriterInputPixelBufferAdaptor
        assetWriterInputPixelBufferAdaptorWithAssetWriterInput:input sourcePixelBufferAttributes:@{
            (id)kCVPixelBufferPixelFormatTypeKey: @(kCVPixelFormatType_32BGRA), (id)kCVPixelBufferWidthKey: @(kWidth), (id)kCVPixelBufferHeightKey: @(kHeight)}];
    [writer addInput:input];
    if (![writer startWriting]) return NO;
    [writer startSessionAtSourceTime:kCMTimeZero];
    int frames = moving ? (int)(kLoop * kSourceFPS) : kSourceFPS;
    for (int i = 0; i < frames; i++) {
        while (!input.readyForMoreMediaData) usleep(1000);
        CVPixelBufferRef buffer = NULL;
        CVPixelBufferPoolCreatePixelBuffer(NULL, adaptor.pixelBufferPool, &buffer);
        CVPixelBufferLockBaseAddress(buffer, 0);
        CGContextRef context = over(buffer);
        CGContextSetRGBFillColor(context, 0.1, 0.1, 0.25, 1);
        CGContextFillRect(context, CGRectMake(0, 0, kWidth, kHeight));
        if (moving) {
            CGContextSetRGBFillColor(context, 1, 1, 1, 1);
            CGContextFillRect(context, CGRectMake((double)i / frames * (kWidth - 40), kHeight - 80, 40, 60));
        }
        CGContextRelease(context);
        CVPixelBufferUnlockBaseAddress(buffer, 0);
        [adaptor appendPixelBuffer:buffer withPresentationTime:CMTimeMake(i, kSourceFPS)];
        CVPixelBufferRelease(buffer);
    }
    [input markAsFinished];
    [writer endSessionAtSourceTime:CMTimeMake(frames, kSourceFPS)];
    dispatch_semaphore_t done = dispatch_semaphore_create(0);
    [writer finishWritingWithCompletionHandler:^{ dispatch_semaphore_signal(done); }];
    dispatch_semaphore_wait(done, DISPATCH_TIME_FOREVER);
    return writer.status == AVAssetWriterStatusCompleted;
}

// The bar's left edge in the top rows as a share of its way, −1 for none; and how much of the middle is bright.
static void look(CVPixelBufferRef pixels, double *bar, double *words) {
    CVPixelBufferLockBaseAddress(pixels, kCVPixelBufferLock_ReadOnly);
    const uint8_t *base = CVPixelBufferGetBaseAddress(pixels);
    size_t row = CVPixelBufferGetBytesPerRow(pixels);
    *bar = -1;
    for (int x = 0; x < kWidth && *bar < 0; x++) if (base[50 * row + x * 4 + 2] > 140) *bar = x / (double)(kWidth - 40);
    long bright = 0;
    for (int y = kHeight * 3 / 10; y < kHeight * 7 / 10; y++) for (int x = 0; x < kWidth; x++) bright += base[y * row + x * 4 + 2] > 170;
    *words = bright / (kWidth * kHeight * 0.4);
    CVPixelBufferUnlockBaseAddress(pixels, kCVPixelBufferLock_ReadOnly);
}

static void run(NSURL *folder) {
    NSArray<SGKaraokeLine *> *lines = SGKaraokeEstimatedLines(@[@1000, @4000, @9500, @11300, @18000],
        @[@"Мой город это бетон", @"Я танцую как вчера, я слышу ритм", @"И на мне", @"Я пишу этот текст, я ставлю две точки в конце", @""]);
    for (int moving = 0; moving < 2; moving++) {
        NSURL *background = [folder URLByAppendingPathComponent:moving ? @"background-moving.mp4" : @"background-still.mp4"];
        CHECK(writeBackground(background, moving), "%s background at %d fps", moving ? "moving" : "still", kSourceFPS);
        for (NSInteger i = 0; i < 4; i++) {
            NSString *name = [NSString stringWithFormat:@"%@-line%ld", moving ? @"moving" : @"still", (long)i];
            NSURL *file = [folder URLByAppendingPathComponent:[name stringByAppendingPathExtension:@"mp4"]];
            CFAbsoluteTime began = CFAbsoluteTimeGetCurrent();
            BOOL written = AUTypeLockTestClip(file, background, !moving, lines, i);
            double took = CFAbsoluteTimeGetCurrent() - began;
            CHECK(written, "%s written", name.UTF8String);
            if (!written) continue;
            AVURLAsset *asset = [AVURLAsset URLAssetWithURL:file options:nil];
            AVAssetTrack *track = [asset tracksWithMediaType:AVMediaTypeVideo].firstObject;
            double seconds = CMTimeGetSeconds(asset.duration);
            double want = MIN(8, ((i < 3 ? lines[i + 1].start - 350 : lines[i].end + 2500) - (lines[i].start - 350) + 400) / 1000.0);
            AVAssetReader *reader = [AVAssetReader assetReaderWithAsset:asset error:nil];
            AVAssetReaderTrackOutput *output = [AVAssetReaderTrackOutput assetReaderTrackOutputWithTrack:track outputSettings:@{
                (id)kCVPixelBufferPixelFormatTypeKey: @(kCVPixelFormatType_32BGRA)}];
            [reader addOutput:output];
            [reader startReading];
            int frames = 0;
            double most = 0, drift = 0, started = (lines[i].start - 350) / 1000.0;
            CMSampleBufferRef sample;
            while ((sample = [output copyNextSampleBuffer])) {
                CVPixelBufferRef pixels = CMSampleBufferGetImageBuffer(sample);
                if (pixels) {
                    double at = CMTimeGetSeconds(CMSampleBufferGetPresentationTimeStamp(sample)), bar, words;
                    look(pixels, &bar, &words);
                    most = MAX(most, words);
                    if (moving) {
                        double off = fabs(bar - fmod(started + at, kLoop) / kLoop);
                        drift = MAX(drift, MIN(off, 1 - off) * kLoop);
                    }
                    if (fabs(at - seconds * 0.6) < 0.02) {
                        CVPixelBufferLockBaseAddress(pixels, kCVPixelBufferLock_ReadOnly);
                        CGContextRef context = over(pixels);
                        CGImageRef image = CGBitmapContextCreateImage(context);
                        [UIImagePNGRepresentation([UIImage imageWithCGImage:image]) writeToURL:[folder URLByAppendingPathComponent:[name stringByAppendingPathExtension:@"png"]] atomically:NO];
                        CGImageRelease(image);
                        CGContextRelease(context);
                        CVPixelBufferUnlockBaseAddress(pixels, kCVPixelBufferLock_ReadOnly);
                    }
                    frames++;
                }
                CFRelease(sample);
            }
            double fps = frames / MAX(0.01, seconds);
            printf("      %s: %d frames, %.2f s, %.1f fps, drawn in %.2f s (%.1f ms a frame)\n", name.UTF8String, frames, seconds, fps, took, took * 1000 / MAX(1, frames));
            CHECK(fps > 11 && fps < 30.6, "%s runs at %.1f fps", name.UTF8String, fps);
            CHECK(fabs(seconds - want) < 0.1, "%s is %.2f s long, the line %.2f", name.UTF8String, seconds, want);
            CHECK(most > 0.01, "%s shows words (%.1f%% of the middle)", name.UTF8String, most * 100);
            if (moving) CHECK(drift < 0.1, "%s: the background is off by %.0f ms at most", name.UTF8String, drift * 1000);
        }
    }
}

// The same line in another font and weight: drawn off the main queue as well, words in it, and not the first font's picture.
static void runFont(NSURL *folder) {
    NSArray<SGKaraokeLine *> *lines = SGKaraokeEstimatedLines(@[@1000, @4000], @[@"Мой город это бетон", @""]);
    [NSUserDefaults.standardUserDefaults setObject:@"system:serif" forKey:AUKeyTypeLyricsFont];
    AUTypeLyricsReread();
    NSURL *file = [folder URLByAppendingPathComponent:@"serif.mp4"];
    CHECK(AUTypeLockTestClip(file, [folder URLByAppendingPathComponent:@"background-still.mp4"], YES, lines, 0), "serif written");
    AVAssetImageGenerator *frames = [AVAssetImageGenerator assetImageGeneratorWithAsset:[AVURLAsset URLAssetWithURL:file options:nil]];
    CGImageRef image = [frames copyCGImageAtTime:CMTimeMakeWithSeconds(2.2, 600) actualTime:NULL error:nil];
    CHECK(image != NULL, "serif has a frame");
    if (image) [UIImagePNGRepresentation([UIImage imageWithCGImage:image]) writeToURL:[folder URLByAppendingPathComponent:@"serif.png"] atomically:NO];
    CGImageRelease(image);
    [NSUserDefaults.standardUserDefaults removeObjectForKey:AUKeyTypeLyricsFont];
    AUTypeLyricsReread();
}

@interface SGRHarnessDelegate : UIResponder <UIApplicationDelegate>
@property (nonatomic, strong) UIWindow *window;
@end
@implementation SGRHarnessDelegate
- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)options {
    self.window = [[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
    self.window.rootViewController = [UIViewController new];
    [self.window makeKeyAndVisible];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSURL *documents = [NSFileManager.defaultManager URLsForDirectory:NSDocumentDirectory inDomains:NSUserDomainMask].firstObject;
        NSURL *folder = [documents URLByAppendingPathComponent:@"clips" isDirectory:YES];
        [NSFileManager.defaultManager createDirectoryAtURL:folder withIntermediateDirectories:YES attributes:nil error:nil];
        run(folder);
        runFont(folder);
        printf("lock-type: %s\n", failures ? "FAILED" : "all passed");
        fflush(stdout);
        exit(failures ? 1 : 0);
    });
    return YES;
}
@end

int main(int argc, char *argv[]) {
    @autoreleasepool { return UIApplicationMain(argc, argv, nil, NSStringFromClass(SGRHarnessDelegate.class)); }
}
