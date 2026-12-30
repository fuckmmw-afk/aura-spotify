#include "../../tweak/Sources/Aura/UI/AUWordPace.h"
#include <assert.h>
#include <stdio.h>
#include <string.h>

static void check(double *times, unsigned *letters, size_t count, double end, double next, bool repair) {
    double before[16];
    memcpy(before,times,count*sizeof(double));
    assert(AUWordPace(times,letters,count,end,next)==repair);
    assert(times[0]==before[0]);
    if (!repair) { assert(!memcmp(times,before,count*sizeof(double))); return; }
    for (size_t i=1;i<count;i++) assert(times[i]-times[i-1]>100 && times[i]<next);
    printf("start %.0f, last %.0f -> %.0f, next %.0f\n",times[0],before[count-1],times[count-1],next);
}
int main(void) {
    check((double[]){14500,14630,14700,14770,14870,14900,15100,15230},
          (unsigned[]){9,5,4,5,2,4,2,4},8,15900,18770,true);
    check((double[]){36470,36500,36530,36630,37030,37200,37400,37730,38100,38330},
          (unsigned[]){3,2,4,8,3,3,5,3,3,5},10,38570,39930,true);
    unsigned lengths[]={3,4,4,5,6};
    check((double[]){0,240,510,900,1150},lengths,5,1600,1800,false);
    check((double[]){0,100,200,300,400},lengths,5,550,650,false);
    check((double[]){0,100,200,300,400},lengths,5,700,11000,false);
    check((double[]){0,100,200,300,400},lengths,5,700,NAN,false);
    check((double[]){0,100,200,300,400},lengths,5,700,0,false);
}
