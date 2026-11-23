#include <stdint.h>
void bench_init(int use_allocations);
void bench_fft_begin(void);
void bench_fft_end(void);
uint64_t bench_alloc_count(void);
uint64_t bench_alloc_bytes(void);
uint64_t bench_fft_ns(void);
uint64_t bench_process_ns(void);
uint64_t bench_frames(void);
