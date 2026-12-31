// Original Aura contributions © 2026 fuckmmw. See /NOTICE for the GPL v3 §7(b) attribution term.
#import "AUCaptions.h"
#import "AUVoice.h"
#import "Aura/Core/AUCore.h"
#import "Aura/Core/AUHost.h"
#import "Shared/Lyrics/Lyrics.h"
#import "Shared/Player/SpeedPitch.h"
#import <Speech/Speech.h>
#import <AVFoundation/AVFoundation.h>

// State is confined to the main queue. A separate serial reader feeds Speech
// from the existing output ring. The generation rejects late recognizer replies.
static NSString *track, *status;
static NSInteger language, lastPosition;
static double began, lastPoll, retryAt, taskStart, lastReply;
static NSUInteger generation;
static BOOL asking;
static SFSpeechRecognizer *recognizer;
static SFSpeechAudioBufferRecognitionRequest *request;
static SFSpeechRecognitionTask *task;
static dispatch_source_t pump;
static NSArray<SGKaraokeWord *> *previous;
static NSUInteger phrase;

NSString *AUCaptionStatus(void) {
    return status ?: @"Ожидание трека";
}

static void stopTask(void) {
    generation++;
    AUVoiceCaptionStop();
    if (pump) {
        dispatch_source_cancel(pump);
        pump = nil;
    }
    [task cancel];
    task = nil;
    request = nil;
    recognizer = nil;
    previous = nil;
}

static void clearCaption(void) {
    if (track) SGSetLiveCaption(track, nil);
    lastReply = 0;
}

// A partial result can revise its last words. Keep only the current phrase.
// The first pass can display a word only after the recognizer has heard it.
static void publish(SFTranscription *text) {
    NSArray<SFTranscriptionSegment *> *segments = text.segments;
    if (!segments.count || ![track isEqualToString:SGKaraokePlayingTrack()] || SGKaraokeLinesForTrack(track).count) return;
    NSInteger ms = SGKaraokePositionMs();
    if (ms < 0) return;
    NSUInteger first = ((segments.count - 1) / 8) * 8;
    for (NSUInteger i = first + 1; i < segments.count; i++) {
        SFTranscriptionSegment *before = segments[i - 1];
        if (segments[i].timestamp - before.timestamp - before.duration > 0.85) first = i;
    }
    NSMutableArray *words = [NSMutableArray array];
    BOOL changed = phrase != first;
    for (NSUInteger i = first; i < segments.count; i++) {
        NSString *word = [segments[i].substring stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (!word.length) continue;
        if (!changed && words.count < previous.count && [previous[words.count].text isEqualToString:word]) {
            [words addObject:previous[words.count]];
        } else {
            changed = YES;
            SGKaraokeWord *item = [SGKaraokeWord new];
            item.text = word;
            item.start = ms;
            item.end = ms + 160;
            [words addObject:item];
        }
    }
    if (!words.count || (!changed && previous.count == words.count)) return;
    previous = [words copy];
    phrase = first;
    SGLiveCaption *line = [SGLiveCaption new];
    line.words = previous;
    line.timing = SGKaraokeTimingWords;
    line.start = previous.firstObject.start;
    line.end = ms + 1600;
    lastReply = CACurrentMediaTime();
    SGSetLiveCaption(track, line);
}

static void beginTask(double now) {
    NSLocale *locale = language == 0 ? NSLocale.currentLocale :
        [NSLocale localeWithLocaleIdentifier:language == 1 ? @"ru-RU" : @"en-US"];
    recognizer = [[SFSpeechRecognizer alloc] initWithLocale:locale];
    if (!recognizer.supportsOnDeviceRecognition || !recognizer.available) {
        status = @"Локальное распознавание недоступно для выбранного языка";
        retryAt = now + 15;
        recognizer = nil;
        return;
    }
    taskStart = now;
    NSUInteger token = ++generation;
    request = [SFSpeechAudioBufferRecognitionRequest new];
    request.requiresOnDeviceRecognition = YES;
    request.shouldReportPartialResults = YES;
    task = [recognizer recognitionTaskWithRequest:request resultHandler:^(SFSpeechRecognitionResult *result, NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (generation != token) return;
            if (result) publish(result.bestTranscription);
            if (error || result.isFinal) {
                stopTask();
                retryAt = CACurrentMediaTime() + (error ? 3 : 0);
                status = error ? @"Пауза перед повторной попыткой" : @"Следующая фраза";
            }
        });
    }];
    if (!task) {
        stopTask();
        retryAt = now + 5;
        status = @"Не удалось начать распознавание";
        return;
    }
    status = @"Распознавание на устройстве";
    SFSpeechAudioBufferRecognitionRequest *sink = request;
    __block uint64_t cursor = AUVoiceCaptionStart();
    __block AVAudioFormat *format;
    static dispatch_queue_t reader;
    if (!reader) reader = dispatch_queue_create("aura.caption.reader", DISPATCH_QUEUE_SERIAL);
    pump = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, reader);
    dispatch_source_set_timer(pump, DISPATCH_TIME_NOW, 80 * NSEC_PER_MSEC, 8 * NSEC_PER_MSEC);
    dispatch_source_set_event_handler(pump, ^{
        @autoreleasepool {
            float samples[16384];
            double rate;
            NSUInteger count = AUVoiceCaptionRead(&cursor, samples, 16384, &rate);
            if (!count || !isfinite(rate) || rate < 8000 || rate > 192000) return;
            if (format && format.sampleRate != rate) {
                dispatch_async(dispatch_get_main_queue(), ^{ if (generation == token) stopTask(); });
                return;
            }
            if (!format) format = [[AVAudioFormat alloc] initStandardFormatWithSampleRate:rate channels:1];
            if (!format) return;
            AVAudioPCMBuffer *buffer = [[AVAudioPCMBuffer alloc] initWithPCMFormat:format frameCapacity:(AVAudioFrameCount)count];
            if (!buffer.floatChannelData) return;
            buffer.frameLength = (AVAudioFrameCount)count;
            memcpy(buffer.floatChannelData[0], samples, count * sizeof(float));
            [sink appendAudioPCMBuffer:buffer];
        }
    });
    dispatch_resume(pump);
}

void AUCaptionTick(BOOL enabled) {
    double now = CACurrentMediaTime();
    double elapsed = now - lastPoll;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationWillResignActiveNotification
            object:nil queue:nil usingBlock:^(NSNotification *note) {
                if (task) stopTask();
            }];
    });
    if (elapsed < 0.20) return;
    lastPoll = now;
    enabled = enabled && AUEnabled(AUCaptionKey);
    NSString *current = enabled ? SGKaraokePlayingTrack() : nil;
    NSInteger choice = AUInteger(AUCaptionLanguage, 0);
    if (choice != language || ![current isEqualToString:track]) {
        if (track) { stopTask(); clearCaption(); }
        track = [current copy];
        language = choice;
        began = now;
        retryAt = 0;
        lastPosition = -1;
    }
    if (!track.length) { status = enabled ? @"Ожидание трека" : @"Выключено"; return; }
    if (SGKaraokeLinesForTrack(track).count) {
        if (task || lastReply) { stopTask(); clearCaption(); }
        status = @"Есть готовый текст";
        return;
    }
    NSInteger ms = SGKaraokePositionMs();
    if (lastPosition >= 0 && ms >= 0 && fabs(ms - lastPosition - elapsed * 1000 * SGPlayerSpeed()) > 850) {
        stopTask();
        clearCaption();
        retryAt = 0;
    }
    lastPosition = ms;
    if (ms < 0 || AUHostPaused() || UIApplication.sharedApplication.applicationState != UIApplicationStateActive) {
        if (task) stopTask();
        status = @"Пауза";
        return;
    }
    // The animation fades during a break. Keep availability so the player stays open.
    if (task && now - taskStart >= 50) stopTask();
    if (task || now < retryAt || asking) return;
    if (now - began < 2 || (SGKaraokeLooking(track) && now - began < 10)) {
        status = @"Поиск готового текста";
        return;
    }
    if (!AUVoiceInstalled()) { status = @"Аудиопоток недоступен"; return; }
    NSString *reason = [NSBundle.mainBundle objectForInfoDictionaryKey:@"NSSpeechRecognitionUsageDescription"];
    if (![reason isKindOfClass:NSString.class] || !reason.length) {
        status = @"В IPA нет описания разрешения на распознавание";
        return;
    }
    SFSpeechRecognizerAuthorizationStatus auth = SFSpeechRecognizer.authorizationStatus;
    if (auth == SFSpeechRecognizerAuthorizationStatusNotDetermined) {
        asking = YES;
        [SFSpeechRecognizer requestAuthorization:^(SFSpeechRecognizerAuthorizationStatus answer) {
            dispatch_async(dispatch_get_main_queue(), ^{ asking = NO; });
        }];
        return;
    }
    if (auth != SFSpeechRecognizerAuthorizationStatusAuthorized) {
        status = @"Разрешите распознавание речи в настройках iOS";
        return;
    }
    beginTask(now);
}
