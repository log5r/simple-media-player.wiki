#import <AVFoundation/AVFoundation.h>
#import <AudioToolbox/AudioToolbox.h>
#include <iostream>
#include <vector>
#include <cmath>
#include <algorithm>
#include <map>
#include <iomanip>

static void printLatency(AVAudioUnitTimePitch *effect, const char *stage, int mode, float rate, bool bypass) {
    double raw=0; UInt32 bytes=sizeof(raw);
    OSStatus status=AudioUnitGetProperty(effect.audioUnit,kAudioUnitProperty_Latency,kAudioUnitScope_Global,0,&raw,&bytes);
    std::cout<<"latency stage="<<stage<<" mode="<<mode<<" rate="<<rate<<" bypass="<<bypass
        <<" node="<<effect.latency<<" au="<<effect.AUAudioUnit.latency<<" raw="<<raw<<" rawStatus="<<status
        <<" downstream="<<effect.outputPresentationLatency<<" renderingOffline="<<effect.AUAudioUnit.renderingOffline<<"\n";
}
int main() { @autoreleasepool {
    constexpr double sr=48000;
    std::cout<<std::setprecision(12);
    std::map<std::pair<float,bool>,std::vector<float>> offlineOutputs;
    for(int mode:{0,1})for(float rate:{.25f,.5f,1.f,2.f,4.f})for(bool bypass:{false,true}) {
        AVAudioEngine *engine=[AVAudioEngine new];
        AVAudioPlayerNode *player=[AVAudioPlayerNode new];
        AVAudioUnitTimePitch *effect=[AVAudioUnitTimePitch new];
        effect.overlap=32;effect.rate=rate;effect.pitch=0;effect.bypass=bypass;
        printLatency(effect,"new",mode,rate,bypass);
        [engine attachNode:player];[engine attachNode:effect];
        AVAudioFormat *format=[[AVAudioFormat alloc]initStandardFormatWithSampleRate:sr channels:2];
        NSError *error=nil;
        if(![engine connect:player to:effect format:format error:&error]||![engine connect:effect to:engine.mainMixerNode format:format error:&error]){std::cerr<<error.description.UTF8String;return 1;}
        printLatency(effect,"connected",mode,rate,bypass);
        if(![engine enableManualRenderingMode:AVAudioEngineManualRenderingMode(mode) format:format maximumFrameCount:512 error:&error]){std::cerr<<error.description.UTF8String;return 2;}
        printLatency(effect,"manual",mode,rate,bypass);
        AVAudioPCMBuffer *source=[[AVAudioPCMBuffer alloc]initWithPCMFormat:format frameCapacity:3*sr];source.frameLength=3*sr;
        const double eventTimes[]={.25};
        for(int c=0;c<2;++c) {
            std::fill_n(source.floatChannelData[c],source.frameLength,0);
            for(double t:eventTimes)source.floatChannelData[c][int(t*sr)]=.25;
        }
        [player scheduleBuffer:source completionHandler:nil];
        if(![engine startAndReturnError:&error]||![player playAndReturnError:&error]){std::cerr<<error.description.UTF8String;return 3;}
        printLatency(effect,"started",mode,rate,bypass);
        float effectiveRate=bypass?1:rate;
        int needed=std::ceil((2/effectiveRate+.25)*sr);
        std::vector<float> output;output.reserve(needed);
        AVAudioPCMBuffer *buffer=[[AVAudioPCMBuffer alloc]initWithPCMFormat:format frameCapacity:512];
        auto render=engine.manualRenderingBlock;
        for(int offset=0;offset<needed;) {
            int count=std::min(512,needed-offset);buffer.frameLength=count;
            OSStatus renderError=0;
            auto status=render(count,buffer.mutableAudioBufferList,&renderError);
            if(status==AVAudioEngineManualRenderingStatusCannotDoInCurrentContext)continue;
            if(status!=AVAudioEngineManualRenderingStatusSuccess){std::cerr<<"render "<<status<<" error "<<renderError;return 4;}
            output.insert(output.end(),buffer.floatChannelData[0],buffer.floatChannelData[0]+count);offset+=count;
        }
        printLatency(effect,"rendered",mode,rate,bypass);
        auto firstSignal=[](const std::vector<float>& samples) {
            for(int i=0;i<int(samples.size());i++)if(std::abs(samples[i])>1e-7)return i;
            return -1;
        };
        const auto key=std::make_pair(rate,bypass);
        if(mode==0)offlineOutputs[key]=output;
        else {
            const auto& offline=offlineOutputs.at(key);
            const int shift=firstSignal(output)-firstSignal(offline);
            double maxError=0,sumSquaredError=0;int count=0;
            if(shift>=0)for(int i=0;i<int(offline.size())&&i+shift<int(output.size());i++) {
                double error=double(output[i+shift])-offline[i];
                maxError=std::max(maxError,std::abs(error));sumSquaredError+=error*error;count++;
            }
            std::cout<<"comparison rate="<<rate<<" bypass="<<bypass<<" firstOffline="<<firstSignal(offline)
                <<" firstRealtime="<<firstSignal(output)<<" shiftFrames="<<shift<<" shiftSeconds="<<shift/sr
                <<" alignedMaxError="<<maxError<<" alignedRMSError="<<std::sqrt(sumSquaredError/count)<<"\n";
        }
        [player stop];[engine stop];
    }
} }
