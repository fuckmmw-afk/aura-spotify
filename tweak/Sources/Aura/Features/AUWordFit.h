#pragma once
#include <stddef.h>
// IDs are interned normalized words. Zero marks punctuation or unknown tokens.
// All timestamps are in song milliseconds. A zero score means no reliable fit.
typedef struct { int id, ms, length; float confidence; } AUFitWord;
typedef struct { int offset, score; } AUFitPoint;
int AUWordFit(const AUFitWord *ref, int n, const AUFitWord *heard, int m, AUFitPoint *result);
