#import <Cocoa/Cocoa.h>
#import <CoreAudio/CoreAudio.h>
#import <AVFoundation/AVFoundation.h>
#include <stdatomic.h>
#include <signal.h>
#include "filter.h"

static NSString *const studioUID = @"com.apurva.studio-lav.input";
static NSString *const lavPrefix = @"AppleUSBAudioEngine:DCMT Technology:USB Lavalier Microphone:";
static AudioDeviceID lav, cable, studio;
static AudioDeviceIOProcID reader, writer;
static volatile sig_atomic_t quitting;
static void finish(int sig) { (void)sig; quitting = 1; }

static BOOL readProp(AudioObjectID obj, UInt32 selector, UInt32 scope, void *v, UInt32 bytes) {
    AudioObjectPropertyAddress addr = {selector, scope, 0};
    return AudioObjectGetPropertyData(obj, &addr, 0, NULL, &bytes, v) == noErr;
}
static NSString *uid(AudioDeviceID d) {
    CFStringRef s = NULL;
    readProp(d, kAudioDevicePropertyDeviceUID, kAudioObjectPropertyScopeGlobal, &s, sizeof(s));
    return CFBridgingRelease(s);
}
static BOOL validFormat(AudioDeviceID d, UInt32 scope, unsigned channels) {
    AudioStreamBasicDescription f = {0};
    return readProp(d, kAudioDevicePropertyStreamFormat, scope, &f, sizeof(f))
        && f.mSampleRate == 48000 && f.mFormatID == kAudioFormatLinearPCM
        && (f.mFormatFlags & kAudioFormatFlagIsFloat) && f.mBitsPerChannel == 32
        && f.mChannelsPerFrame == channels;
}

// The USB device and BlackHole have independent clocks. A short FIFO with
// gently varying read speed keeps them aligned without dropping whole blocks.
#define CAP 32768
static float fifo[CAP];
static _Atomic uint64_t head, tail, sent;
static double phaseOffset;
static Filter hp;
static OSStatus capture(AudioDeviceID d, const AudioTimeStamp *now,
    const AudioBufferList *in, const AudioTimeStamp *it, AudioBufferList *out,
    const AudioTimeStamp *ot, void *ctx) {
    (void)d;(void)now;(void)it;(void)out;(void)ot;(void)ctx;
    if (!in || !in->mNumberBuffers) return noErr;
    AudioBuffer b = in->mBuffers[0];
    if (!b.mData || b.mNumberChannels != 1) return noErr;
    uint64_t h = head, t = tail;
    for (unsigned i=0; i<b.mDataByteSize/sizeof(float) && h-t<CAP; i++) {
        fifo[h++ % CAP] = process(&hp, ((float *)b.mData)[i]);
    }
    head = h;
    return noErr;
}
static OSStatus play(AudioDeviceID d, const AudioTimeStamp *now,
    const AudioBufferList *in, const AudioTimeStamp *it, AudioBufferList *out,
    const AudioTimeStamp *ot, void *ctx) {
    (void)d;(void)now;(void)it;(void)in;(void)ot;(void)ctx;
    if (!out || !out->mNumberBuffers) return noErr;
    AudioBuffer first = out->mBuffers[0];
    if (!first.mData || !first.mNumberChannels) return noErr;
    unsigned frames = first.mDataByteSize / sizeof(float) / first.mNumberChannels;
    uint64_t h = head, t = tail;
    double step = 1 + fmax(-.002, fmin(.002, ((double)(h-t)-2400)/960000));
    for (unsigned i=0; i<frames; ++i) {
        float y = 0;
        if (t+1<h) {
            float a = fifo[t%CAP], b = fifo[(t+1)%CAP];
            y = a + (b-a)*phaseOffset;
            phaseOffset += step;
            unsigned advance = (unsigned)phaseOffset;
            phaseOffset -= advance;
            t += advance;
        }
        for (unsigned j=0; j<out->mNumberBuffers; ++j) {
            AudioBuffer buf = out->mBuffers[j];
            if (!buf.mData || (i+1)*buf.mNumberChannels*sizeof(float)>buf.mDataByteSize) continue;
            for (unsigned k=0;k<buf.mNumberChannels;k++)
                ((float *)buf.mData)[i*buf.mNumberChannels+k] = y;
        }
    }
    tail = t;
    sent += frames;
    return noErr;
}

static BOOL scan(AudioDeviceID *mic, AudioDeviceID *bh, AudioDeviceID *alias) {
    AudioDeviceID devices[256];
    UInt32 bytes = sizeof(devices);
    AudioObjectPropertyAddress addr = {kAudioHardwarePropertyDevices,kAudioObjectPropertyScopeGlobal,0};
    if (AudioObjectGetPropertyData(kAudioObjectSystemObject,&addr,0,NULL,&bytes,devices)) return NO;
    for (unsigned i=0; i<bytes/sizeof(*devices); i++) {
        NSString *s = uid(devices[i]);
        if ([s hasPrefix:lavPrefix]) *mic = devices[i];
        if ([s isEqual:@"BlackHole2ch_UID"]) *bh = devices[i];
        if ([s isEqual:studioUID]) *alias = devices[i];
    }
    return YES;
}

static void stop(void) {
    if (studio && [uid(studio) isEqual:studioUID]) AudioHardwareDestroyAggregateDevice(studio);
    if (reader) {
        AudioDeviceStop(lav,reader);
        AudioDeviceDestroyIOProcID(lav,reader);
    }
    if (writer) {
        AudioDeviceStop(cable,writer);
        AudioDeviceDestroyIOProcID(cable,writer);
    }
    reader = writer = NULL;
    studio = lav = cable = 0;
}

static BOOL start(AudioDeviceID mic, AudioDeviceID bh) {
    if (!validFormat(mic,kAudioDevicePropertyScopeInput,1) ||
        !validFormat(bh,kAudioDevicePropertyScopeOutput,2)) {
        NSLog(@"Expected 48 kHz mono lav and stereo BlackHole"); return NO;
    }
    lav = mic;
    cable = bh;
    head = tail = sent = 0;
    phaseOffset = 0;
    hp = highPass(48000,80,-3);
    if (AudioDeviceCreateIOProcID(lav,capture,NULL,&reader) ||
        AudioDeviceStart(lav,reader)) { NSLog(@"Cannot start lav"); return NO; }
    for (int n=0; n<100 && head<2400; n++) usleep(10000);
    if (head<2400 || AudioDeviceCreateIOProcID(cable,play,NULL,&writer) ||
        AudioDeviceStart(cable,writer)) { NSLog(@"Cannot start stream"); return NO; }
    usleep(150000);
    if (!sent || !tail || ![uid(lav) hasPrefix:lavPrefix]) return NO;

    // Publish a removable alias. The permanent BlackHole device is excluded in Raycast.
    NSDictionary *spec = @{@"uid":studioUID, @"name":@"Studio Lav",
        @"private":@NO, @"master":uid(bh) ?: @"",
        @"subdevices":@[@{@"uid":@"BlackHole2ch_UID"}]};
    OSStatus err = AudioHardwareCreateAggregateDevice((__bridge CFDictionaryRef)spec,&studio);
    if (err) { NSLog(@"Cannot create Studio Lav: %d",err); return NO; }
    NSLog(@"Studio Lav ready at 48 kHz");
    return YES;
}

int main(void) {
    @autoreleasepool {
        signal(SIGTERM,finish);
        signal(SIGINT,finish);
        signal(SIGHUP,finish);
        if ([AVCaptureDevice authorizationStatusForMediaType:AVMediaTypeAudio] == AVAuthorizationStatusNotDetermined) {
            [AVCaptureDevice requestAccessForMediaType:AVMediaTypeAudio completionHandler:^(BOOL ok){
                NSLog(@"Microphone permission %@",ok ? @"granted" : @"denied");
            }];
        }
        uint64_t lastHead = 0, lastSent = 0;
        while (!quitting) @autoreleasepool {
            AudioDeviceID mic = 0, bh = 0, alias = 0;
            if (scan(&mic,&bh,&alias)) {
                BOOL allowed = [AVCaptureDevice authorizationStatusForMediaType:AVMediaTypeAudio] == AVAuthorizationStatusAuthorized;
                if (reader && (!allowed || lav!=mic || cable!=bh || studio!=alias ||
                    head==lastHead || sent==lastSent ||
                    !validFormat(mic,kAudioDevicePropertyScopeInput,1) ||
                    !validFormat(bh,kAudioDevicePropertyScopeOutput,2))) {
                    NSLog(@"Studio stream unavailable, removing alias");
                    stop();
                } else if (!reader && alias) {
                    AudioHardwareDestroyAggregateDevice(alias);
                } else if (!reader && mic && bh && allowed && !start(mic,bh)) {
                    stop();
                    sleep(4);
                }
            }
            lastHead = head;
            lastSent = sent;
            [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:1]];
        }
        stop();
    }
    return 0;
}
