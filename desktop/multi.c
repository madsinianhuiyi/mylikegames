// The FC engine is linked into star_core. Other systems use isolated libretro
// modules so their exported retro_* symbols never replace the FC entry points.
#include "multi.h"
#include "libretro.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdarg.h>
#include <math.h>
#ifdef _WIN32
#include <windows.h>
typedef HMODULE Module;
static Module open_module(const char *file) {
    wchar_t path[32768];
    if (!MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, file, -1, path, 32768)) return NULL;
    return LoadLibraryExW(path, NULL, LOAD_LIBRARY_SEARCH_DLL_LOAD_DIR | LOAD_LIBRARY_SEARCH_SYSTEM32);
}
#define LOOKUP GetProcAddress
#define UNLOAD FreeLibrary
#else
#include <dlfcn.h>
typedef void *Module;
static Module open_module(const char *file) { return dlopen(file, RTLD_NOW | RTLD_LOCAL | RTLD_FIRST); }
#define LOOKUP dlsym
#define UNLOAD dlclose
#endif

#define FUNCTIONS(X) \
 X(unsigned, api_version, (void)) X(void, init, (void)) X(void, deinit, (void)) \
 X(void, set_environment, (retro_environment_t)) X(void, set_video_refresh, (retro_video_refresh_t)) \
 X(void, set_audio_sample, (retro_audio_sample_t)) X(void, set_audio_sample_batch, (retro_audio_sample_batch_t)) \
 X(void, set_input_poll, (retro_input_poll_t)) X(void, set_input_state, (retro_input_state_t)) \
 X(void, get_system_info, (struct retro_system_info *)) X(void, get_system_av_info, (struct retro_system_av_info *)) \
 X(bool, load_game, (const struct retro_game_info *)) X(void, unload_game, (void)) \
 X(void, set_controller_port_device, (unsigned, unsigned)) X(void, run, (void)) X(void, reset, (void)) \
 X(void *, get_memory_data, (unsigned)) X(size_t, get_memory_size, (unsigned)) \
 X(size_t, serialize_size, (void)) X(bool, serialize, (void *, size_t)) X(bool, unserialize, (const void *, size_t))

#define DECLARE(ret, name, args) ret (*name) args;
static struct {
    FUNCTIONS(DECLARE)
    Module module;
    bool initialized, loaded, vertical_gba, persistence, mgba;
    char *system, *path, *module_path;
    void *rom;
    enum retro_pixel_format format;
    unsigned rotation, width, height;
    struct retro_system_av_info av;
    uint16_t pads[2];
    size_t samples;
} core;

static uint32_t image[1024 * 1024];
static uint8_t age[1024 * 1024];
static int16_t pcm[4096 * 2];

static void logger(enum retro_log_level level, const char *fmt, ...) {
    if (level < RETRO_LOG_WARN) return;
    va_list args;
    va_start(args, fmt);
    vfprintf(stderr, fmt, args);
    va_end(args);
}

static bool environment(unsigned cmd, void *data) {
    switch (cmd) {
        case RETRO_ENVIRONMENT_GET_LOG_INTERFACE:
            ((struct retro_log_callback *)data)->log = logger; return true;
        case RETRO_ENVIRONMENT_GET_CAN_DUPE: *(bool *)data = true; return true;
        case RETRO_ENVIRONMENT_GET_INPUT_BITMASKS: return true;
        case RETRO_ENVIRONMENT_GET_LANGUAGE: *(unsigned *)data = RETRO_LANGUAGE_ENGLISH; return true;
        case RETRO_ENVIRONMENT_GET_SYSTEM_DIRECTORY:
        case RETRO_ENVIRONMENT_GET_SAVE_DIRECTORY:
            *(const char **)data = core.system; return true;
        case RETRO_ENVIRONMENT_GET_LIBRETRO_PATH:
            *(const char **)data = core.module_path; return true;
        case RETRO_ENVIRONMENT_SET_ROTATION:
            core.rotation = *(unsigned *)data & 3; return true;
        case RETRO_ENVIRONMENT_SET_PIXEL_FORMAT: {
            enum retro_pixel_format f = *(enum retro_pixel_format *)data;
            if (f != RETRO_PIXEL_FORMAT_RGB565 && f != RETRO_PIXEL_FORMAT_XRGB8888 &&
                f != RETRO_PIXEL_FORMAT_0RGB1555) return false;
            core.format = f;
            return true;
        }
        case RETRO_ENVIRONMENT_SET_SYSTEM_AV_INFO:
            core.av = *(const struct retro_system_av_info *)data; return true;
        case RETRO_ENVIRONMENT_SET_GEOMETRY:
            core.av.geometry = *(const struct retro_game_geometry *)data; return true;
        case RETRO_ENVIRONMENT_GET_VARIABLE_UPDATE:
        case RETRO_ENVIRONMENT_GET_FASTFORWARDING: *(bool *)data = false; return true;
        case RETRO_ENVIRONMENT_GET_AUDIO_VIDEO_ENABLE: *(int *)data = 3; return true;
        case RETRO_ENVIRONMENT_GET_VARIABLE: {
            struct retro_variable *v = data;
            v->value = NULL;
            // A small software interpreter avoids executable memory in the Mac sandbox.
            if (!strcmp(v->key, "pcsx_rearmed_drc")) v->value = "disabled";
            if (!strcmp(v->key, "pcsx_rearmed_frameskip_type")) v->value = "disabled";
            if (!strcmp(v->key, "pcsx_rearmed_memcard1")) v->value = "libretro";
            if (!strcmp(v->key, "pcsx_rearmed_memcard2")) v->value = "disabled";
            if (!strcmp(v->key, "mame2003-plus_sample_rate")) v->value = "48000";
            return v->value != NULL;
        }
        case RETRO_ENVIRONMENT_SET_INPUT_DESCRIPTORS:
        case RETRO_ENVIRONMENT_SET_CONTROLLER_INFO:
        case RETRO_ENVIRONMENT_SET_SUPPORT_NO_GAME: return true;
        default: return false;
    }
}

static void video(const void *data, unsigned w, unsigned h, size_t pitch) {
    const bool rgb32 = core.format == RETRO_PIXEL_FORMAT_XRGB8888;
    if (!data || data == RETRO_HW_FRAME_BUFFER_VALID || !w || !h ||
        w > 1024 || h > 1024 || pitch < w * (rgb32 ? 4 : 2)) return;
    core.width = core.rotation & 1 ? h : w;
    core.height = core.rotation & 1 ? w : h;
    for (unsigned y = 0; y < h; ++y) {
        const uint8_t *row = (const uint8_t *)data + y * pitch;
        for (unsigned x = 0; x < w; ++x) {
            uint32_t rgb;
            if (rgb32) rgb = ((const uint32_t *)row)[x];
            else {
                uint16_t v = ((const uint16_t *)row)[x];
                bool wide = core.format == RETRO_PIXEL_FORMAT_RGB565;
                unsigned r = (v >> (wide ? 11 : 10)) & 31, b = v & 31;
                unsigned g = wide ? ((v >> 5) & 63) * 255 / 63 : ((v >> 5) & 31) * 255 / 31;
                rgb = (r * 255 / 31 << 16) | (g << 8) | (b * 255 / 31);
            }
            size_t i = y*w + x;
            if (core.rotation == 1) i = (w-1-x)*h + y;
            if (core.rotation == 2) i = w*h-1-i;
            if (core.rotation == 3) i = x*h + (h-1-y);
            // These MD demos wipe and redraw the entire tile plane over 2-3
            // scans. Hold lit pixels through the intervening black scans.
            if (core.persistence) {
                if (!rgb && age[i]) { --age[i]; continue; }
                age[i] = rgb ? 2 : 0;
            }
            image[i] = rgb | 0xff000000u;
        }
    }
}
static size_t audio(const int16_t *data, size_t n) {
    size_t count = n < 4096 - core.samples ? n : 4096 - core.samples;
    if (data && count) {
        memcpy(pcm + 2 * core.samples, data, count * 4);
        core.samples += count;
    }
    return n;
}
static void sample(int16_t left, int16_t right) { int16_t p[] = {left, right}; audio(p, 1); }
static void poll(void) {}
static int16_t input(unsigned port, unsigned device, unsigned index, unsigned id) {
    if (port > 1 || index || (device & RETRO_DEVICE_MASK) != RETRO_DEVICE_JOYPAD) return 0;
    if (id == RETRO_DEVICE_ID_JOYPAD_MASK) return (int16_t)core.pads[port];
    return id < 16 && (core.pads[port] & (1u << id)) != 0;
}

void multi_close(void) {
    if (core.loaded) core.unload_game();
    if (core.initialized) core.deinit();
    if (core.module) UNLOAD(core.module);
    free(core.rom);
    free(core.path);
    free(core.module_path);
    free(core.system);
    memset(&core, 0, sizeof core);
}
bool multi_open(const char *module, const char *file, const char *system, const void *bytes, size_t size) {
    multi_close();
    if (!module || !file || !system) return false;
    core.module = open_module(module);
    if (!core.module) return false;
#define BIND(ret, name, args) core.name = (ret (*) args) LOOKUP(core.module, "retro_" #name); if (!core.name) goto fail;
    FUNCTIONS(BIND)
    if (core.api_version() != RETRO_API_VERSION) goto fail;
    core.system = strdup(system);
    core.path = strdup(file);
    core.module_path = strdup(module);
    if (!core.system || !core.path || !core.module_path) goto fail;
    core.set_environment(environment);
    core.set_video_refresh(video);
    core.set_audio_sample(sample);
    core.set_audio_sample_batch(audio);
    core.set_input_poll(poll);
    core.set_input_state(input);
    core.init();
    core.initialized = true;
    struct retro_system_info info = {0};
    core.get_system_info(&info);
    core.mgba = info.library_name && strcmp(info.library_name, "mGBA") == 0;
    struct retro_game_info game = {0};
    game.path = core.path;
    if (!info.need_fullpath) {
        if (!bytes || !size || size > 64*1024*1024) goto fail;
        core.rom = malloc(size);
        if (!core.rom) goto fail;
        memcpy(core.rom, bytes, size);
        game.data = core.rom;
        game.size = size;
    }
    if (!core.load_game(&game)) goto fail;
    core.loaded = true;
    if (bytes && size == 131072 &&
        !memcmp((const char *)bytes + 256, "SEGA MEGA DRIVE (C)MONTESLU 2026", 32)) {
        core.persistence = true;
        memset(age, 0, sizeof age);
    }
    // This homebrew was designed to be played with the handheld turned sideways.
    if (game.data && game.size >= 192 && !memcmp((const char *)game.data + 160, "BulletGBA5", 10)) {
        core.vertical_gba = true;
        core.rotation = 1;
    }
    core.set_controller_port_device(0, RETRO_DEVICE_JOYPAD);
    core.set_controller_port_device(1, RETRO_DEVICE_JOYPAD);
    core.get_system_av_info(&core.av);
    if (!isfinite(core.av.timing.fps) || core.av.timing.fps < 1 ||
        core.av.timing.fps > 240 || !(core.av.timing.sample_rate > 0)) goto fail;
    if (!core.width) {
        core.width = core.av.geometry.base_width;
        core.height = core.av.geometry.base_height;
        if (!core.width || !core.height || core.width > 1024 || core.height > 1024) goto fail;
        memset(image, 0, core.width * core.height * sizeof(*image));
    }
    return true;
fail:
    multi_close();
    return false;
}
bool multi_active(void) { return core.loaded; }
void multi_step(uint16_t first, uint16_t second) {
    if (core.vertical_gba) {
        first = (first & ~0xf0u) | ((first & 16) << 3) | ((first & 32) << 1)
              | ((first & 64) >> 2) | ((first & 128) >> 2);
    }
    core.pads[0] = first; core.pads[1] = second; core.samples = 0;
    core.run();
}
void multi_reset(void) { if (core.persistence) memset(age, 0, sizeof age); core.reset(); }
const uint32_t *multi_pixels(void) { return image; }
unsigned multi_width(void) { return core.width; }
unsigned multi_height(void) { return core.height; }
double multi_rate(void) { return core.av.timing.fps; }
double multi_hz(void) { return core.av.timing.sample_rate; }
const int16_t *multi_sound(void) { return pcm; }
size_t multi_samples(void) { return core.samples; }
void *multi_save(void) { return core.get_memory_data(RETRO_MEMORY_SAVE_RAM); }
size_t multi_save_size(void) { return core.get_memory_size(RETRO_MEMORY_SAVE_RAM); }
size_t multi_state_size(void) { return core.serialize_size(); }
bool multi_snapshot(void *data, size_t size) { return core.serialize(data, size); }
bool multi_restore(const void *data, size_t size) {
    const size_t current = core.serialize_size();
    if (size != current) {
        // mGBA reserves 128 KiB before the game first accesses its save chip.
        // The variable part is the chip data. Never pad or truncate the state.
        if (!core.mgba) return false;
        const size_t ram = multi_save_size();
        if (!ram || current <= ram || size < current - ram) return false;
        switch (size - (current - ram)) {
            case 512: case 8192: case 32768: case 65536: case 131072: break;
            default: return false;
        }
    }
    if (core.persistence) memset(age, 0, sizeof age);
    return core.unserialize(data, size);
}
