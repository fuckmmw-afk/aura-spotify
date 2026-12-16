// Host tests for the schema-less protobuf editing and the local URI format.
#import <Foundation/Foundation.h>
#import "SPCProto.h"
#import "SPCLibrary.h"

static int failures = 0;
#define CHECK(cond) do { if (!(cond)) { failures++; fprintf(stderr, "FAIL %s:%d %s\n", __FILE__, __LINE__, #cond); } } while (0)

int main(void) {
    @autoreleasepool {
        // PlayRequest { 1: PreparePlayRequest { 1: Context { 1: Page { 1: Track { 1: uri } } }, 2: Options { 3: SkipTo { 3: uri } } }, 3: 7 }
        NSString *old = @"spotify:local:Artist:SoundCloud:Song+%28SC%29:200";
        NSString *longer = [old stringByAppendingString:@"-indexed-with-a-much-longer-uri-that-needs-two-length-bytes-in-its-varint-field-0123456789-0123456789"];
        NSMutableData *track = [NSMutableData data], *page = [NSMutableData data], *context = [NSMutableData data];
        SPCProtoAppendStringField(track, 1, old);
        SPCProtoAppendStringField(track, 2, @"uid");
        SPCProtoAppendBytesField(page, 1, track);
        SPCProtoAppendBytesField(context, 1, page);
        SPCProtoAppendStringField(context, 3, @"spotify:search:x");
        NSMutableData *skip = [NSMutableData data], *options = [NSMutableData data], *prepare = [NSMutableData data], *play = [NSMutableData data];
        SPCProtoAppendStringField(skip, 3, old);
        SPCProtoAppendBytesField(options, 3, skip);
        SPCProtoAppendBytesField(prepare, 1, context);
        SPCProtoAppendBytesField(prepare, 2, options);
        SPCProtoAppendBytesField(play, 1, prepare);
        SPCProtoAppendVarintField(play, 3, 7);

        NSArray *fields = SPCProtoParse(play);
        CHECK(fields.count == 2 && ((SPCProtoField *)fields[0]).number == 1 && ((SPCProtoField *)fields[1]).number == 3);
        CHECK(SPCProtoParse([@"not a message \xff" dataUsingEncoding:NSISOLatin1StringEncoding]) == nil);
        NSArray *found = SPCProtoStringsWithPrefix(play, @"spotify:local:");
        CHECK(found.count == 1 && [found.firstObject isEqualToString:old]);

        NSData *replaced = SPCProtoReplaceString(play, old, longer);
        CHECK(replaced != nil);
        NSArray *after = SPCProtoStringsWithPrefix(replaced, @"spotify:local:");
        CHECK(after.count == 1 && [after.firstObject isEqualToString:longer]);
        CHECK(SPCProtoParse(replaced).count == 2);
        // The rewritten message still nests: PlayRequest.1.2.3.3 is the new URI.
        SPCProtoField *p1 = SPCProtoParse(replaced)[0];
        SPCProtoField *opts = nil;
        for (SPCProtoField *f in SPCProtoParse(p1.value)) if (f.number == 2) opts = f;
        SPCProtoField *skipTo = SPCProtoParse(opts.value)[0];
        SPCProtoField *uri = SPCProtoParse(skipTo.value)[0];
        CHECK([[[NSString alloc] initWithData:uri.value encoding:NSUTF8StringEncoding] isEqualToString:longer]);
        CHECK(SPCProtoReplaceString(play, @"spotify:local:nothing", @"x") == nil);

        // Local URIs: form-encoded parts.
        CHECK([SPCLocalURI(@"Fred again..", @"SoundCloud", @"Song (SC)", 200) isEqualToString:@"spotify:local:Fred+again..:SoundCloud:Song+%28SC%29:200"]);
        CHECK([SPCLocalURI(@"Ночь", @"SoundCloud", @"a:b", 5) isEqualToString:@"spotify:local:%D0%9D%D0%BE%D1%87%D1%8C:SoundCloud:a%3Ab:5"]);
    }
    if (failures) { fprintf(stderr, "%d failed\n", failures); return 1; }
    puts("all proto tests passed");
    return 0;
}
