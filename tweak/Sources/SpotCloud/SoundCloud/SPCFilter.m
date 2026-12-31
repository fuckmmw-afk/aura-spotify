// Original Aura contributions © 2026 fuckmmw. See /NOTICE for the GPL v3 §7(b) attribution term.
#import "SPCFilter.h"

static BOOL usable(SPCTranscoding *t) {
    if (t.snipped || t.encrypted) return NO;
    // Listed on every track since December 2026, answered 404.
    if ([t.preset hasPrefix:@"abr"]) return NO;
    if (![t.protocol isEqualToString:@"hls"] && ![t.protocol isEqualToString:@"progressive"]) return NO;
    return t.isAAC || t.isMP3;
}

SPCTranscoding *SPCBestTranscoding(SPCTrack *track) {
    SPCTranscoding *best = nil;
    int bestRank = INT_MAX;
    for (SPCTranscoding *t in track.transcodings) {
        if (!usable(t)) continue;
        BOOL hls = [t.protocol isEqualToString:@"hls"];
        // AAC at 160 kbit/s before the 96 one.
        int rank = t.isAAC && hls ? ([t.preset containsString:@"160"] ? 0 : 1) : (t.isMP3 && hls ? 2 : (t.isMP3 ? 3 : 4));
        if (rank < bestRank) {
            best = t;
            bestRank = rank;
        }
    }
    return best;
}

BOOL SPCTrackIsPlayable(SPCTrack *track) {
    if (!track.streamable) return NO;
    NSString *policy = track.policy.uppercaseString ?: @"";
    if ([policy isEqualToString:@"SNIP"] || [policy isEqualToString:@"BLOCK"]) return NO;
    // A preview: what plays is shorter than the upload.
    if (track.fullDuration > 0 && track.duration > 0 && track.fullDuration - track.duration > 1.5) return NO;
    if (track.duration < 1) return NO;
    return SPCBestTranscoding(track) != nil;
}
