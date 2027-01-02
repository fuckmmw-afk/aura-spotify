// The ink «Цвет под обложку» picks (Aura/Features/AUInk.c): readable on every ground, of the cover's hue, white for a
// cover with no colour.
#include "../../tweak/Sources/Aura/Features/AUInk.h"
#include <assert.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>

int main(void) {
    const AUInk white = {1, 1, 1}, black = {0, 0, 0};
    assert(fabs(AUInkContrast(white, black) - 21) < 0.01);
    srand(7);
    double worst = 99;
    for (int cover = 0; cover < 20000; cover++) {
        AUInk colors[5];
        float weights[5] = {0.4f, 0.25f, 0.2f, 0.1f, 0.05f};
        for (int i = 0; i < 5; i++) colors[i] = (AUInk){rand() / (float)RAND_MAX, rand() / (float)RAND_MAX, rand() / (float)RAND_MAX};
        AUInk ground = cover % 2 ? black : colors[0];
        double vivid = (cover % 11) / 10.0;
        AUInk glow, ink = AUInkPick(colors, weights, 5, ground, vivid, &glow);
        double contrast = AUInkContrast(ink, AUInkGround(ground));
        worst = fmin(worst, contrast);
        assert(contrast >= 4.5);
        assert(ink.r >= 0 && ink.r <= 1.0001 && ink.g >= 0 && ink.g <= 1.0001 && ink.b >= 0 && ink.b <= 1.0001);
        if (vivid == 0) assert(fabs(ink.r - ink.g) < 1e-5 && fabs(ink.g - ink.b) < 1e-5);
    }
    // A navy cover with an orange part: the letters are orange, not navy.
    AUInk navy[2] = {{0.05f, 0.09f, 0.30f}, {0.95f, 0.50f, 0.10f}};
    float shares[2] = {0.85f, 0.15f};
    AUInk ink = AUInkPick(navy, shares, 2, navy[0], 1, NULL);
    assert(ink.r > ink.g && ink.g > ink.b);
    // Black and white: white letters, white glow. A coloured fleck does not count.
    AUInk gray[3] = {{0.1f, 0.1f, 0.1f}, {0.8f, 0.8f, 0.8f}, {1, 0, 0}};
    float most[3] = {0.6f, 0.39f, 0.01f};
    AUInk glow;
    ink = AUInkPick(gray, most, 3, gray[0], 1, &glow);
    assert(ink.r == 1 && ink.g == 1 && ink.b == 1 && glow.r == 1 && glow.g == 1 && glow.b == 1);
    // No colours at all.
    ink = AUInkPick(NULL, NULL, 0, black, 1, NULL);
    assert(ink.r == 1);
    printf("ink: worst contrast %.2f\n", worst);
    return 0;
}
