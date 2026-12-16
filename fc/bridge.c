#include "bridge.h"
#include "libretro.h"
#include <string.h>

// The pinned core accumulates these flags with |=, even across unloads.
// A RAM-less MMC3 board must not inherit the previous cartridge's WRAM.
extern uint8_t mmc3opts;

// Borrowed core buffers are only valid during the callbacks.
static uint32_t image[640*240];
static int16_t pcm[4096*2];
static size_t frames;
static unsigned width,height;
static uint16_t pads[2];
static bool active,initialized;
static struct retro_game_info_ext *loading;
static struct retro_system_av_info av;
static void video(const void *data,unsigned w,unsigned h,size_t pitch) {
    if(!data || w>640 || h>240 || pitch<w*4) return;
    for (unsigned y=0;y<h;y++) memcpy(image+y*w,(const char *)data+y*pitch,w*4);
    width=w; height=h;
}
static size_t audio(const int16_t *data,size_t n) {
    size_t copy=n<4096-frames?n:4096-frames;
    if (data && copy) { memcpy(pcm+2*frames,data,copy*4); frames+=copy; }
    return n;
}
static void sample(int16_t l,int16_t r) { int16_t pair[]={l,r}; audio(pair,1); }
static void poll(void) {}
static int16_t input(unsigned port,unsigned device,unsigned index,unsigned id) {
    if(port>=2 || device!=RETRO_DEVICE_JOYPAD || index) return 0;
    if(id==RETRO_DEVICE_ID_JOYPAD_MASK) return (int16_t)pads[port];
    return id<16 && ((pads[port]>>id)&1);
}
static bool environment(unsigned cmd, void *data) {
    switch(cmd) {
        case RETRO_ENVIRONMENT_GET_GAME_INFO_EXT:
            if (!loading) return false;
            *(struct retro_game_info_ext **)data=loading;
            return true;
        case RETRO_ENVIRONMENT_SET_PIXEL_FORMAT: return *(enum retro_pixel_format*)data==RETRO_PIXEL_FORMAT_XRGB8888;
        case RETRO_ENVIRONMENT_GET_INPUT_BITMASKS: return true;
        case RETRO_ENVIRONMENT_GET_CAN_DUPE: *(bool*)data=true; return true;
        case RETRO_ENVIRONMENT_GET_VARIABLE_UPDATE: *(bool*)data=false; return true;
        case RETRO_ENVIRONMENT_GET_VARIABLE: ((struct retro_variable*)data)->value=NULL; return false;
        case RETRO_ENVIRONMENT_SET_SYSTEM_AV_INFO: av=*(struct retro_system_av_info*)data; return true;
        default: return false;
    }
}
void fc_close(void) {
    if(active) { retro_cheat_reset(); retro_unload_game(); active=false; }
    if(initialized) { retro_deinit(); initialized=false; }
    width=height=frames=0; pads[0]=pads[1]=0;
}
bool fc_load(const char *path) {
    return fc_load_bytes(path, NULL, 0);
}
bool fc_load_bytes(const char *path, const void *bytes, size_t length) {
    fc_close();
    mmc3opts = 0;
    retro_set_environment(environment);
    retro_set_video_refresh(video);
    retro_set_audio_sample(sample);
    retro_set_audio_sample_batch(audio);
    retro_set_input_poll(poll);
    retro_set_input_state(input);
    retro_init(); initialized=true;
    struct retro_game_info game={.path=path};
    struct retro_game_info_ext info={.full_path=path,.data=bytes,.size=length};
    // The core reads non-persistent data synchronously during retro_load_game.
    loading=bytes ? &info : NULL;
    active=retro_load_game(&game);
    loading=NULL;
    if (!active) { fc_close(); return false; }
    retro_set_controller_port_device(0,RETRO_DEVICE_JOYPAD);
    retro_set_controller_port_device(1,RETRO_DEVICE_JOYPAD);
    retro_get_system_av_info(&av);
    return true;
}
void fc_step(uint16_t one,uint16_t two) {
    pads[0]=one; pads[1]=two; frames=0;
    if(active) retro_run();
}
void fc_reset(void) { if(active) retro_reset(); }
void fc_clear(void) { if(active) retro_cheat_reset(); }
void fc_enable(const char *code) { if(active) retro_cheat_set(0,true,code); }
const uint32_t *fc_pixels(void) { return image; }
unsigned fc_width(void) { return width; }
unsigned fc_height(void) { return height; }
double fc_rate(void) { return av.timing.fps; }
double fc_hz(void) { return av.timing.sample_rate; }
const int16_t *fc_sound(void) { return pcm; }
size_t fc_samples(void) { return frames; }
uint8_t *fc_ram(void) { return retro_get_memory_data(RETRO_MEMORY_SYSTEM_RAM); }
void *fc_save(void) { return retro_get_memory_data(RETRO_MEMORY_SAVE_RAM); }
size_t fc_save_size(void) { return retro_get_memory_size(RETRO_MEMORY_SAVE_RAM); }
