// The rooms above and below the cover, checked on a Mac with the tweak's own functions (cut out of AUVision.m by
// run.sh): the picture and its depth must go on across the cover's edge without a step.
#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <CoreML/CoreML.h>
#import <ImageIO/ImageIO.h>
#import <Accelerate/Accelerate.h>
static double AUTune(NSString *key) { return 0.15; }
#ifdef __x86_64__
#define __fp16 _Float16
#endif
#include "rooms.inc"

// The covers with their rooms painted by the model, written as pictures to look at.
static int paint(int argc, char **argv) {
    NSError *error = nil;
    NSURL *compiled = [MLModel compileModelAtURL:[NSURL fileURLWithPath:@(argv[1])] error:&error];
    MLModelConfiguration *configuration = [MLModelConfiguration new];
    configuration.computeUnits = MLComputeUnitsCPUOnly;
    MLModel *model = compiled ? [MLModel modelWithContentsOfURL:compiled configuration:configuration error:&error] : nil;
    if (!model) {
        printf("FAIL no model: %s\n", error.description.UTF8String);
        return 1;
    }
    int bad = 0;
    for (int i = 3; i < argc; i++) {
        NSURL *file = [NSURL fileURLWithPath:@(argv[i])];
        CGImageSourceRef source = CGImageSourceCreateWithURL((__bridge CFURLRef)file, NULL);
        CGImageRef cover = source ? CGImageSourceCreateImageAtIndex(source, 0, NULL) : NULL;
        if (source) CFRelease(source);
        if (!cover) continue;
        NSString *why = nil;
        CFAbsoluteTime t0 = CFAbsoluteTimeGetCurrent();
        CGImageRef tall = paintedRooms(model, cover, 1024, 461, 768, &why);
        printf("%s %s: %.0f ms %s\n", tall ? "ok  " : "FAIL", file.lastPathComponent.UTF8String, (CFAbsoluteTimeGetCurrent() - t0) * 1000, why.UTF8String ?: "");
        CGImageRelease(cover);
        bad += !tall;
        if (!tall) continue;
        NSURL *to = [[NSURL fileURLWithPath:@(argv[2])] URLByAppendingPathComponent:file.lastPathComponent];
        CGImageDestinationRef out = CGImageDestinationCreateWithURL((__bridge CFURLRef)to, CFSTR("public.jpeg"), 1, NULL);
        CGImageDestinationAddImage(out, tall, NULL);
        CGImageDestinationFinalize(out);
        CFRelease(out);
        CGImageRelease(tall);
    }
    return bad ? 1 : 0;
}

int main(int argc, char **argv) {
    @autoreleasepool {
        if (argc > 3) return paint(argc, argv);
        enum { S = 1024 };
        uint8_t *p = malloc(S * S * 4), *d = malloc(S * S);
        // Slanted stripes, a top-left mark and a gradient: a shift, a flip or a wrong side all show.
        for (int y = 0; y < S; y++) for (int x = 0; x < S; x++) {
            uint8_t *q = p + (y * S + x) * 4;
            int stripe = ((x + y / 2) / 64) & 1;
            q[0] = stripe ? 200 : 40; q[1] = (uint8_t)(y / 4); q[2] = x < 200 && y < 200 ? 255 : 30; q[3] = 255;
            d[y * S + x] = x > 300 && x < 700 ? 220 : 60;
        }
        CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
        CGBitmapInfo info = kCGImageAlphaNoneSkipLast | kCGBitmapByteOrder32Big;
        CGContextRef c = CGBitmapContextCreate(p, S, S, 8, S * 4, space, info);
        CGImageRef cover = CGBitmapContextCreateImage(c);
        int bad = 0;
        for (int round = 0; round < 3; round++) {
            size_t above = (size_t[]){614, 410, 0}[round], below = (size_t[]){614, 512, 300}[round], high = above + S + below;
            CFAbsoluteTime t0 = CFAbsoluteTimeGetCurrent();
            CGImageRef tall = coverWithRooms(cover, S, above, below);
            double ms = (CFAbsoluteTimeGetCurrent() - t0) * 1000;
            CGContextRef r = CGBitmapContextCreate(NULL, S, high, 8, S * 4, space, info);
            CGContextDrawImage(r, CGRectMake(0, 0, S, high), tall);
            const uint8_t *o = CGBitmapContextGetData(r);
            double inside = 0, top = 0, foot = 0, topSix = 0;
            for (size_t i = 0; i < S * S * 4; i++) if (i % 4 != 3) inside = MAX(inside, abs(o[above * S * 4 + i] - p[i]));
            for (size_t x = 0; x < S * 4; x++) {
                if (x % 4 == 3) continue;
                if (above) top += abs(o[(above - 1) * S * 4 + x] - p[x]) / (S * 3.0);
                if (above) topSix += abs(o[(above - 6) * S * 4 + x] - p[5 * S * 4 + x]) / (S * 3.0);
                foot += abs(o[(above + S) * S * 4 + x] - p[(S - 1) * S * 4 + x]) / (S * 3.0);
            }
            NSData *depth = depthAround(d, S, above, high);
            const uint8_t *z = depth.bytes;
            int step = 0;
            for (size_t x = 0; x < S; x++) {
                if (above) step = MAX(step, abs(z[(above - 1) * S + x] - z[above * S + x]));
                step = MAX(step, abs(z[(above + S) * S + x] - z[(above + S - 1) * S + x]));
            }
            BOOL ok = tall && CGImageGetHeight(tall) == high && inside <= 1 && top < 2 && foot < 2 && topSix < 6 && step <= 1;
            printf("%s above %zu below %zu: cover off by %.0f, seam %.2f / %.2f, six rows up %.2f, depth step %d, %.0f ms\n",
                   ok ? "ok  " : "FAIL", above, below, inside, top, foot, topSix, step, ms);
            bad += !ok;
        }
        return bad ? 1 : 0;
    }
}
