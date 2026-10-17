#import "PitchShiftAudioUnit.h"
#include <mach/mach_time.h>
#include <atomic>
#include <iostream>
#include <algorithm>
#include <cmath>

int main() { @autoreleasepool {
    for (int count : {64, 4800}) for (bool segment : {false, true}) {
        const double rate=48000;
        AVAudioFormat *format=[[AVAudioFormat alloc] initStandardFormatWithSampleRate:rate channels:2];
        NSURL *url=[NSURL fileURLWithPath:[NSString stringWithFormat:@"%@/pitch-live-%d.caf",NSTemporaryDirectory(),count]];
        NSError *error=nil;
        @autoreleasepool {
            AVAudioPCMBuffer *source=[[AVAudioPCMBuffer alloc] initWithPCMFormat:format frameCapacity:count];source.frameLength=count;
            for(int c=0;c<2;++c){std::fill_n(source.floatChannelData[c],count,0);source.floatChannelData[c][0]=.5;source.floatChannelData[c][count-1]=.5;}
            AVAudioFile *writer=[[AVAudioFile alloc]initForWriting:url settings:format.settings commonFormat:AVAudioPCMFormatFloat32 interleaved:NO error:&error];
            if(![writer writeFromBuffer:source error:&error])return 1;
        }
        AVAudioFile *file=[[AVAudioFile alloc]initForReading:url error:&error];
        AVAudioEngine *engine=[AVAudioEngine new];AVAudioPlayerNode *player=[AVAudioPlayerNode new];SMPPitchEffect *effect=[SMPPitchEffect new];
        [engine attachNode:player];[engine attachNode:effect.node];
        if(![engine connect:player to:effect.node format:format error:&error]||![engine connect:effect.node to:engine.mainMixerNode format:format error:&error]){std::cerr<<error.description.UTF8String;return 2;}
        engine.mainMixerNode.outputVolume=0;
        std::atomic<int> impulses{0};std::atomic<double> latestImpulseHost{0},completionHost{0};
        auto impulsePtr=&impulses;auto latestPtr=&latestImpulseHost;auto completedPtr=&completionHost;
        [effect.node installTapOnBus:0 bufferSize:256 format:format error:&error block:^(AVAudioPCMBuffer *buffer,AVAudioTime *when){
            for(int i=0;i<int(buffer.frameLength);++i)if(std::abs(buffer.floatChannelData[0][i])>.49){
                impulsePtr->fetch_add(1);latestPtr->store([AVAudioTime secondsForHostTime:when.hostTime]+i/rate);
            }
        }];
        auto completion=^(AVAudioPlayerNodeCompletionCallbackType){completedPtr->store([AVAudioTime secondsForHostTime:mach_absolute_time()]);};
        if(segment)[player scheduleSegment:file startingFrame:0 frameCount:count atTime:nil completionCallbackType:AVAudioPlayerNodeCompletionDataPlayedBack completionHandler:completion];
        else [player scheduleFile:file atTime:nil completionCallbackType:AVAudioPlayerNodeCompletionDataPlayedBack completionHandler:completion];
        if(![engine startAndReturnError:&error]||![player playAndReturnError:&error]){std::cerr<<error.description.UTF8String;return 3;}
        NSDate *deadline=[NSDate dateWithTimeIntervalSinceNow:1];
        while(deadline.timeIntervalSinceNow>0&&completionHost.load()==0)[[NSRunLoop currentRunLoop]runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.005]];
        [[NSRunLoop currentRunLoop]runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.2]];
        [player stop];[engine stop];[effect.node removeTapOnBus:0];
        std::cout<<"mode="<<(segment?"segment":"file")<<" sourceFrames="<<count<<" impulses="<<impulses.load()<<" completed="<<(completionHost.load()>0)
                 <<" completionMinusLastImpulseHostMs="<<(completionHost.load()-latestImpulseHost.load())*1000<<"\n";
        [[NSFileManager defaultManager]removeItemAtURL:url error:nil];
    }
} }
