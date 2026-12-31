// Original Aura contributions © 2026 fuckmmw. See /NOTICE for the GPL v3 §7(b) attribution term.
#pragma once
#include <math.h>
#include <stddef.h>
#include <stdbool.h>

// Repair only a crowded run followed by an implausibly long empty tail.
// starts[] contains visible words, not letters, joins or punctuation.
// We cannot infer the end of the last phrase or of an instrumental break.
static inline bool AUWordPace(double *starts, const unsigned *letters, size_t count,
                              double end, double next) {
    if (count < 4 || !isfinite(next) || !isfinite(end)) return false;
    double start = starts[0], span = next - start;
    if (span < 170 * count || span > fmin(6500, 620 * count) || end <= start) return false;
    size_t rushed = 0, crowded = 0;
    double weight = 0, linear = 0;
    for (size_t i = 0; i < count; i++) {
        if (!isfinite(starts[i]) || starts[i] >= next) return false;
        if (i && starts[i] - starts[i - 1] < 125) rushed++;
        // A fixed threshold alone misses compressed transitions in slow lines.
        if (i && starts[i] - starts[i - 1] < .40 * span / count) crowded++;
        linear += fmin(12, letters[i]) + 1;
        weight += sqrt(fmin(12, letters[i]) + 1);
    }
    double tail = next - end;
    bool shortLine = tail > 850 && end - start < 0.78 * span && end - start < 335 * count;
    bool burst = rushed >= 2 && next - starts[count - 1] > fmax(750, 1.65 * span / count);
    // A single short pickup can be intentional. Guard against re-spacing a
    // held final syllable unless multiple earlier transitions were crowded.
    bool frontLoaded = crowded >= 2 && rushed && next - starts[count-1] > .50 * span;
    if (!shortLine && !burst && !frontLoaded) return false;
    double at = start;
    for (size_t i = 0; i < count; i++) {
        starts[i] = at;
        double size = fmin(12, letters[i]) + 1;
        double share = sqrt(size) / weight;
        // A long closing word needs room of its own. Retain the contribution
        // of its full length when only the front of the line is compressed.
        if (frontLoaded && !shortLine && !burst) share = (share + size / linear) * .5;
        at += span * share;
    }
    return true;
}
