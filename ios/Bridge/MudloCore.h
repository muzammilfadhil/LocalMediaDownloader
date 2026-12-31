#ifndef MUDLO_CORE_H
#define MUDLO_CORE_H
#include <stdint.h>
uint32_t mudlo_classify(const char *url);
uint64_t mudlo_estimate_bytes(uint64_t duration_ms, uint64_t bitrate_kbps);
#endif
