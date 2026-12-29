// cc -std=c11 harness/ear/word-fit.c tweak/Sources/Aura/Features/AUWordFit.c -lm -o /tmp/word-fit
#include "../../tweak/Sources/Aura/Features/AUWordFit.h"
#include <assert.h>
#include <stdio.h>
#include <stdlib.h>

int main(void) {
    AUFitWord ref[16], heard[16];
    AUFitPoint out[16];
    for (int i=0;i<16;i++) ref[i]=(AUFitWord){i+1,10000+i*400,4,1};
    for (int shift=-2000;shift<=2000;shift+=100) {
        for (int i=0;i<16;i++) {
            heard[i]=ref[i];
            heard[i].ms+=shift;
        }
        heard[4].id=0; heard[5].confidence=0; heard[8].id=99;
        assert(AUWordFit(ref,16,heard,16,out)==16);
        for (int i=0;i<16;i++) assert(out[i].offset==shift);
        assert(out[4].score<1000 && out[5].score<1000 && out[6].score>=1000);
    }
    assert(!AUWordFit(ref,16,heard,2,out));
    for (int i=0;i<16;i++) heard[i].ms+=3000;
    assert(!AUWordFit(ref,16,heard,16,out));
    for (int i=0;i<16;i++) {
        heard[i]=ref[i];
        ref[i].id=heard[i].id=1;
    }
    assert(!AUWordFit(ref,16,heard,16,out));
    for (int i=0;i<16;i++) {
        ref[i].id=heard[i].id=i%4+1;
        heard[i].ms+=1100;
    }
    assert(AUWordFit(ref,16,heard,16,out)==16);
    for (int i=0;i<16;i++) assert(out[i].offset==1100);
    for (int i=0;i<16;i++) {
        ref[i].id=heard[i].id=i+1;
        heard[i].ms=ref[i].ms+800+i*25;
    }
    assert(AUWordFit(ref,16,heard,16,out)==16);
    for (int i=0;i<16;i++) assert(out[i].offset==800+i*25);
    puts("word alignment OK");
}
