// cc -std=c11 harness/ear/timing.c -lm -o /tmp/ear-test && /tmp/ear-test
#include "../../tweak/Sources/Aura/UI/AUSyllableClock.h"
#include <assert.h>
#include <stdio.h>
#include <stdlib.h>

enum { N = 10 };
static double sumOld, sumNew;
static void run(const char *name, const int truth[N], const int *events, int until, int anchored) {
    double old[N], revised[N];
    int a = 0, b = 0, i = 0;
    for (int t = 0; t <= until; t += 10) {
        double expected = N * t / fmax(800, until - 500);
        while (events[i] == t) {
            if (t < until - 250 && a < N && a + 1 <= expected * 1.5 + 2) {
                int step = a + 1 < expected - 1.5 ? 2 : 1;
                while (step-- && a < N) old[a++] = t;
            }
            i++;
        }
        while (a < N && (a < floor(expected - 2.5) || (!a && t >= 350) || t >= until - 250))
            old[a++] = t;
    }
    i = 0;
    while (b < N) {
        double last = b ? revised[b-1] : 0;
        AUSyllableWindow w = AUSyllableSlot(0, 3000, N, b, last, anchored ? truth[b] : NAN);
        while (events[i] >= 0 && events[i] < w.earliest) i++;
        revised[b] = events[i] >= 0 && events[i] <= w.deadline ? events[i++] : w.deadline;
        assert(!b || revised[b] > last);
        assert(revised[b] < 3000);
        b++;
    }
    double before = 0, after = 0;
    for (i = 0; i < N; i++) {
        before += fabs(old[i] - truth[i]);
        after += fabs(revised[i] - truth[i]);
    }
    sumOld += before; sumNew += after;
    if (!name) return;
    printf("%s mean absolute error (ms) %.1f -> %.1f\n", name, before/N, after/N);
    assert(after <= before);
}
int main(void) {
    const int steady[] = {0,300,600,900,1200,1500,1800,2100,2400,2700,-1};
    const int uneven[] = {0,200,400,600,800,1700,1900,2100,2400,2700,-1};
    run("clean", steady, steady, 3500, 0);
    run("extra", steady, (int[]){0,300,400,600,900,1200,1300,1500,1800,2100,2400,2700,-1}, 3500, 0);
    run("missed", steady, (int[]){0,300,900,1200,1500,2100,2400,2700,-1}, 3500, 0);
    run("instrumental after line", steady, steady, 9500, 0);
    run("pause with word times", uneven, uneven, 3500, 1);
    run("pause without word times", uneven, uneven, 3500, 0);

    srand(42);
    sumOld = sumNew = 0;
    for (int trial = 0; trial < 10000; trial++) {
        int truth[N], events[2*N+1], k = 0;
        for (int j = 0; j < N; j++) {
            truth[j] = 300*j + (j ? 10*(rand()%17-8) : 0);
            if (rand()%10) events[k++] = truth[j];
            if (rand()%8 == 0) events[k++] = truth[j]+100;
        }
        events[k] = -1;
        run(NULL, truth, events, 3500, 0);
    }
    printf("mixed mean absolute error (ms) %.1f -> %.1f\n", sumOld/100000, sumNew/100000);
    assert(sumNew < sumOld);
}
