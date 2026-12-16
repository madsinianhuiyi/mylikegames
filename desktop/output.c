#include "../fc/bridge.h"
#include <string.h>
#include "multi.h"

static double sample_rate(void) { return multi_active() ? multi_hz() : fc_hz(); }
static const int16_t *audio_buffer(void) { return multi_active() ? multi_sound() : fc_sound(); }

#define SLOTS 6
#define CAPACITY (4096 * 4)

#if defined(_WIN32)
#include <windows.h>
#include <mmsystem.h>
#define EXPORT __declspec(dllexport)
static HWAVEOUT device;
static WAVEHDR buffers[SLOTS];
static char samples[SLOTS][CAPACITY];

EXPORT void sound_stop(void) {
    if (!device) return;
    waveOutReset(device);
    for (int index = 0; index < SLOTS; ++index) {
        if (buffers[index].dwFlags & WHDR_PREPARED)
            waveOutUnprepareHeader(device, &buffers[index], sizeof(WAVEHDR));
    }
    waveOutClose(device);
    device = NULL;
}

EXPORT bool sound_start(void) {
    sound_stop();
    DWORD rate = (DWORD)(sample_rate() + 0.5);
    WAVEFORMATEX format = {WAVE_FORMAT_PCM, 2, rate, rate * 4, 4, 16, 0};
    if (waveOutOpen(&device, WAVE_MAPPER, &format, 0, 0, CALLBACK_NULL) != MMSYSERR_NOERROR) {
        device = NULL;
        return false;
    }
    memset(buffers, 0, sizeof(buffers));
    for (int index = 0; index < SLOTS; ++index) {
        buffers[index].lpData = samples[index];
        buffers[index].dwBufferLength = CAPACITY;
        if (waveOutPrepareHeader(device, &buffers[index], sizeof(WAVEHDR)) != MMSYSERR_NOERROR) {
            sound_stop();
            return false;
        }
    }
    return true;
}

static void play_audio(size_t bytes) {
    if (!device) return;
    for (int index = 0; index < SLOTS; ++index) {
        WAVEHDR *buffer = &buffers[index];
        if (buffer->dwFlags & WHDR_INQUEUE) continue;
        memcpy(buffer->lpData, audio_buffer(), bytes);
        buffer->dwBufferLength = (DWORD)bytes;
        waveOutWrite(device, buffer, sizeof(WAVEHDR));
        return;
    }
}
#else
#include <AudioToolbox/AudioToolbox.h>
#include <stdatomic.h>
#define EXPORT __attribute__((visibility("default")))
static AudioQueueRef device;
static AudioQueueBufferRef buffers[SLOTS];
static atomic_bool busy[SLOTS];
static unsigned primed;

static void did_play(void *context, AudioQueueRef queue, AudioQueueBufferRef buffer) {
    atomic_store((atomic_bool *)buffer->mUserData, false);
}

EXPORT void sound_stop(void) {
    if (!device) return;
    AudioQueueDispose(device, true);
    device = NULL;
}

EXPORT bool sound_start(void) {
    sound_stop();
    AudioStreamBasicDescription format = {
        .mSampleRate = sample_rate(), .mFormatID = kAudioFormatLinearPCM,
        .mFormatFlags = kLinearPCMFormatFlagIsSignedInteger | kLinearPCMFormatFlagIsPacked,
        .mBytesPerPacket = 4, .mFramesPerPacket = 1, .mBytesPerFrame = 4,
        .mChannelsPerFrame = 2, .mBitsPerChannel = 16
    };
    if (AudioQueueNewOutput(&format, did_play, NULL, NULL, NULL, 0, &device)) {
        device = NULL;
        return false;
    }
    primed = 0;
    for (int index = 0; index < SLOTS; ++index) {
        if (AudioQueueAllocateBuffer(device, CAPACITY, &buffers[index])) {
            sound_stop();
            return false;
        }
        atomic_store(&busy[index], false);
        buffers[index]->mUserData = &busy[index];
    }
    return true;
}

static void play_audio(size_t bytes) {
    if (!device) return;
    for (int index = 0; index < SLOTS; ++index) {
        if (atomic_exchange(&busy[index], true)) continue;
        AudioQueueBufferRef buffer = buffers[index];
        memcpy(buffer->mAudioData, audio_buffer(), bytes);
        buffer->mAudioDataByteSize = (UInt32)bytes;
        if (AudioQueueEnqueueBuffer(device, buffer, 0, NULL)) {
            atomic_store(&busy[index], false);
        } else if (primed < 2 && ++primed == 2) {
            AudioQueueStart(device, NULL);
        }
        return;
    }
}
#endif

EXPORT void arcade_close(void) {
    sound_stop();
    if (multi_active()) multi_close();
    else fc_close();
}

EXPORT bool arcade_load(const char *name, const void *data, size_t length) {
    arcade_close();
    return fc_load_bytes(name, data, length);
}
EXPORT bool arcade_open_system(const char *module, const char *file, const char *system,
                               const void *bytes, size_t length) {
    arcade_close();
    return multi_open(module, file, system, bytes, length);
}
EXPORT void arcade_reset(void) {
    if (multi_active()) multi_reset();
    else fc_reset();
}
EXPORT size_t arcade_samples(void) { return multi_active() ? multi_samples() : fc_samples(); }
EXPORT void arcade_step(uint16_t first, uint16_t second) {
    if (multi_active()) multi_step(first, second);
    else fc_step(first, second);
    size_t bytes = arcade_samples() * 4;
    if (bytes && bytes <= CAPACITY) play_audio(bytes);
}
EXPORT const uint32_t *arcade_pixels(void) {
    if (multi_active()) return multi_pixels();
    static uint32_t opaque[640 * 240];
    unsigned count = fc_width() * fc_height();
    const uint32_t *source = fc_pixels();
    for (unsigned index = 0; index < count; ++index) opaque[index] = source[index] | 0xff000000u;
    return opaque;
}
EXPORT unsigned arcade_width(void) { return multi_active() ? multi_width() : fc_width(); }
EXPORT unsigned arcade_height(void) { return multi_active() ? multi_height() : fc_height(); }
EXPORT double arcade_rate(void) { return multi_active() ? multi_rate() : fc_rate(); }
EXPORT uint8_t *arcade_ram(void) { return multi_active() ? NULL : fc_ram(); }
EXPORT void *arcade_save(void) { return multi_active() ? multi_save() : fc_save(); }
EXPORT size_t arcade_save_size(void) { return multi_active() ? multi_save_size() : fc_save_size(); }
EXPORT void arcade_clear(void) { if (!multi_active()) fc_clear(); }
EXPORT void arcade_enable(const char *code) { if (!multi_active()) fc_enable(code); }

#include "libretro.h"
EXPORT size_t arcade_state_size(void) { return multi_active() ? multi_state_size() : retro_serialize_size(); }
EXPORT bool arcade_snapshot(void *data, size_t size) {
    if (!data || !size || size != arcade_state_size()) return false;
    return multi_active() ? multi_snapshot(data, size) : retro_serialize(data, size);
}
EXPORT bool arcade_restore(const void *data, size_t size) {
    if (!data || !size) return false;
    if (multi_active()) return multi_restore(data, size);
    return size == retro_serialize_size() && retro_unserialize(data, size);
}
