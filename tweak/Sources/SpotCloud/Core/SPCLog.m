#import "SPCLog.h"
#import "Core/SGLog.h"

void SPCLog(NSString *area, NSString *format, ...) {
    va_list args;
    va_start(args, format);
    NSString *message = [[NSString alloc] initWithFormat:format arguments:args];
    va_end(args);
    SGLog(@"spotcloud %@: %@", area, message);
}
