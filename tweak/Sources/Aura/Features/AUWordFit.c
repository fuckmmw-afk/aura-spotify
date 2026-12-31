// Original Aura contributions © 2026 fuckmmw. See /NOTICE for the GPL v3 §7(b) attribution term.
#include "AUWordFit.h"
#include <math.h>
#include <stdlib.h>
#include <string.h>

static int compareInt(const void *a, const void *b) {
    return *(const int *)a - *(const int *)b;
}

// Monotone edit alignment. The second pass resolves repeated words using the
// robust shift from the first pass. Insertions and missing vocals are allowed.
static int path(const AUFitWord *r, int n, const AUFitWord *h, int m, int shift,
                int refine, int *match, unsigned char *back, float *row) {
    memset(row, 0, (m+1)*sizeof(*row));
    for (int i=0;i<n;i++) {
        float diagonal=0;
        for (int j=0;j<m;j++) {
            float above=row[j+1], best=fmaxf(above,row[j]);
            int direction=above>=row[j]?1:2;
            int delta=abs(h[j].ms-r[i].ms-shift);
            if (r[i].id && r[i].id==h[j].id && delta<=(refine?1200:2600) &&
                abs(h[j].ms-r[i].ms)<=2600 && h[j].confidence>=0.25f) {
                float value=diagonal+1+fminf(6,r[i].length)*.28f+h[j].confidence
                            -delta*(refine?.0016f:.00045f);
                if (value>best) { best=value; direction=3; }
            }
            row[j+1]=best;
            diagonal=above;
            back[i*m+j]=(unsigned char)direction;
        }
    }
    int count=0;
    for (int i=0;i<n;i++) match[i]=-1;
    for (int i=n-1,j=m-1;i>=0 && j>=0;) {
        int d=back[i*m+j];
        if (d==3) { match[i]=j; count++; }
        if (d!=1) j--;
        if (d!=2) i--;
    }
    return count;
}

int AUWordFit(const AUFitWord *r,int n,const AUFitWord *h,int m,AUFitPoint *out) {
    if (!r || !h || !out || n<1 || n>4096 || m<1 || m>1024) return 0;
    memset(out,0,n*sizeof(*out));
    unsigned char *back=malloc((size_t)n*m);
    float *row=calloc(m+1,sizeof(*row));
    int *match=malloc(n*sizeof(int)), *delta=malloc(n*sizeof(int));
    int used=0;
    if (!back || !row || !match || !delta) goto done;
    if (path(r,n,h,m,0,0,match,back,row)<3) goto done;
    int k=0;
    for (int i=0;i<n;i++) if (match[i]>=0) delta[k++]=h[match[i]].ms-r[i].ms;
    qsort(delta,k,sizeof(int),compareInt);
    int median=delta[k/2];
    if (path(r,n,h,m,median,1,match,back,row)<3) goto done;
    // Require a cluster of distinct matching words, including a content word.
    for (int i=0;i<n;i++) {
        int longWord=0, distinct=0, first=0;
        k=0;
        for (int j=0;j<n;j++) {
            if (match[j]<0 || abs(r[j].ms-r[i].ms)>5000) continue;
            int d=h[match[j]].ms-r[j].ms;
            if (abs(d-median)>850) continue;
            if (!first) first=r[j].id;
            if (r[j].id!=first) distinct=1;
            if (r[j].length>=3) longWord=1;
            delta[k++]=d;
        }
        if (k<3 || !longWord || !distinct) continue;
        qsort(delta,k,sizeof(int),compareInt);
        int mid=delta[k/2], support=0;
        for (int j=0;j<k;j++) support+=abs(delta[j]-mid)<=380;
        if (support<3) continue;
        int d=match[i]>=0?h[match[i]].ms-r[i].ms:0;
        int direct=match[i]>=0 && abs(d-mid)<=420;
        out[i]=(AUFitPoint){direct?d:mid,(direct?1000:0)+support,direct?match[i]+1:0};
        used++;
    }
    // Interpolate between actual word matches, never through an instrumental gap.
    int prev=-1;
    for (int i=0;i<n;i++) {
        if (out[i].score>=1000) {
            if (prev>=0 && r[i].ms>r[prev].ms && r[i].ms-r[prev].ms<4500)
                for (int j=prev+1;j<i;j++) if (out[j].score)
                    out[j].offset=out[prev].offset+(int)lrint((double)(out[i].offset-out[prev].offset)*
                        (r[j].ms-r[prev].ms)/(r[i].ms-r[prev].ms));
            prev=i;
        }
    }
done:
    free(back); free(row); free(delta); free(match);
    return used;
}

int AUAfterHold(int estimate, int begin, int duration, int next, int remaining) {
    if (duration<=0 || duration>6000 || remaining<1 || estimate<begin) return estimate;
    int delay=begin+duration-estimate;
    if (next>0 && next<=estimate) return estimate;
    if (next>begin) {
        int room=next-estimate-remaining*90;
        if (room<delay) delay=room;
    }
    return estimate+(delay>0?delay:0);
}

void AULiveObserve(AULiveFit *fit,const AUFitWord *ref,const AUFitPoint *points,int n,double now) {
    int offsets[7], times[7], ids[7], count=0;
    for (int i=n-1;i>=0 && count<7;i--) {
        if (!points[i].heardIndex || !ref[i].id) continue;
        int time=ref[i].ms+points[i].offset;
        if (time>now || now-time>6500 || (count && time>=times[count-1])) continue;
        times[count]=time;
        ids[count]=ref[i].id;
        offsets[count++]=points[i].offset;
    }
    if (count<3 || times[0]<=fit->newest || now-times[0]>3000) return;
    int sorted[7];
    memcpy(sorted,offsets,count*sizeof(int));
    qsort(sorted,count,sizeof(int),compareInt);
    int median=sorted[count/2], support=0, distinct=0, oldest=times[0];
    if (abs(offsets[0]-median)>260) return;
    for (int i=0;i<count;i++) {
        if (abs(offsets[i]-median)>260) continue;
        if (ids[i]!=ids[0]) distinct=1;
        oldest=times[i];
        support++;
    }
    if (support<3 || !distinct || times[0]-oldest<900 || 2*support<=count) return;
    fit->newest=times[0];
    fit->target=abs(median)<90 ? 0 : fmax(-1200,fmin(1600,median));
}

// Slew instead of jumping to a new line or replaying a word. Media time
// stands still on pause. A discontinuity must drop the old song's estimate.
double AULiveAdvance(AULiveFit *fit,double now) {
    // The first frame has no previous one. Keep an estimate that came before it.
    double elapsed=fit->last>0 ? now-fit->last : 0;
    if (elapsed<-250 || elapsed>500) { *fit=(AULiveFit){0}; elapsed=0; }
    // The player's position can step back a few ms between two reports. That is not a seek.
    if (elapsed>=0) fit->last=now;
    // Words may arrive only with the final result of a window (AUWordAlign.m), so outlive one.
    if (now-fit->newest>18000) fit->target=0;
    double step=fmax(0,fmin(80,elapsed));
    fit->delay+=fmax(-.26*step,fmin(.50*step,fit->target-fit->delay));
    return now-fit->delay;
}
