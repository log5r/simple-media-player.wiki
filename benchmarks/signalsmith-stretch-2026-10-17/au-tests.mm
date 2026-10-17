#import "PitchShiftAudioUnit.h"
#import <AudioToolbox/AUAudioUnitImplementation.h>
#include <vector>
#include <iostream>
#include <cmath>
#include <algorithm>
#include <stdexcept>

struct StereoList { UInt32 count; AudioBuffer buffers[2]; };
static void checked(OSStatus status) { if (status) throw std::runtime_error(std::to_string(status)); }
static SMPPitchEffect *makeEffect(double sampleRate, float pitch) {
    SMPPitchEffect *effect = [SMPPitchEffect new];
    effect.pitchCents = pitch;
    AVAudioFormat *format = [[AVAudioFormat alloc] initStandardFormatWithSampleRate:sampleRate channels:2];
    NSError *error = nil;
    AUAudioUnit *au = effect.node.AUAudioUnit;
    if (![au.inputBusses[0] setFormat:format error:&error] || ![au.outputBusses[0] setFormat:format error:&error]) {
        throw std::runtime_error(error.description.UTF8String);
    }
    au.maximumFramesToRender = 4096;
    if (![au allocateRenderResourcesAndReturnError:&error]) throw std::runtime_error(error.description.UTF8String);
    return effect;
}
static std::vector<float> render(SMPPitchEffect *effect, const std::vector<float> &input, double sr, bool irregular, bool resetDuringPull=false) {
    int latency = int(std::lround(effect.latency*sr));
    std::vector<float> result(input.size()+latency);
    std::vector<float> right(input.size());
    for(size_t i=0;i<input.size();++i) right[i]=-.8*input[i];
    const float *leftData=input.data(),*rightData=right.data();
    __block int offset=0;
    const int inputSize=int(input.size());
    std::vector<float> zeros(4096);
    float *zeroData=zeros.data();
    AURenderPullInputBlock pull=^AUAudioUnitStatus(AudioUnitRenderActionFlags *flags,const AudioTimeStamp *,AUAudioFrameCount count,NSInteger,AudioBufferList *data) {
        if (resetDuringPull && offset == 0) [effect reset];
        if(offset>=inputSize) {
            *flags|=kAudioUnitRenderAction_OutputIsSilence;
            data->mBuffers[0].mData=nullptr;data->mBuffers[1].mData=nullptr;
            return noErr;
        }
        for(int c=0;c<2;++c) {
            const float *source=c?rightData:leftData;
            if(offset+int(count)<=inputSize) data->mBuffers[c].mData=(void *)(source+offset);
            else {
                float *dest=(float *)data->mBuffers[c].mData;
                std::copy_n(source+offset,inputSize-offset,dest);
                std::copy_n(zeroData,offset+count-inputSize,dest+inputSize-offset);
            }
        }
        return noErr;
    };
    std::vector<float> out0(4096),out1(4096);
    const int chunks[]={1,7,64,511,4096,13};
    auto block=effect.node.AUAudioUnit.renderBlock;
    for(int step=0;offset<int(result.size());++step) {
        int count=std::min(irregular?chunks[step%6]:512,int(result.size())-offset);
        StereoList buffers{2,{{1,UInt32(count*sizeof(float)),step%2?nullptr:out0.data()},
                              {1,UInt32(count*sizeof(float)),step%2?nullptr:out1.data()}}};
        AudioTimeStamp timestamp{};timestamp.mSampleTime=offset;timestamp.mFlags=kAudioTimeStampSampleTimeValid;
        AudioUnitRenderActionFlags flags=0;
        checked(block(&flags,&timestamp,count,0,reinterpret_cast<AudioBufferList *>(&buffers),pull));
        if((flags&kAudioUnitRenderAction_OutputIsSilence) && !resetDuringPull) throw std::runtime_error("lost output tail");
        std::copy_n(static_cast<float *>(buffers.buffers[0].mData),count,result.data()+offset);
        offset+=count;
    }
    return std::vector<float>(result.begin()+latency,result.end());
}
int main() { @autoreleasepool {
    for(double sr:{44100.,48000.,96000.}) {
        for(int count:{64,4800,22050}) {
            std::vector<float> input(count);input.front()=input.back()=.5;
            auto effect=makeEffect(sr,0);
            auto out=render(effect,input,sr,true);
            double error=0;for(int i=0;i<count;++i)error=std::max(error,double(std::abs(out[i]-input[i])));
            std::cout<<"unity sr="<<sr<<" frames="<<count<<" latency="<<effect.latency<<" maxError="<<error<<"\n";
            [effect.node.AUAudioUnit deallocateRenderResources];
        }
        std::vector<float> interruptedInput(512); interruptedInput[0]=.5;
        auto interrupted=makeEffect(sr,0);
        auto discarded=render(interrupted,interruptedInput,sr,false,true);
        float discardedPeak=0; for(float s:discarded) discardedPeak=std::max(discardedPeak,std::abs(s));
        std::cout<<"reset inside pull sr="<<sr<<" stalePeak="<<discardedPeak<<"\n";
        [interrupted.node.AUAudioUnit deallocateRenderResources];
        std::vector<float> a(sr*2),b(sr*2);
        for(int i=0;i<int(a.size());++i) { a[i]=.25*std::sin(2*M_PI*440*i/sr); b[i]=.25*std::sin(2*M_PI*880*i/sr); }
        auto effect=makeEffect(sr,-300);
        auto constant=render(effect,a,sr,false);
        [effect reset];
        auto irregular=render(effect,a,sr,true);
        double error=0;for(size_t i=0;i<a.size();++i)error=std::max(error,double(std::abs(constant[i]-irregular[i])));
        std::cout<<"pitch irregular sr="<<sr<<" maxError="<<error<<"\n";
        [effect reset];
        auto afterReset=render(effect,b,sr,true);
        auto fresh=makeEffect(sr,-300);
        auto reference=render(fresh,b,sr,true);
        error=0;for(size_t i=0;i<b.size();++i)error=std::max(error,double(std::abs(afterReset[i]-reference[i])));
        std::cout<<"reset A440->B880 sr="<<sr<<" maxError="<<error<<"\n";
        [effect.node.AUAudioUnit deallocateRenderResources];
        [fresh.node.AUAudioUnit deallocateRenderResources];
    }
} }
