// cc -std=c11 harness/ear/lead.c -lm -o /tmp/ear-lead && /tmp/ear-lead
#include "../../tweak/Sources/Aura/UI/AUSyllableClock.h"
#include <assert.h>
#include <stdio.h>

// A steady vocal with a faster instrumental pulse. Both produce peaks.
// Replay the same peaks on a later line to check that the track origin cancels.
static double lead(double start, int beat, int replay) {
    double last = start, worst = 0;
    for (size_t j = 0; j < 10; j++) {
        AUSyllableWindow w = AUSyllableSlot(start, start + 3000, 10, j, last, NAN);
        double pulse = start + ceil((w.earliest-start)/beat)*beat;
        double vocal = start + ceil((w.earliest-start)/300)*300;
        last = fmin(w.deadline, fmin(pulse,vocal));
        double hit = replay ? start + round(last-start) : last;
        double shown = AUSyllableDisplay(start,start+3000,10,j,hit);
        worst = fmax(worst, start + 300*j - shown);
    }
    return worst;
}
int main(void) {
    for (int beat = 100; beat <= 300; beat += 25) {
        double ms = lead(0,beat,0);
        printf("pulse %d ms, max lead %.0f ms\n",beat,ms);
        assert(ms == lead(180000,beat,1));
        assert(ms <= 90);
    }
}
