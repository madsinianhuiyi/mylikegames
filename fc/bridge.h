#include <stdint.h>
#include <stddef.h>
#include <stdbool.h>
bool fc_load(const char *path);
bool fc_load_bytes(const char *path, const void *bytes, size_t length);
void fc_close(void);
void fc_step(uint16_t pad1, uint16_t pad2);
void fc_reset(void);
void fc_clear(void);
void fc_enable(const char *code);
const uint32_t *fc_pixels(void);
unsigned fc_width(void);
unsigned fc_height(void);
double fc_rate(void);
double fc_hz(void);
const int16_t *fc_sound(void);
size_t fc_samples(void);
uint8_t *fc_ram(void);
void *fc_save(void);
size_t fc_save_size(void);
