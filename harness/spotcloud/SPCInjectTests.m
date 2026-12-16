// SoundCloud's tracks added to Spotify's search responses (tweak/Sources/SpotCloud/Hooks/SPCSearchHook.m): they land
// after the second entity, in the entities' own field, whatever its number, and everything else keeps its bytes.
#import "Hooks/SPCSearchHook.m"

static int failures = 0;
#define CHECK(cond) do { if (!(cond)) { failures++; fprintf(stderr, "FAIL %d %s\n", __LINE__, #cond); } } while (0)

static NSData *entity(NSString *uri, BOOL track) {
    NSMutableData *e = [NSMutableData data], *details = [NSMutableData data];
    SPCProtoAppendStringField(e, 1, uri);
    SPCProtoAppendStringField(e, 2, @"name");
    SPCProtoAppendVarintField(details, 1, 1);
    if (track) SPCProtoAppendBytesField(e, 5, details);
    return e;
}

static NSArray<NSString *> *uris(NSData *body, uint32_t list) {
    NSMutableArray *out = [NSMutableArray array];
    for (SPCProtoField *f in SPCProtoParse(body)) {
        if (f.number != list || f.wireType != 2) continue;
        [out addObject:[[NSString alloc] initWithData:SPCProtoParse(f.value).firstObject.value encoding:NSUTF8StringEncoding] ?: @"?"];
    }
    return out;
}

int main(void) {
    @autoreleasepool {
        gFilteredInjected = [NSMutableDictionary dictionary];
        SPCTrack *track = [SPCTrack trackWithJSON:@{@"id": @42, @"title": @"Надежда", @"duration": @44115, @"user": @{@"username": @"scally"}}];
        for (NSNumber *number in @[@1, @3]) {
            uint32_t list = number.unsignedIntValue;
            for (int count = 1; count <= 3; count++) {
                NSMutableData *body = [NSMutableData data];
                if (list != 1) SPCProtoAppendStringField(body, 1, @"a query");
                for (int i = 0; i < count; i++) SPCProtoAppendBytesField(body, list, entity(i ? @"spotify:track:x" : @"spotify:artist:a", i > 0));
                SPCProtoAppendStringField(body, 9, @"tail");
                SPCSearchJob *job = [SPCSearchJob new];
                job.query = @"надежда";
                job.suggestions = list != 1;
                NSData *out = inject(body, @[track], job);
                if (count == 1 && !job.suggestions) { CHECK(out == nil); continue; }   // a view with no tracks stays
                CHECK(out != nil);
                NSArray *all = uris(out, list);
                CHECK(all.count == (NSUInteger)count + 1);
                CHECK([all[MIN(2, count)] hasPrefix:@"spotify:local:scally:SoundCloud:"]);
                CHECK([[[NSString alloc] initWithData:SPCProtoParse(out).lastObject.value encoding:NSUTF8StringEncoding] isEqualToString:@"tail"] || count <= 2);
            }
        }
        NSMutableData *other = [NSMutableData data];
        SPCProtoAppendStringField(other, 1, @"nothing like a list");
        SPCSearchJob *job = [SPCSearchJob new];
        job.query = @"q";
        job.suggestions = YES;
        CHECK(inject(other, @[track], job) == nil);
        printf(failures ? "inject: %d failures\n" : "inject: ok\n", failures);
    }
    return failures != 0;
}
