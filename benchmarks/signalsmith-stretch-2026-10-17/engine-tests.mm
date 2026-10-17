#import "PitchShiftAudioUnit.h"
#include <atomic>
#include <iostream>
#include <vector>
#include <cmath>
#include <algorithm>

int main() { @autoreleasepool {
    for (int count : {64, 4800}) for (bool segment : {false, true}) {
        const double rate = 48000;
        AVAudioFormat *format = [[AVAudioFormat alloc] initStandardFormatWithSampleRate:rate channels:2];
        NSURL *url = [NSURL fileURLWithPath:[NSString stringWithFormat:@"%@/pitch-engine-%d.caf", NSTemporaryDirectory(), count]];
        NSError *error = nil;
        @autoreleasepool {
            AVAudioPCMBuffer *source = [[AVAudioPCMBuffer alloc] initWithPCMFormat:format frameCapacity:count];
            source.frameLength=count;
            for (int c=0;c<2;++c) { std::fill_n(source.floatChannelData[c],count,0);source.floatChannelData[c][0]=.5;source.floatChannelData[c][count-1]=.5; }
            AVAudioFile *writer = [[AVAudioFile alloc] initForWriting:url settings:format.settings commonFormat:AVAudioPCMFormatFloat32 interleaved:NO error:&error];
            if (![writer writeFromBuffer:source error:&error]) { std::cerr<<error.description.UTF8String;return 1; }
        }
        AVAudioFile *file = [[AVAudioFile alloc] initForReading:url error:&error];
        AVAudioEngine *engine=[AVAudioEngine new];
        AVAudioPlayerNode *player=[AVAudioPlayerNode new];
        SMPPitchEffect *effect=[SMPPitchEffect new];
        [engine attachNode:player];[engine attachNode:effect.node];
        [engine connect:player to:effect.node format:format error:&error];
        [engine connect:effect.node to:engine.mainMixerNode format:format error:&error];
        if (![engine enableManualRenderingMode:AVAudioEngineManualRenderingModeOffline format:format maximumFrameCount:256 error:&error]) { std::cerr<<error.description.UTF8String;return 2; }
        std::atomic<int> rendered{0}, completed{-1};
        auto renderedPtr=&rendered,completedPtr=&completed;
        auto completion=^(AVAudioPlayerNodeCompletionCallbackType) { completedPtr->store(renderedPtr->load()); };
        if(segment) [player scheduleSegment:file startingFrame:0 frameCount:count atTime:nil completionCallbackType:AVAudioPlayerNodeCompletionDataPlayedBack completionHandler:completion];
        else [player scheduleFile:file atTime:nil completionCallbackType:AVAudioPlayerNodeCompletionDataPlayedBack completionHandler:completion];
        if (![engine startAndReturnError:&error]) { std::cerr<<error.description.UTF8String;return 3; }
        [player playAndReturnError:&error];
        int latency=int(std::lround(effect.latency*rate));
        std::vector<float> output;
        AVAudioPCMBuffer *buffer=[[AVAudioPCMBuffer alloc] initWithPCMFormat:format frameCapacity:256];
        while(rendered<count+latency+2048) {
            AVAudioEngineManualRenderingStatus status=[engine renderOffline:256 toBuffer:buffer error:&error];
            if(status!=AVAudioEngineManualRenderingStatusSuccess) { std::cerr<<"render="<<status<<" "<<error.description.UTF8String;return 4; }
            output.insert(output.end(),buffer.floatChannelData[0],buffer.floatChannelData[0]+buffer.frameLength);
            rendered.fetch_add(buffer.frameLength);
            [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.001]];
        }
        double firstPeak=0,lastPeak=0;
        for(int i=latency-4;i<=latency+4;++i)firstPeak=std::max(firstPeak,double(std::abs(output[i])));
        for(int i=latency+count-5;i<=latency+count+3;++i)lastPeak=std::max(lastPeak,double(std::abs(output[i])));
        std::cout<<"mode="<<(segment?"segment":"file")<<" sourceFrames="<<count<<" latency="<<latency
                 <<" firstPeak="<<firstPeak<<" lastPeak="<<lastPeak<<" completionObservedAt="<<completed.load()<<" expectedLastFrame="<<latency+count-1<<"\n";
        [player stop];[engine stop];
        [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.01]];
        [[NSFileManager defaultManager] removeItemAtURL:url error:nil];
    }
} }
