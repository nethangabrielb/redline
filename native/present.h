#pragma once
#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

// Matches redline.Present. Flags: 0x09 GAP|LOST, bits 8..15 Runtime,
// 16..23 PresentMode, 24..31 PresentResult (1 presented, 2 discarded).
// Raw PresentMon enum values; zero is unknown/other, not evidence of display.
typedef struct RedlinePresent {
    uint64_t qpc, chain;
    uint32_t pid, flags;
} RedlinePresent;

// Single serial caller. Session is private to this process; stop is idempotent.
uint32_t redline_present_start(uint32_t pid);
// Writes up to capacity records, then status[0] = loss count and status[1] =
// capture clock: the QPC time of the newest event of any process delivered so
// far (0 if none). Presents up to it have arrived. Returns the record count,
// zero on timeout or a negative Win32 error. No pointers retained after return.
int32_t redline_present_read(RedlinePresent* out, size_t capacity, uint32_t wait_ms, uint64_t* status);
void redline_present_stop(void);

#ifdef __cplusplus
}
#endif
