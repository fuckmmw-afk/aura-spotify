#import "SGLog.h"
#import <os/lock.h>

// The last lines, for the phone driver and for reports. They come from any thread, so a lock, never the main queue.
static const NSUInteger kRemembered = 5000;
static os_unfair_lock sg_logLock = OS_UNFAIR_LOCK_INIT;
static NSMutableArray<NSDictionary *> *sg_logLines;
static uint64_t sg_logSeq;

static NSString *logDirectory(void) {
    NSString *caches = NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES).firstObject;
    return [caches stringByAppendingPathComponent:@"Aura/logs"];
}

NSArray<NSString *> *SGLogFiles(void) {
    NSString *dir = logDirectory();
    return @[[dir stringByAppendingPathComponent:@"launch-0.log"], [dir stringByAppendingPathComponent:@"launch-1.log"],
             [dir stringByAppendingPathComponent:@"launch-2.log"]];
}

// This launch's file: the older ones move down a place at the first line, the oldest goes. Written on a queue of
// its own, never the caller's thread, and capped at 6 MB so a chatty launch cannot fill the phone.
static void appendToFile(NSString *stamped) {
    static dispatch_queue_t queue;
    static NSFileHandle *file;
    static unsigned long long written;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        queue = dispatch_queue_create("aura.log.file", DISPATCH_QUEUE_SERIAL);
        dispatch_async(queue, ^{
            NSFileManager *fm = NSFileManager.defaultManager;
            NSArray<NSString *> *files = SGLogFiles();
            [fm createDirectoryAtPath:logDirectory() withIntermediateDirectories:YES attributes:nil error:nil];
            [fm removeItemAtPath:files[2] error:nil];
            [fm moveItemAtPath:files[1] toPath:files[2] error:nil];
            [fm moveItemAtPath:files[0] toPath:files[1] error:nil];
            [fm createFileAtPath:files[0] contents:nil attributes:nil];
            file = [NSFileHandle fileHandleForWritingAtPath:files[0]];
        });
    });
    dispatch_async(queue, ^{
        if (!file || written > 6 * 1024 * 1024) return;
        NSData *data = [stamped dataUsingEncoding:NSUTF8StringEncoding];
        written += data.length;
        @try { [file writeData:data]; } @catch (NSException *e) {}
    });
}

void SGLogRemember(NSString *line) {
    NSTimeInterval now = NSDate.date.timeIntervalSince1970;
    static NSDateFormatter *clock;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        clock = [NSDateFormatter new];
        clock.dateFormat = @"HH:mm:ss.SSS";
    });
    NSString *time;
    @synchronized (clock) { time = [clock stringFromDate:[NSDate dateWithTimeIntervalSince1970:now]]; }
    appendToFile([NSString stringWithFormat:@"%@ %@\n", time, line ?: @""]);
    os_unfair_lock_lock(&sg_logLock);
    if (!sg_logLines) sg_logLines = [NSMutableArray array];
    [sg_logLines addObject:@{@"seq" : @(++sg_logSeq), @"t" : @(now), @"text" : line ?: @""}];
    if (sg_logLines.count > kRemembered) [sg_logLines removeObjectAtIndex:0];
    os_unfair_lock_unlock(&sg_logLock);
}

NSArray<NSDictionary *> *SGLogRecent(uint64_t after) {
    os_unfair_lock_lock(&sg_logLock);
    NSIndexSet *newer = [sg_logLines indexesOfObjectsPassingTest:^BOOL(NSDictionary *entry, NSUInteger i, BOOL *stop) {
        return [entry[@"seq"] unsignedLongLongValue] > after;
    }];
    NSArray<NSDictionary *> *lines = [sg_logLines objectsAtIndexes:newer] ?: @[];
    os_unfair_lock_unlock(&sg_logLock);
    return lines;
}

uint64_t SGLogLastSeq(void) {
    os_unfair_lock_lock(&sg_logLock);
    uint64_t seq = sg_logSeq;
    os_unfair_lock_unlock(&sg_logLock);
    return seq;
}

// The unified log cuts a message at about 1 KB, so long dumps go out as numbered parts.
void SGLogLong(NSString *tag, NSString *text) {
    NSMutableArray<NSString *> *parts = [NSMutableArray array];
    NSMutableString *current = [NSMutableString string];
    for (NSString *line in [text componentsSeparatedByString:@"\n"]) {
        if (current.length && [current lengthOfBytesUsingEncoding:NSUTF8StringEncoding] + [line lengthOfBytesUsingEncoding:NSUTF8StringEncoding] > 900) {
            [parts addObject:[current copy]];
            [current setString:@""];
        }
        [current appendFormat:@"%@\n", line];
    }
    if (current.length) [parts addObject:current];
    [parts enumerateObjectsUsingBlock:^(NSString *part, NSUInteger i, BOOL *stop) {
        SGLog(@"%@ %lu/%lu\n%@", tag, (unsigned long)i + 1, (unsigned long)parts.count, part);
    }];
}

void SGRequireClasses(NSArray<NSString *> *names) {
    for (NSString *name in names) {
        if (!NSClassFromString(name)) SGLog(@"class %@ not found, its hooks are inactive", name);
    }
}
