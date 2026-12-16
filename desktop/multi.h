#ifndef STAR_MULTI_H
#define STAR_MULTI_H

#include <stdbool.h>
#include <stdint.h>
#include <stddef.h>

bool multi_open(const char *core, const char *file, const char *system,
                const void *bytes, size_t size);
void multi_close(void);
bool multi_active(void);
void multi_step(uint16_t first, uint16_t second);
void multi_reset(void);
const uint32_t *multi_pixels(void);
unsigned multi_width(void);
unsigned multi_height(void);
double multi_rate(void);
double multi_hz(void);
const int16_t *multi_sound(void);
size_t multi_samples(void);
void *multi_save(void);
size_t multi_save_size(void);
size_t multi_state_size(void);
bool multi_snapshot(void *data, size_t size);
bool multi_restore(const void *data, size_t size);

#endif
