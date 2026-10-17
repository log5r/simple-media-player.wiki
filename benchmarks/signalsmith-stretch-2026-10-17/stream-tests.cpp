#include "signalsmith-stretch.h"
#include <new>
#include <cstdlib>
#include <iostream>
#include <vector>
#include <cmath>
#include <algorithm>

static thread_local bool track = false;
static thread_local size_t allocations = 0;
void *operator new(std::size_t n) {
    if (track) ++allocations;
    if (void *p = std::malloc(std::max(n, std::size_t(1)))) return p;
    throw std::bad_alloc();
}
void *operator new[](std::size_t n) { return ::operator new(n); }
void operator delete(void *p) noexcept { std::free(p); }
void operator delete[](void *p) noexcept { std::free(p); }
void operator delete(void *p, std::size_t) noexcept { std::free(p); }
void operator delete[](void *p, std::size_t) noexcept { std::free(p); }

using Stretch = signalsmith::stretch::SignalsmithStretch<float>;
void unity(int sr, int frames, bool split, int pattern) {
    Stretch s(1);
    s.presetDefault(2, sr, split);
    s.setTransposeSemitones(0);
    int latency = s.inputLatency()+s.outputLatency();
    std::vector<float> source(frames);
    if (pattern==0) source[0]=source.back()=.5;
    else if (pattern==1) for (int i=0;i<frames;++i) source[i]=.25*std::sin(2*3.141592653589793*440*i/sr);
    else {
        unsigned state=1;
        for (int i=0;i<frames;++i) { state=state*1664525+1013904223; source[i]=(int(state>>8)-8388608)/8388608.f*.25; }
    }
    std::vector<float> in0(4096),in1(4096),out0(4096),out1(4096),result(frames+latency);
    float *in[]={in0.data(),in1.data()}, *out[]={out0.data(),out1.data()};
    size_t before=allocations;
    for(int offset=0,step=0;offset<frames+latency;++step) {
        int count=std::min(1+(step*773)%4096,frames+latency-offset);
        for(int i=0;i<count;++i) { in0[i]=(offset+i<frames?source[offset+i]:0); in1[i]=-0.8f*in0[i]; }
        track=true;
        s.process(in,count,out,count);
        track=false;
        std::copy_n(out0.data(),count,result.data()+offset);
        offset+=count;
    }
    float maxError=0; double squaredError=0;
    for(int i=0;i<frames;++i) { float e=result[latency+i]-source[i]; maxError=std::max(maxError,std::abs(e)); squaredError+=e*e; }
    std::cout<<"{\"sr\":"<<sr<<",\"frames\":"<<frames<<",\"split\":"<<split<<",\"pattern\":"<<pattern
        <<",\"latency\":"<<latency<<",\"maxError\":"<<maxError<<",\"rmsError\":"<<std::sqrt(squaredError/frames)
        <<",\"first\":"<<result[latency]<<",\"last\":"<<result.back()<<",\"newAllocations\":"<<allocations-before<<"}\n";
}
void allocationStress(int sr, bool split) {
    Stretch s(1); s.presetDefault(2,sr,split);
    std::vector<float> in0(4096),in1(4096),out0(4096),out1(4096);
    float *in[]={in0.data(),in1.data()}, *out[]={out0.data(),out1.data()};
    unsigned state=1;
    size_t processAllocations=0,resetAllocations=0,pitchAllocations=0;
    for(int step=0;step<4096;++step) {
        int count=1+(step*773)%4096;
        for(int i=0;i<count;++i) { state=state*1664525+1013904223; in0[i]=(int(state>>8)-8388608)/8388608.f*.25; in1[i]=-.8f*in0[i]; }
        size_t before=allocations;
        track=true; s.setTransposeSemitones((step%49-24)*.5f); track=false;
        pitchAllocations+=allocations-before;
        if(step%37==0) { before=allocations; track=true; s.reset(); track=false; resetAllocations+=allocations-before; }
        before=allocations; track=true; s.process(in,count,out,count); track=false; processAllocations+=allocations-before;
    }
    std::cout<<"{\"allocationStress\":true,\"sr\":"<<sr<<",\"split\":"<<split<<",\"processAllocations\":"<<processAllocations
        <<",\"resetAllocations\":"<<resetAllocations<<",\"pitchAllocations\":"<<pitchAllocations<<"}\n";
}
int main() {
    for(int sr:{44100,48000}) for(bool split:{false,true}) {
        for(int frames:{64,4800,22050}) for(int pattern:{0,1,2}) unity(sr,frames,split,pattern);
        allocationStress(sr,split);
    }
}
