// Original Aura contributions © 2026 fuckmmw. See /NOTICE for the GPL v3 §7(b) attribution term.
#include "AUInk.h"
#include <math.h>

static const double kReadable = 4.5;   // the least contrast of text with its ground (WCAG AA)

static double linear(double c) {
    return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4);
}

static double luminance(AUInk c) {
    return 0.2126 * linear(c.r) + 0.7152 * linear(c.g) + 0.0722 * linear(c.b);
}

double AUInkContrast(AUInk a, AUInk b) {
    double x = luminance(a), y = luminance(b);
    return (fmax(x, y) + 0.05) / (fmin(x, y) + 0.05);
}

AUInk AUInkGround(AUInk ground) {
    const AUInk white = {1, 1, 1};
    for (int i = 0; i < 60 && AUInkContrast(white, ground) < kReadable * 1.35; i++) {
        ground.r *= 0.96f;
        ground.g *= 0.96f;
        ground.b *= 0.96f;
    }
    return ground;
}

static void toHSV(AUInk c, double *h, double *s, double *v) {
    double most = fmax(c.r, fmax(c.g, c.b)), least = fmin(c.r, fmin(c.g, c.b)), d = most - least;
    *v = most;
    *s = most > 0 ? d / most : 0;
    *h = 0;
    if (d <= 1e-6) return;
    double hue = most == c.r ? fmod((c.g - c.b) / d, 6) : most == c.g ? (c.b - c.r) / d + 2 : (c.r - c.g) / d + 4;
    *h = hue < 0 ? hue + 6 : hue;   // 0...6
}

static AUInk fromHSV(double h, double s, double v) {
    double c = v * s, x = c * (1 - fabs(fmod(h, 2) - 1)), m = v - c, r = 0, g = 0, b = 0;
    if (h < 1) { r = c; g = x; }
    else if (h < 2) { r = x; g = c; }
    else if (h < 3) { g = c; b = x; }
    else if (h < 4) { g = x; b = c; }
    else if (h < 5) { r = x; b = c; }
    else { r = c; b = x; }
    return (AUInk){(float)(r + m), (float)(g + m), (float)(b + m)};
}

AUInk AUInkPick(const AUInk *colors, const float *weights, int count, AUInk ground, double vivid, AUInk *glow) {
    const AUInk white = {1, 1, 1};
    if (glow) *glow = white;
    ground = AUInkGround(ground);
    vivid = fmin(1, fmax(0, vivid));
    // The most colourful one that is more than a fleck of the cover, sooner one that differs from the ground.
    int best = -1;
    double bestScore = 0, h = 0, s = 0, v = 0;
    for (int i = 0; i < count; i++) {
        toHSV(colors[i], &h, &s, &v);
        if (weights[i] < 0.03f || s < 0.18 || v < 0.18) continue;
        double dr = colors[i].r - ground.r, dg = colors[i].g - ground.g, db = colors[i].b - ground.b;
        double apart = fmin(1, sqrt(dr * dr + dg * dg + db * db));
        double score = s * fmin(v, 0.9) * pow(weights[i], 0.3) * (0.4 + 0.6 * apart);
        if (score > bestScore) {
            bestScore = score;
            best = i;
        }
    }
    if (best < 0) return white;
    toHSV(colors[best], &h, &s, &v);
    if (glow) *glow = fromHSV(h, fmin(1, s * 1.1), 1);
    s = fmin(0.95, s * 1.1) * vivid;
    v = fmax(v, 0.9);
    // Brighter first, then paler: white at the end of it, which reads on any ground AUInkGround gives.
    AUInk ink = fromHSV(h, s, v);
    while (AUInkContrast(ink, ground) < kReadable && (v < 1 || s > 0)) {
        if (v < 1) v = fmin(1, v + 0.02);
        else s = fmax(0, s - 0.02);
        ink = fromHSV(h, s, v);
    }
    return ink;
}
