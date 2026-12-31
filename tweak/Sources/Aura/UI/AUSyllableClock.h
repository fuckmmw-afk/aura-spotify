// Original Aura contributions © 2026 fuckmmw. See /NOTICE for the GPL v3 §7(b) attribution term.
#pragma once
#include <math.h>
#include <stddef.h>

typedef struct {
    double earliest, deadline;
} AUSyllableWindow;

// Follow local phrasing, but let a missed or spurious rise affect only nearby slots.
// A real word boundary resets the phase. Estimated word boundaries are less reliable
// than the syllable count, so use the sung duration for line-only sources.
static inline AUSyllableWindow AUSyllableSlot(double start, double end, size_t count,
                                             size_t index, double last, double anchor) {
    double period = (end - start) / count;
    double target = start + period * index;
    double early = fmin(155, period * .48), late = fmin(165, period * .55);
    if (isfinite(anchor)) {
        target = anchor;
        early = fmin(early, 85);
        late = fmin(late, 85);
    } else if (index) {
        double lead = target - (last + period);
        if (lead > 0) {
            // A faster phrase can precede a held note. Open earlier without
            // also pulling the timeout forward during that note.
            early = fmin(period * 1.5, early + lead);
            late += fmin(60, lead * .25);
        } else {
            target += fmin(early, -lead * .55);
        }
    }
    double gap = fmin(95, period * .50);
    double limit = end - (count - index) * gap;
    double floorTime = index ? last + gap : start;
    double deadline = fmin(limit, fmax(floorTime, target + late));
    return (AUSyllableWindow){fmax(floorTime, target - early), deadline};
}

// Detection can follow an early cluster of peaks. Presentation must not inherit
// their cumulative lead. Apply the same guard to live and replayed detections.
static inline double AUSyllableDisplay(double start, double end, size_t count,
                                       size_t index, double hit) {
    if (!count || end <= start || !index) return hit;
    double period = (end - start) / count;
    return fmax(hit, start + period * index - fmin(90, period * .35));
}
