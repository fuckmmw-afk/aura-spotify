// Host tests for the pure logic (filter, dedup, models). Built and run on macOS by CI:
//   clang -fobjc-arc -framework Foundation -ISources/SoundCloud Tests/SPCLogicTests.m Sources/SoundCloud/SC{Models,Filter,Dedup}.m -o /tmp/t && /tmp/t
#import <Foundation/Foundation.h>
#import "SPCModels.h"
#import "SPCFilter.h"
#import "SPCDedup.h"

static int failures = 0;
#define CHECK(cond) do { if (!(cond)) { failures++; fprintf(stderr, "FAIL %s:%d %s\n", __FILE__, __LINE__, #cond); } } while (0)

static NSDictionary *hls(NSString *protocol, NSString *mime, BOOL snipped) {
    return @{@"url": @"https://api-v2.soundcloud.com/media/x/stream/hls", @"preset": @"aac_160k", @"snipped": @(snipped),
             @"format": @{@"protocol": protocol, @"mime_type": mime}};
}

static SPCTrack *track(long long identifier, NSString *title, NSString *user, double seconds, long long plays, NSArray *transcodings) {
    return [SPCTrack trackWithJSON:@{@"kind": @"track", @"id": @(identifier), @"title": title, @"user": @{@"username": user},
                                    @"duration": @(seconds * 1000), @"full_duration": @(seconds * 1000), @"playback_count": @(plays),
                                    @"policy": @"MONETIZE", @"streamable": @YES,
                                    @"media": @{@"transcodings": transcodings ?: @[hls(@"hls", @"audio/mp4; codecs=\"mp4a.40.2\"", NO)]}}];
}

int main(void) {
    @autoreleasepool {
        // Normalization
        CHECK([SPCNormalizedTitle(@"Skrillex - Bangarang (Official Video) 🔥🔥", @"Skrillex", @"skrillex") isEqualToString:@"bangarang"]);
        CHECK([SPCNormalizedTitle(@"Night Drive [FREE DL]", nil, nil) isEqualToString:@"night drive"]);
        CHECK([SPCNormalizedTitle(@"Night Drive (prod. by Somebody)", nil, nil) isEqualToString:@"night drive"]);
        CHECK([SPCNormalizedTitle(@"Night Drive prod. Somebody", nil, nil) isEqualToString:@"night drive"]);
        CHECK([SPCNormalizedTitle(@"NIGHT DRIVE ft. Guest", nil, nil) isEqualToString:@"night drive"]);
        CHECK([SPCNormalizedTitle(@"Ночной Город (official audio)", nil, nil) isEqualToString:@"ночнои город"] ||
              [SPCNormalizedTitle(@"Ночной Город (official audio)", nil, nil) isEqualToString:@"ночной город"]);

        // Variants never join their original
        CHECK([SPCVariantTags(@"Song") isEqualToString:@""]);
        CHECK([SPCVariantTags(@"Song (X Remix)") isEqualToString:@"remix"]);
        CHECK([SPCVariantTags(@"Song - sped up") isEqualToString:@"spedup"]);
        CHECK([SPCVariantTags(@"Song (slowed + reverb)") isEqualToString:@"slowed"]);
        CHECK([SPCVariantTags(@"Song VIP") isEqualToString:@"vip"]);
        CHECK([SPCVariantTags(@"Song (Bootleg) [Mashup]") isEqualToString:@"bootleg+mashup"]);
        CHECK(![SPCVariantTags(@"Vipassana") length]);

        SPCTrack *original = track(1, @"Artist - Song", @"Artist", 200, 1000, nil);
        SPCTrack *reupload = track(2, @"Song (Official Audio) 🔥", @"music fan", 201.5, 50000, nil);
        SPCTrack *remix = track(3, @"Song (Someone Remix)", @"someone", 200, 90000, nil);
        SPCTrack *spedUp = track(4, @"Song (sped up)", @"tiktok", 199, 90000, nil);
        SPCTrack *longer = track(5, @"Song", @"another", 230, 10, nil);
        SPCTrack *other = track(6, @"Completely Different", @"Artist", 200, 10, nil);
        CHECK(SPCTracksAreDuplicates(original, reupload));
        CHECK(!SPCTracksAreDuplicates(original, remix));
        CHECK(!SPCTracksAreDuplicates(original, spedUp));
        CHECK(!SPCTracksAreDuplicates(original, longer));
        CHECK(!SPCTracksAreDuplicates(original, other));

        // The artist's own upload wins over a more played reupload; otherwise the most played.
        NSArray *kept = SPCDeduplicate(@[reupload, original, remix, spedUp, longer, other]);
        CHECK(kept.count == 5);
        CHECK([kept containsObject:original] && ![kept containsObject:reupload]);
        SPCTrack *a = track(7, @"Tune", @"fan one", 180, 10, nil), *b = track(8, @"Tune (Free DL)", @"fan two", 181, 999, nil);
        NSArray *pair = SPCDeduplicate(@[a, b]);
        CHECK(pair.count == 1 && pair.firstObject == b);

        // Display
        CHECK([original.displayArtist isEqualToString:@"Artist"]);
        CHECK([original.markedTitle isEqualToString:@"Song (SC)"]);
        CHECK([reupload.displayArtist isEqualToString:@"music fan"]);

        // Filter: Go+/encrypted/previews hidden
        CHECK(SPCTrackIsPlayable(original));
        SPCTrack *encrypted = track(9, @"Label", @"label", 200, 1, @[hls(@"cbc-encrypted-hls", @"audio/mp4", NO), hls(@"ctr-encrypted-hls", @"audio/mp4", NO)]);
        CHECK(!SPCTrackIsPlayable(encrypted));
        SPCTrack *snippet = track(10, @"Go+", @"label", 30, 1, @[hls(@"hls", @"audio/mp4", YES)]);
        CHECK(!SPCTrackIsPlayable(snippet));
        SPCTrack *snipPolicy = [SPCTrack trackWithJSON:@{@"id": @11, @"title": @"x", @"duration": @30000, @"full_duration": @200000,
                                                       @"policy": @"SNIP", @"media": @{@"transcodings": @[hls(@"hls", @"audio/mp4", NO)]}}];
        CHECK(!SPCTrackIsPlayable(snipPolicy));
        SPCTrack *mp3 = track(12, @"Old", @"u", 100, 1, @[hls(@"hls", @"audio/mpeg", NO), hls(@"hls", @"audio/mp4", NO)]);
        CHECK(SPCBestTranscoding(mp3).isAAC);
    }
    if (failures) { fprintf(stderr, "%d failed\n", failures); return 1; }
    puts("all logic tests passed");
    return 0;
}
