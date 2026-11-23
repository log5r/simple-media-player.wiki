#include <stdint.h>
int install_probe(void);
void begin_probe(uint32_t frames);
void finish_probe(void);
void report_probe(void);
int probe_count(void);
