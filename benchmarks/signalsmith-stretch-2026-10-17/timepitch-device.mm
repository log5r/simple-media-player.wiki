#import <AVFoundation/AVFoundation.h>
#include <mach/mach_time.h>
#include <atomic>
#include <cmath>
#include <iostream>
#include <array>
#include <algorithm>

struct ProbeState {
    std::atomic<int> count{0};
    std::array<double, 32> times{};
    std::array<float, 32> peaks{};
};

int main() { @autoreleasepool {
    constexpr double sr = 48000;
    for (int mode : {0, 1, 2}) {
        AVAudioEngine *engine = [AVAudioEngine new];
        AVAudioPlayerNode *player = [AVAudioPlayerNode new];
        AVAudioUnitTimePitch *effect = [AVAudioUnitTimePitch new];
        effect.rate = 1; effect.pitch = 0; effect.overlap = 32; effect.bypass = mode == 1;
        AVAudioFormat *format = [[AVAudioFormat alloc] initStandardFormatWithSampleRate:sr channels:2];
        [engine attachNode:player];
        AVAudioNode *captureNode = player;
        NSError *error = nil;
        if (mode == 0) {
            if (![engine connect:player to:engine.mainMixerNode format:format error:&error]) { std::cerr << error.description.UTF8String; return 1; }
        } else {
            [engine attachNode:effect]; captureNode = effect;
            if (![engine connect:player to:effect format:format error:&error] || ![engine connect:effect to:engine.mainMixerNode format:format error:&error]) { std::cerr << error.description.UTF8String; return 2; }
        }
        engine.mainMixerNode.outputVolume = 0;
        ProbeState state; auto statePtr = &state;
        [captureNode installTapOnBus:0 bufferSize:256 format:format block:^(AVAudioPCMBuffer *buffer, AVAudioTime *when) {
            if (!when.hostTimeValid) return;
            for (int i = 0; i < int(buffer.frameLength); ++i) {
                float value = std::abs(buffer.floatChannelData[0][i]);
                if (value > .24) {
                    int index = statePtr->count.load();
                    if (index >= 32) continue;
                    statePtr->times[index] = [AVAudioTime secondsForHostTime:when.hostTime] + i / sr;
                    statePtr->peaks[index] = value;
                    statePtr->count.store(index + 1);
                }
            }
        }];
        AVAudioPCMBuffer *source = [[AVAudioPCMBuffer alloc] initWithPCMFormat:format frameCapacity:2*sr];
        source.frameLength = source.frameCapacity;
        const double eventTimes[] = {.25,.75,1.25};
        for (int c=0;c<2;++c) {
            std::fill_n(source.floatChannelData[c], source.frameLength, 0);
            for (double event : eventTimes) source.floatChannelData[c][int(event*sr)] = .25;
        }
        [player scheduleBuffer:source completionHandler:nil];
        if (![engine startAndReturnError:&error]) { std::cerr << error.description.UTF8String; return 3; }
        uint64_t host = mach_absolute_time() + [AVAudioTime hostTimeForSeconds:.15];
        double startSeconds = [AVAudioTime secondsForHostTime:host];
        [player playAtTime:[AVAudioTime timeWithHostTime:host]];
        NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:1.75];
        while (deadline.timeIntervalSinceNow > 0) [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.005]];
        double latency = effect.latency;
        [player stop]; [engine stop]; [captureNode removeTapOnBus:0];
        std::cout << "mode=" << mode << " (0=direct,1=bypass,2=activeUnity) latency=" << latency << " impulses=" << state.count.load();
        for (int i=0;i<std::min(state.count.load(),3);++i) std::cout << " event" << i << "DelayMs=" << 1000*(state.times[i]-startSeconds-eventTimes[i]);
        std::cout << std::endl;
    }
} }
