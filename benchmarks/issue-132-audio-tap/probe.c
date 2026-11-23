#include "probe.h"
#include <mach/mach_time.h>
#include <stdlib.h>
#include <stdint.h>
#include <stdio.h>
#include <dlfcn.h>
#include <stdatomic.h>
#include <inttypes.h>
typedef void logger_t(uint32_t, uintptr_t, uintptr_t, uintptr_t, uintptr_t, uint32_t);
static logger_t *prior_logger;
#include <pthread.h>
static _Atomic(pthread_t) recording;
static unsigned allocations, pcm_allocations;
static size_t pcm_bytes;
static uint64_t start;
struct result {unsigned frames, allocs, pcm_allocs; uint64_t duration;};
static struct result results[1024];
static _Atomic(unsigned) count;
static mach_timebase_info_data_t timebase;
__attribute__((constructor)) static void initialize_timebase(void) { mach_timebase_info(&timebase); }

static void log_allocation(uint32_t type, uintptr_t arg1, uintptr_t arg2, uintptr_t arg3, uintptr_t result, uint32_t skip) {
    if (pthread_self() == atomic_load_explicit(&recording, memory_order_relaxed) && (type & 2) && result) {
        const size_t size = (type & 8) ? ((type & 4) ? arg3 : arg2) : ((type & 4) ? arg2 : arg1);
        allocations++;
        // Swift array objects hold the elements plus a small allocator header.
        if (size >= pcm_bytes && size <= pcm_bytes + 128) pcm_allocations++;
    }
    if (prior_logger) prior_logger(type,arg1,arg2,arg3,result,skip);
}
int install_probe(void) {
    logger_t **slot = dlsym(RTLD_DEFAULT, "malloc_logger");
    if (!slot) return -1;
    prior_logger = *slot;
    *slot = log_allocation;
    return 0;
}
void begin_probe(uint32_t frames) {
    pcm_bytes = frames*4;
    allocations = 0;
    pcm_allocations = 0;
    atomic_store_explicit(&recording, pthread_self(), memory_order_relaxed);
    start = mach_absolute_time();
}
void finish_probe(void) {
    uint64_t duration = mach_absolute_time()-start;
    atomic_store_explicit(&recording, 0, memory_order_relaxed);
    unsigned i=atomic_load(&count);
    if(i<1024) {
        results[i]=(struct result){(unsigned)(pcm_bytes/4),allocations,pcm_allocations,duration*timebase.numer/timebase.denom};
        atomic_store(&count,i+1);
    }
}
int probe_count(void) { return atomic_load(&count); }
void report_probe(void) {
    for(unsigned i=0;i<atomic_load(&count);i++) {
        struct result r=results[i];
        printf("PROBE %u %u %u %u %" PRIu64 "\n",i,r.frames,r.allocs,r.pcm_allocs,r.duration);
    }
}
