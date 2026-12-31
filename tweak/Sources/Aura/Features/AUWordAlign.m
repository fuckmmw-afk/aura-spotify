// Original Aura contributions © 2026 fuckmmw. See /NOTICE for the GPL v3 §7(b) attribution term.
#import "AUWordAlign.h"
#import "AUWordFit.h"
#import "AUVoice.h"
#import "AUCaptions.h"
#import "Aura/Core/AUCore.h"
#import "Aura/Core/AUHost.h"
#import "Shared/Lyrics/Lyrics.h"
#import "Shared/Lossless/SGLosslessStore.h"
#import "Shared/Player/SpeedPitch.h"
#import <Speech/Speech.h>
#import <objc/runtime.h>
#import <stdatomic.h>
#import <AVFoundation/AVFoundation.h>

// All state except PCM reads and cache I/O lives on the main queue.
static char vocalTimingKey;
static AULiveFit liveFit;
static double lastSnapshot;
static BOOL snapshotDirty;
static NSString *song, *key, *message, *localPath;
static NSArray<SGKaraokeLine *> *original, *prepared;
static NSArray<SGKaraokeWord *> *words;
static NSArray<NSString *> *tokens;
static NSMutableDictionary *points;
static dispatch_queue_t storage, reader;
static NSUInteger epoch, generation, matched;
static BOOL complete;
static NSInteger language, lastPosition;
static double nextPoll, retry, began, lastPoll, lastFit, fileOffset, pendingOffset, streamSpeed;
static BOOL asking, loading, localDone;
// Speech times a word only in a final result (or at the end of a batch) on many systems. Such a
// system gets short requests, or nothing would be aligned before a 45 s request ends.
static BOOL untimedPartials;
static NSUInteger untimedCount;
static double endedAt, streamBase, loadedDelay, loadedLatency;
static uint64_t resumeCursor, endCursor;
static NSDictionary *previousSegments;
static SFSpeechRecognizer *engine;
static SFSpeechAudioBufferRecognitionRequest *request;
static SFSpeechRecognitionTask *task;
static dispatch_source_t pump;
static _Atomic uint64_t readCursor;   // the pump's, written on its queue

static NSString *normalize(NSString *s) {
    NSString *lower = [s.lowercaseString stringByReplacingOccurrencesOfString:@"ё" withString:@"е"];
    return [[lower componentsSeparatedByCharactersInSet:NSCharacterSet.alphanumericCharacterSet.invertedSet] componentsJoinedByString:@""];
}

static NSURL *folder(void) {
    return [[NSFileManager.defaultManager URLsForDirectory:NSCachesDirectory inDomains:NSUserDomainMask].firstObject
            URLByAppendingPathComponent:@"AuraWordTimes-v4" isDirectory:YES];
}

static void save(void) {
    NSString *name = key;
    NSDictionary *snapshot = points.copy;
    dispatch_async(storage, ^{
        NSFileManager *fm = NSFileManager.defaultManager;
        NSURL *dir = folder();
        [fm createDirectoryAtURL:dir withIntermediateDirectories:YES attributes:nil error:nil];
        [snapshot writeToURL:[dir URLByAppendingPathComponent:name] atomically:YES];
        NSArray *files = [fm contentsOfDirectoryAtURL:dir includingPropertiesForKeys:@[NSURLContentModificationDateKey] options:0 error:nil];
        if (files.count <= 400) return;
        files = [files sortedArrayUsingComparator:^NSComparisonResult(NSURL *a, NSURL *b) {
            NSDate *x=nil, *y=nil;
            [a getResourceValue:&x forKey:NSURLContentModificationDateKey error:nil];
            [b getResourceValue:&y forKey:NSURLContentModificationDateKey error:nil];
            return [x compare:y];
        }];
        for (NSUInteger i=0; i<files.count-400; i++) [fm removeItemAtURL:files[i] error:nil];
    });
}

// Never mutate Spotify's lyrics or reuse the syllable estimates on a corrected line.
static void rebuild(void) {
    NSMutableArray *out = original.mutableCopy;
    NSUInteger cursor=0;
    matched=0;
    for (NSUInteger i=0;i<original.count;i++) {
        SGKaraokeLine *line=original[i];
        if (line.timing==SGKaraokeTimingNone || !line.words.count) continue;
        NSUInteger base=cursor;
        cursor+=line.words.count;
        // A nearby line can have a very different error. Only use direct
        // matches in this line as anchors, independent of recognition batches.
        NSMutableArray<NSNumber *> *anchors=[NSMutableArray array];
        for (NSUInteger j=base;j<cursor;j++) {
            NSArray *point=points[@(j).stringValue];
            if ([point[1] intValue]>=1000) [anchors addObject:@(j)];
        }
        if (anchors.count<MIN(2u,line.words.count)) continue;
        NSMutableArray<SGKaraokeWord *> *copy=[NSMutableArray array];
        NSUInteger k=0;
        NSInteger carry=0;
        for (NSUInteger j=base;j<cursor;j++) {
            SGKaraokeWord *item=words[j], *w=[SGKaraokeWord new];
            while (k+1<anchors.count && anchors[k+1].unsignedIntegerValue<=j) k++;
            NSUInteger left=anchors[k].unsignedIntegerValue;
            NSUInteger right=anchors[MIN(k+1,anchors.count-1)].unsignedIntegerValue;
            NSInteger d=[points[@(left).stringValue][0] integerValue];
            if (j>left && right>left && words[right].start>words[left].start) {
                double fraction=(double)(item.start-words[left].start)/(words[right].start-words[left].start);
                d+=lrint(MAX(0,MIN(1,fraction))*([points[@(right).stringValue][0] integerValue]-d));
            }
            w.text=item.text;
            w.joined=item.joined;
            w.start=MAX(0,item.start+d);
            if (j==left) carry=0;
            if (j==left+1) {
                NSInteger next=right>left ? words[right].start+[points[@(right).stringValue][0] integerValue]
                    : (i+1<original.count ? original[i+1].start : 0);
                NSInteger remaining=(right>left ? right : cursor)-j;
                NSInteger onset=AUAfterHold((int)w.start,(int)copy.lastObject.start,
                                     [points[@(left).stringValue][2] intValue],(int)next,(int)remaining);
                carry=onset-w.start;
            }
            w.start+=carry;
            if (copy.count) {
                // Reject conflicting anchors instead of stacking words 1 ms apart.
                NSInteger spacing=item.start-words[j-1].start;
                if (w.start-copy.lastObject.start<MAX(1,MIN(85,spacing/2))) break;
                copy.lastObject.end=MIN(copy.lastObject.end,w.start);
            }
            NSInteger duration=j==left ? [points[@(j).stringValue][2] integerValue] : 0;
            w.end=duration>0 ? w.start+duration : MAX(w.start+1,item.end+d+carry);
            [copy addObject:w];
        }
        if (copy.count!=line.words.count) continue;
        SGKaraokeLine *updated=line.copy;
        updated.words=copy;
        updated.start=copy.firstObject.start;
        updated.end=copy.lastObject.end;
        updated.timing=SGKaraokeTimingWords;
        objc_setAssociatedObject(updated,&vocalTimingKey,@YES,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        out[i]=updated;

    }
    // A shifted line must never hide an adjacent line with no evidence.
    for (NSUInteger i=1;i<out.count;i++) {
        SGKaraokeLine *left=out[i-1], *right=out[i];
        if (right.start>left.start || original[i].start<=original[i-1].start) continue;
        if (left!=original[i-1]) out[i-1]=original[i-1];
        if (right!=original[i]) out[i]=original[i];
        if (i>1) i-=2;
    }
    matched=0;
    cursor=0;
    for (NSUInteger i=0;i<original.count;i++) {
        if (original[i].timing==SGKaraokeTimingNone) continue;
        for (NSUInteger j=0;j<original[i].words.count;j++,cursor++)
            if (out[i]!=original[i] && [points[@(cursor).stringValue][1] intValue]>=1000) {
                matched++;
            }
    }
    prepared=matched ? out.copy : nil;
    // Punctuation is never recognized, and some words never are. Do not listen forever for them.
    NSUInteger spoken=0, sure=0;
    for (NSUInteger i=0;i<words.count;i++) {
        if (!tokens[i].length) continue;
        spoken++;
        sure+=[points[@(i).stringValue][1] intValue]>=1100;
    }
    complete=spoken && sure*100>=spoken*85;
}

BOOL AUHasVocalTiming(id line) {
    return objc_getAssociatedObject(line,&vocalTimingKey)!=nil;
}

NSArray *AUAlignedLines(NSString *track, NSArray *source) {
    return prepared && source==original && [song isEqualToString:track] ? prepared : source;
}

static void align(SFTranscription *text, double origin, double speed, BOOL final, BOOL local) {
    if (text.segments.count<3 || !words.count) return;
    double now=CACurrentMediaTime();
    if (!final && now-lastFit<.12) return;
    lastFit=now;
    if (!final && !local) {
        BOOL timed=NO;
        for (SFTranscriptionSegment *segment in text.segments) if (segment.duration>0) { timed=YES; break; }
        if (timed) { untimedPartials=NO; untimedCount=0; }
        else {
            if (now-began>5 && ++untimedCount>=4) untimedPartials=YES;
            return;
        }
    }
    NSUInteger n=words.count, m=MIN(text.segments.count,1024u);
    AUFitWord *ref=calloc(n,sizeof(*ref)), *heard=calloc(m,sizeof(*heard));
    AUFitPoint *result=calloc(n,sizeof(*result));
    if (ref && heard && result) {
        NSMutableDictionary *ids=[NSMutableDictionary dictionary];
        for (NSUInteger i=0;i<n;i++) {
            NSString *w=tokens[i];
            if (w.length && !ids[w]) ids[w]=@(ids.count+1);
            ref[i]=(AUFitWord){[ids[w] intValue],(int)words[i].start,(int)w.length,1};
        }
        NSUInteger count=0;
        int durations[1024]={0};
        NSMutableDictionary *seen=[NSMutableDictionary dictionary];
        for (NSUInteger i=0;i<m;i++) {
            SFTranscriptionSegment *segment=text.segments[i];
            if (!isfinite(segment.duration) || segment.duration<=0 || !isfinite(segment.timestamp) || segment.timestamp<0) continue;
            NSString *w=normalize(segment.substring);
            int ms=(int)lrint(origin+segment.timestamp*1000*speed);
            NSString *identifier=[NSString stringWithFormat:@"%lu-%@",(unsigned long)i,w];
            seen[identifier]=@(ms);
            float confidence=segment.confidence;
            // Some partial transcriptions report zero confidence. Only admit
            // such a word after two stable observations in the same request.
            NSNumber *prior=previousSegments[identifier];
            if (!final && confidence==0 && prior && abs(prior.intValue-ms)<80) confidence=.35f;
            double duration=segment.duration*1000*speed;
            if (duration>0 && duration<=6000) durations[count]=(int)lrint(duration);
            heard[count++]=(AUFitWord){[ids[w] intValue],ms,(int)w.length,confidence};
        }
        previousSegments=seen;
        BOOL changed=NO;
        // Restrict the dynamic program to this audio window, even on long tracks.
        NSUInteger lo=0, hi=n;
        if (count) {
            while (lo<hi && ref[lo].ms<heard[0].ms-7800) lo++;
            while (hi>lo && ref[hi-1].ms>heard[count-1].ms+7800) hi--;
        }
        if (count && hi>lo && AUWordFit(ref+lo,(int)(hi-lo),heard,(int)count,result+lo)) {
            if (!local && [song isEqualToString:SGKaraokePlayingTrack()]) {
                NSInteger position=SGKaraokePositionMs();
                if (position>=0) position-=lrint(loadedDelay);
                if (position>=0) AULiveObserve(&liveFit,ref+lo,result+lo,(int)(hi-lo),position);
            }
            for (NSUInteger i=0;i<n;i++) {
                if (!result[i].score) continue;
                NSString *idx=@(i).stringValue;
                int score=result[i].score+(final?100:0);
                NSArray *old=points[idx];
                if (old && [old[1] intValue]>=score) continue;
                int duration=result[i].heardIndex ? durations[result[i].heardIndex-1] : 0;
                points[idx]=@[@(result[i].offset),@(score),@(duration)];
                changed=YES;
            }
        }
        if (changed) snapshotDirty=YES;
    }
    free(ref); free(heard); free(result);
}

static void stop(void) {
    generation++; previousSegments=nil;
    if (pump) { dispatch_source_cancel(pump); pump=nil; }
    [task cancel]; task=nil; request=nil; engine=nil;
    endedAt=0; resumeCursor=0; endCursor=0;
}

static void loadSong(NSString *track, NSArray *source) {
    stop();
    if (snapshotDirty) { save(); snapshotDirty=NO; }
    liveFit=(AULiveFit){0};
    NSUInteger ticket=++epoch;
    song=track; original=source; prepared=nil; words=nil; tokens=nil;
    points=[NSMutableDictionary dictionary]; matched=0; complete=NO;
    lastPosition=-1; retry=0; loading=NO; localPath=nil; localDone=NO; fileOffset=0;
    if (!source.count) return;
    NSMutableArray *list=[NSMutableArray array], *strings=[NSMutableArray array];
    // Times are kept as the display's clock reads when a word is heard, so they hold for one delay
    // setting and one route.
    NSMutableString *signature=[NSMutableString stringWithFormat:@"%@/%ld/%.0f/%.0f",track,(long)language,
                                loadedDelay,round(loadedLatency/50)];
    for (SGKaraokeLine *line in original) {
        if (line.timing==SGKaraokeTimingNone) continue;
        [signature appendFormat:@"|%ld:%ld:%lu",(long)line.start,(long)line.end,(unsigned long)line.timing];
        for (SGKaraokeWord *word in line.words) {
            [list addObject:word];
            [strings addObject:normalize(word.text) ?: @""];
            [signature appendFormat:@"/%ld:%ld:%@:%d",(long)word.start,(long)word.end,word.text,word.joined];
            if (list.count>4096) return;
        }
    }
    if (list.count<3) return;
    words=list.copy; tokens=strings.copy;
    NSString *name=AUSHA1(signature), *uri=AUHostTrackURI();
    key=name; loading=YES;
    dispatch_async(storage, ^{
        NSDictionary *stored=[NSDictionary dictionaryWithContentsOfURL:[folder() URLByAppendingPathComponent:name]];
        // Only a previously verified local recording. No title-only matches.
        NSString *file=uri.length ? SGLosslessStoreFile(uri,@"",0) : nil;
        dispatch_async(dispatch_get_main_queue(), ^{
            if (ticket!=epoch) return;
            loading=NO; localPath=file;
            for (NSString *idx in stored) {
                NSArray *p=stored[idx];
                if ([p isKindOfClass:NSArray.class] && p.count==3 && [p[2] isKindOfClass:NSNumber.class] && [p[2] doubleValue]>=0 && [p[2] doubleValue]<=6000 && [p[0] isKindOfClass:NSNumber.class] &&
                    [p[1] isKindOfClass:NSNumber.class] && fabs([p[0] doubleValue])<=2600) points[idx]=p;
            }
            rebuild();
        });
    });
}

// The live phase is independent of cached per-word corrections. Only
// advance the visible clock, never move the PCM reader or the saved hits.
double AUAlignPlaybackTime(NSString *track, double ms) {
    if (![song isEqualToString:track]) return ms;
    return AULiveAdvance(&liveFit,ms);
}

void AUAlignForget(void) {
    loadSong(nil,nil);
    if (storage) dispatch_async(storage, ^{
        NSURL *dir=folder();
        [NSFileManager.defaultManager removeItemAtURL:dir error:nil];
    });
}

NSString *AUAlignStatus(void) {
    return [NSString stringWithFormat:@"%@ · %lu/%lu · %+.0f мс · вывод %.0f мс%@",message ?: @"Ожидание",(unsigned long)matched,(unsigned long)words.count,
            liveFit.delay,AUVoiceLatencyMs(),untimedPartials ? @" · по фразам" : @""];
}

// Feed a verified file in bounded chunks. Audio stays in RAM and only offsets
// go to disk. The next request overlaps the previous one at the boundary.
static void feedFile(NSString *path, double offset, SFSpeechAudioBufferRecognitionRequest *sink,
                     NSUInteger ticket) {
    dispatch_async(reader, ^{
        AVAudioFile *file=[[AVAudioFile alloc] initForReading:[NSURL fileURLWithPath:path] error:nil];
        AVAudioFormat *format=file.processingFormat;
        double rate=format.sampleRate;
        AVAudioFramePosition start=llround(offset*rate/1000);
        if (!file || rate<8000 || rate>192000 || start>=file.length) {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (ticket==generation) { stop(); localPath=nil; }
            });
            return;
        }
        file.framePosition=start;
        AVAudioFramePosition end=MIN(file.length,start+(AVAudioFramePosition)(rate*42));
        while (file.framePosition<end) {
            @autoreleasepool {
                AVAudioFrameCount size=(AVAudioFrameCount)MIN(8192,end-file.framePosition);
                AVAudioPCMBuffer *buf=[[AVAudioPCMBuffer alloc] initWithPCMFormat:format frameCapacity:size];
                if (!buf || ![file readIntoBuffer:buf frameCount:size error:nil] || !buf.frameLength) break;
                [sink appendAudioPCMBuffer:buf];
            }
        }
        BOOL last=file.framePosition>=file.length;
        BOOL failed=file.framePosition<end;
        dispatch_async(dispatch_get_main_queue(), ^{
            if (ticket!=generation) return;
            if (failed) { stop(); localPath=nil; return; }
            pendingOffset=last ? -1 : offset+39000;
            [sink endAudio];
        });
    });
}

static void begin(double now, double ms, double speed) {
    BOOL local=localPath.length && !localDone;
    // What is rendered now is heard later, by the buffer and the route's latency (150 ms and more over
    // Bluetooth, two seconds over AirPlay). Stamped with the position of now, every word was early by that.
    uint64_t from=0;
    if (!local) {
        from=AUVoiceAlignmentCursor();
        // Take up the word the last request was cut in, while the ring still has it.
        if (resumeCursor && resumeCursor<=from && from-resumeCursor<48000) from=resumeCursor;
        double heard=AUVoiceSampleHeard(from);
        if (heard<=0) return;
        ms+=(heard-now)*1000*speed;
    }
    resumeCursor=0;
    NSString *code=language==1 ? @"ru-RU" : language==2 ? @"en-US" : nil;
    if (!code && tokens.count) {
        NSUInteger cyr=0, latin=0;
        for (NSString *w in tokens) if (w.length) {
            unichar c=[w characterAtIndex:0];
            cyr+=c>=0x400 && c<=0x52f;
            latin+=c>='a' && c<='z';
        }
        if (cyr>latin) code=@"ru-RU";
        else if (latin && cyr) code=@"en-US";
    }
    engine=[[SFSpeechRecognizer alloc] initWithLocale:code ? [NSLocale localeWithLocaleIdentifier:code] : NSLocale.currentLocale];
    if (!engine.supportsOnDeviceRecognition || !engine.available) {
        message=@"Для этого языка нет локального распознавания"; retry=now+15; engine=nil; return;
    }
    double origin=local ? fileOffset : ms;
    NSMutableOrderedSet *hints=[NSMutableOrderedSet orderedSet];
    // Keep short function words and their neighbours together. Do not lose
    // the order of a phrase by passing a bag of unique long words to Speech.
    NSMutableArray<NSString *> *phrase=[NSMutableArray array];
    double lastEnd=-INFINITY;
    for (NSUInteger i=0;i<words.count && hints.count<90;i++) {
        if (words[i].start<origin-2600 || words[i].start>=origin+48000 || !tokens[i].length) continue;
        if (phrase.count && (words[i].start-lastEnd>600 || phrase.count>=4)) {
            [hints addObject:[phrase componentsJoinedByString:@" "]];
            [phrase removeAllObjects];
        }
        if (tokens[i].length<=40) [phrase addObject:tokens[i]];
        lastEnd=words[i].end;
    }
    if (phrase.count) [hints addObject:[phrase componentsJoinedByString:@" "]];
    request=[SFSpeechAudioBufferRecognitionRequest new];
    request.contextualStrings=hints.array;
    request.requiresOnDeviceRecognition=YES;
    request.shouldReportPartialResults=!local;
    NSUInteger ticket=++generation;
    began=now; lastFit=0; untimedCount=0; streamSpeed=speed; pendingOffset=fileOffset;
    message=local ? @"Предварительный анализ файла" : @"Сопоставление слов";
    task=[engine recognitionTaskWithRequest:request resultHandler:^(SFSpeechRecognitionResult *response, NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (ticket!=generation) return;
            if (response) align(response.bestTranscription,origin,local?1:speed,response.isFinal,local);
            if (error || response.isFinal) {
                uint64_t resume=error ? 0 : endCursor;
                stop();
                resumeCursor=resume;
                if (local && error) localPath=nil;
                if (local && !error) {
                    if (pendingOffset<0) localDone=YES;
                    else if (pendingOffset>fileOffset) fileOffset=pendingOffset;
                    else localPath=nil;
                }
                retry=CACurrentMediaTime()+(error?3:0);
                if (error) message=@"Повтор через 3 с";
            }
        });
    }];
    if (!task) { stop(); retry=now+5; return; }
    if (local) { feedFile(localPath,origin,request,ticket); return; }
    SFSpeechAudioBufferRecognitionRequest *sink=request;
    __block uint64_t cursor=from;
    __block AVAudioFormat *format;
    pump=dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER,0,0,reader);
    dispatch_source_set_timer(pump,DISPATCH_TIME_NOW,30*NSEC_PER_MSEC,3*NSEC_PER_MSEC);
    dispatch_source_set_event_handler(pump, ^{
        @autoreleasepool {
            float samples[16384];
            double rate=0;
            uint64_t before=cursor;
            NSUInteger count=AUVoiceCaptionRead(&cursor,samples,16384,&rate);
            if (cursor-before!=count || (count && (!isfinite(rate) || rate<8000 || rate>192000 ||
                (format && format.sampleRate!=rate)))) {
                dispatch_async(dispatch_get_main_queue(), ^{ if (ticket==generation) stop(); });
                return;
            }
            if (!count) return;
            if (!format) format=[[AVAudioFormat alloc] initStandardFormatWithSampleRate:rate channels:1];
            if (!format) return;
            AVAudioPCMBuffer *buf=[[AVAudioPCMBuffer alloc] initWithPCMFormat:format frameCapacity:(AVAudioFrameCount)count];
            if (!buf.floatChannelData) return;
            buf.frameLength=(AVAudioFrameCount)count;
            memcpy(buf.floatChannelData[0],samples,count*sizeof(float));
            [sink appendAudioPCMBuffer:buf];
            atomic_store(&readCursor,cursor);
        }
    });
    dispatch_resume(pump);
}

void AUAlignTick(BOOL wanted) {
    double now=CACurrentMediaTime();
    if (now<nextPoll) return;
    nextPoll=now+.10;
    if (snapshotDirty && (!task || now-lastSnapshot>=1.2)) {
        rebuild(); save(); lastSnapshot=now; snapshotDirty=NO;
    }
    if (!wanted) {
        liveFit=(AULiveFit){0};
        if (task) stop();
        if (song && !AUEnabled(AUAlignKey)) loadSong(nil,nil);
        return;
    }
    if (!storage) {
        storage=dispatch_queue_create("aura.word.cache",DISPATCH_QUEUE_SERIAL);
        reader=dispatch_queue_create("aura.word.pcm",DISPATCH_QUEUE_SERIAL);
        // Earlier versions kept times without the output's latency.
        dispatch_async(storage, ^{
            for (NSString *old in @[@"AuraWordTimes-v1",@"AuraWordTimes-v2",@"AuraWordTimes-v3"])
                [NSFileManager.defaultManager removeItemAtURL:[folder().URLByDeletingLastPathComponent URLByAppendingPathComponent:old] error:nil];
        });
    }
    BOOL enabled=AUEnabled(AUAlignKey);
    NSString *track=enabled ? SGKaraokePlayingTrack() : nil;
    NSArray *source=track.length ? SGKaraokeLinesForTrack(track) : nil;
    NSInteger choice=AUInteger(AUCaptionLanguage,0);
    double delay=SGKaraokeDelayMs(), latency=AUVoiceLatencyMs();
    if (source!=original || !(song==track || [track isEqualToString:song]) || choice!=language ||
        delay!=loadedDelay || fabs(latency-loadedLatency)>60) {
        language=choice; loadedDelay=delay; loadedLatency=latency;
        loadSong(track,source);
    }
    if (!enabled || !source.count) { message=enabled ? @"Нет готового текста" : @"Выключено"; return; }
    BOOL local=localPath.length && !localDone;
    NSInteger ms=SGKaraokePositionMs();
    double speed=SGPlayerSpeed();
    if (!local && ((task && fabs(speed-streamSpeed)>.001) ||
        (lastPosition>=0 && fabs(ms-lastPosition-(now-lastPoll)*1000*speed)>500))) {
        liveFit=(AULiveFit){0};
        stop();
    }
    // A stall or a short seek also breaks the tie between the samples and the song.
    if (task && !local && ms>=0 && fabs(ms-now*1000*speed-streamBase)>250) stop();
    lastPosition=ms; lastPoll=now;
    if (loading || !words.count || (!local && (ms<0 || AUHostPaused() || !AUVoiceHearing())) ||
        UIApplication.sharedApplication.applicationState!=UIApplicationStateActive) {
        stop();
        message=matched ? @"Тайминги из кеша" : @"Ожидание";
        return;
    }
    if (task && now-began>55) { stop(); if (local) localPath=nil; return; }
    if (task && endedAt && now-endedAt>6) { stop(); return; }
    if (task && !local && now-began>=(untimedPartials ? 11 : 45) && pump) {
        endedAt=now;
        dispatch_source_cancel(pump); pump=nil;
        SFSpeechAudioBufferRecognitionRequest *sink=request;
        NSUInteger ticket=generation;
        dispatch_async(reader, ^{
            [sink endAudio];
            uint64_t end=atomic_load(&readCursor);
            dispatch_async(dispatch_get_main_queue(), ^{
                if (ticket==generation) endCursor=end>24000 ? end-24000 : 0;
            });
        });
    }
    if (task || now<retry || asking) return;
    if (complete) { message=@"Тайминги готовы"; return; }
    NSString *reason=[NSBundle.mainBundle objectForInfoDictionaryKey:@"NSSpeechRecognitionUsageDescription"];
    if (![reason isKindOfClass:NSString.class] || !reason.length) {
        message=@"В IPA нет разрешения Speech"; return;
    }
    SFSpeechRecognizerAuthorizationStatus auth=SFSpeechRecognizer.authorizationStatus;
    if (auth==SFSpeechRecognizerAuthorizationStatusNotDetermined) {
        asking=YES;
        [SFSpeechRecognizer requestAuthorization:^(SFSpeechRecognizerAuthorizationStatus value) {
            dispatch_async(dispatch_get_main_queue(), ^{ asking=NO; });
        }];
        return;
    }
    if (auth!=SFSpeechRecognizerAuthorizationStatusAuthorized) { message=@"Разрешите распознавание речи в iOS"; return; }
    streamBase=ms-now*1000*speed;
    begin(now,ms-delay,speed);
}
