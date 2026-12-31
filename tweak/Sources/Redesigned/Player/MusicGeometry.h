// Original Aura contributions © 2026 fuckmmw. See /NOTICE for the GPL v3 §7(b) attribution term.
#pragma once
#include <math.h>

// Measured in points on a 402 x 874 display. Anchor the lower rows to
// the home indicator and compress the gaps on shorter phones.
typedef struct { double durationTop, play, volume, footer; } SGRMusicGeometry;

static inline SGRMusicGeometry SGRMusicPlayerGeometry(double height, double safeBottom) {
    double scale = fmin(1.05, fmax(0.86, height / 874.0));
    double footer = height - fmax(safeBottom + 44, 79 * scale);
    return (SGRMusicGeometry){round(footer - 265 * scale), round(footer - 148 * scale),
                              round(footer - 51 * scale), round(footer)};
}
