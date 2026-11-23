#include "bench.h"
#include <pthread.h>
#include <stdatomic.h>
#include <stdlib.h>
#include <time.h>

// Local macOS-only diagnostic hook. No allocator calls inside the logger.
typedef void MallocLogger(uint32_t, uintptr_t, uintptr_t, uintptr_t, uintptr_t, uint32_t);
extern MallocLogger *malloc_logger;
static MallocLogger *previous_logger;
static _Atomic(pthread_t) measured_thread;
static uint64_t allocations, requested_bytes, cpu_ns, started_ns, frames;

static void record(uint32_t type, uintptr_t zone, uintptr_t arg2, uintptr_t arg3,
                   uintptr_t result, uint32_t skip) {
    const uint32_t allocate = 2;
    const uint32_t deallocate = 4;
    if ((type & allocate) && result
        && atomic_load_explicit(&measured_thread, memory_order_relaxed) == pthread_self()) {
        allocations++;
        requested_bytes += (type & deallocate) ? arg3 : arg2;  // realloc or malloc
    }
    if (previous_logger) previous_logger(type, zone, arg2, arg3, result, skip);
}

void bench_init(int use_allocations) {
    if (use_allocations) {
        previous_logger = malloc_logger;
        malloc_logger = record;
    }
}

void bench_fft_begin(void) {
    started_ns = clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID);
    atomic_store_explicit(&measured_thread, pthread_self(), memory_order_relaxed);
}

void bench_fft_end(void) {
    atomic_store_explicit(&measured_thread, NULL, memory_order_relaxed);
    cpu_ns += clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID) - started_ns;
    frames++;
}

uint64_t bench_alloc_count(void) { return allocations; }
uint64_t bench_alloc_bytes(void) { return requested_bytes; }
uint64_t bench_fft_ns(void) { return cpu_ns; }
uint64_t bench_process_ns(void) { return clock_gettime_nsec_np(CLOCK_PROCESS_CPUTIME_ID); }
uint64_t bench_frames(void) { return frames; }
