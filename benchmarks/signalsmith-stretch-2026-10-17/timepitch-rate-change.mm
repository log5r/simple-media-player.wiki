#import <AVFoundation/AVFoundation.h>
#import <AudioToolbox/AudioToolbox.h>
#include <iostream>
#include <algorithm>

static void report(AVAudioUnitTimePitch *effect,const char *stage) {
    double raw=0;UInt32 size=sizeof(raw);
    AudioUnitGetProperty(effect.audioUnit,kAudioUnitProperty_Latency,kAudioUnitScope_Global,0,&raw,&size);
    std::cout<<"stage="<<stage<<" rate="<<effect.rate<<" bypass="<<effect.bypass<<" node="<<effect.latency<<" au="<<effect.AUAudioUnit.latency<<" raw="<<raw<<"\n";
}
int main(){@autoreleasepool{
    AVAudioEngine *engine=[AVAudioEngine new];
    AVAudioPlayerNode *player=[AVAudioPlayerNode new];
    AVAudioUnitTimePitch *effect=[AVAudioUnitTimePitch new];
    effect.overlap=32;effect.rate=1;effect.pitch=0;effect.bypass=true;
    [engine attachNode:player];[engine attachNode:effect];
    AVAudioFormat *format=[[AVAudioFormat alloc]initStandardFormatWithSampleRate:48000 channels:2];
    NSError *error=nil;
    if(![engine connect:player to:effect format:format error:&error]||![engine connect:effect to:engine.mainMixerNode format:format error:&error]||![engine enableManualRenderingMode:AVAudioEngineManualRenderingModeRealtime format:format maximumFrameCount:512 error:&error]){std::cerr<<error.description.UTF8String;return 1;}
    AVAudioPCMBuffer *source=[[AVAudioPCMBuffer alloc]initWithPCMFormat:format frameCapacity:480000];source.frameLength=480000;
    for(int c=0;c<2;c++)std::fill_n(source.floatChannelData[c],source.frameLength,0);
    [player scheduleBuffer:source completionHandler:nil];
    report(effect,"prepared");
    if(![engine startAndReturnError:&error]||![player playAndReturnError:&error]){std::cerr<<error.description.UTF8String;return 2;}
    report(effect,"started");
    AVAudioPCMBuffer *output=[[AVAudioPCMBuffer alloc]initWithPCMFormat:format frameCapacity:512];output.frameLength=512;
    auto render=engine.manualRenderingBlock;
    for(float rate:{1.f,.5f,2.f,1.f,.25f,4.f,1.f}) {
        effect.rate=rate;
        report(effect,"rate-set-before-bypass");
        effect.bypass=rate==1;
        report(effect,"bypass-set");
        for(int n=0;n<32;n++){
            OSStatus error=0;auto status=render(512,output.mutableAudioBufferList,&error);
            if(status==AVAudioEngineManualRenderingStatusCannotDoInCurrentContext){n--;continue;}
            if(status!=AVAudioEngineManualRenderingStatusSuccess){std::cerr<<"rendererror "<<error;return 3;}
            if(n==0)report(effect,"rendered-one");
        }
        report(effect,"rendered-32");
    }
    [player stop];[engine stop];report(effect,"stopped");
}}
