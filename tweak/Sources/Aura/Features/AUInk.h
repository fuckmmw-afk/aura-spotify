// Original Aura contributions © 2026 fuckmmw. See /NOTICE for the GPL v3 §7(b) attribution term.
// «Цвет под обложку»: the ink the lyrics are set in, picked from the cover's own colours so that it reads on what is
// behind it. Plain C, tested in harness/ear/ink.c.
#ifndef AU_INK_H
#define AU_INK_H

typedef struct {
    float r, g, b;   // 0...1, sRGB
} AUInk;

// WCAG's contrast between two colours, 1 (the same) ... 21 (black on white).
double AUInkContrast(AUInk a, AUInk b);
// The ground as the ink has to stand out on it: a light one is darkened until white reads on it, as the player darkens
// the cover under its text.
AUInk AUInkGround(AUInk ground);
// The ink for a cover of `count` colours holding `weights` of it, over `ground`; `vivid` 0 near white ... 1 as colourful
// as stays readable. A cover with no colour in it gives white. `glow` (may be NULL) is the same hue, stronger.
AUInk AUInkPick(const AUInk *colors, const float *weights, int count, AUInk ground, double vivid, AUInk *glow);

#endif
