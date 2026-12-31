// Original Aura contributions © 2026 fuckmmw. See /NOTICE for the GPL v3 §7(b) attribution term.
#pragma once
#include <stddef.h>
// IDs are interned normalized words. Zero marks punctuation or unknown tokens.
// All timestamps are in song milliseconds. A zero score means no reliable fit.
typedef struct { int id, ms, length; float confidence; } AUFitWord;
// heardIndex is one-based and zero for estimates.
typedef struct { int offset, score, heardIndex; } AUFitPoint;
int AUWordFit(const AUFitWord *ref, int n, const AUFitWord *heard, int m, AUFitPoint *result);
// Shift estimated words after a sustained vocal, reserving room before the next anchor.
int AUAfterHold(int estimate, int begin, int duration, int next, int remaining);

// A first-pass correction inferred from recent confirmed words. Never cached.
typedef struct { double delay, target, last, newest; } AULiveFit;
void AULiveObserve(AULiveFit *fit, const AUFitWord *ref, const AUFitPoint *points, int n, double now);
double AULiveAdvance(AULiveFit *fit, double now);
