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
        assert(out[4].heardIndex==0 && out[5].heardIndex==0);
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
    for (int i=0;i<16;i++) assert(out[i].heardIndex==i+1);
    // A held vowel delays only an estimated successor. Preserve pauses,
    // a known following onset, and a short gap to the next line.
    assert(AUAfterHold(20820,20520,460,22160,1)==20980);
    assert(AUAfterHold(34910,34850,460,36470,3)==35310);
    assert(AUAfterHold(21100,20520,460,22160,1)==21100);
    assert(AUAfterHold(700,300,1200,1200,2)==1020);
    assert(AUAfterHold(700,300,1200,650,2)==700);
    assert(AUAfterHold(700,300,0,1200,2)==700);
    // Replay a cold start, using a prefix only. Future and inferred words
    // cannot affect playback, and an isolated false match cannot drive it.
    AULiveFit live={0};
    for (int i=0;i<16;i++) out[i]=(AUFitPoint){600,1004,i+1};
    AULiveObserve(&live,ref,out,16,11400);
    assert(!live.target);
    AULiveAdvance(&live,11790);
    AULiveObserve(&live,ref,out,16,11800);
    assert(live.target==600);
    double previous=11790;
    for (int ms=11800;ms<=13500;ms+=10) {
        double clock=AULiveAdvance(&live,ms);
        assert(clock>=previous && clock<=ms);
        previous=clock;
    }
    assert(live.delay==600);
    assert(AULiveAdvance(&live,13500)==previous);
    // A position a few ms back is jitter. It must not drop the correction and skip words ahead.
    assert(AULiveAdvance(&live,13492)==12892 && live.delay==600 && live.target==600);
    AULiveAdvance(&live,13510);
    assert(live.delay==600);
    // An estimate from before the first frame survives it.
    AULiveFit early={0};
    AULiveObserve(&early,ref,out,16,11800);
    AULiveAdvance(&early,11810);
    assert(early.target==600 && early.delay==0);
    assert(AULiveAdvance(&live,800)==800 && !live.target);
    for (int i=0;i<16;i++) out[i].heardIndex=0;
    AULiveObserve(&live,ref,out,16,17000);
    assert(!live.target);
    for (int i=0;i<16;i++) out[i]=(AUFitPoint){-350,1004,i+1};
    AULiveAdvance(&live,17000);
    AULiveObserve(&live,ref,out,16,17000);
    assert(live.target==-350);
    for (int ms=17010;ms<=37000;ms+=10) AULiveAdvance(&live,ms);
    assert(!live.target && !live.delay);
    puts("word alignment and vocal holds OK");
}
