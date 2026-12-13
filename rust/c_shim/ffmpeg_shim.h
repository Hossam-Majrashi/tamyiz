#ifndef TAMYIZ_FFMPEG_SHIM_H
#define TAMYIZ_FFMPEG_SHIM_H

#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct {
    char* format_name;
    int32_t is_video;
    int64_t duration_ms;
    int64_t bitrate_kbps;
    int32_t video_width;
    int32_t video_height;
    char* title;
    char* artist;
    char* album;
    uint8_t* cover_data;
    int32_t cover_size;
    int32_t cover_width;
    int32_t cover_height;
    char* cover_mime;
    char* error_msg;
} TamyizProbeResult;

typedef struct {
    uint8_t* data;
    int32_t size;
    int32_t width;
    int32_t height;
    char* mime;
    char* error_msg;
} TamyizImageResult;

typedef void (*TamyizProgressCb)(double progress, void* userdata);

TamyizProbeResult* tamyiz_probe_media(const char* path);
void tamyiz_free_probe_result(TamyizProbeResult* res);

TamyizImageResult* tamyiz_capture_video_frame(
    const char* path,
    int64_t timestamp_ms,
    int32_t max_width,
    const volatile int32_t* cancel_flag
);

TamyizImageResult* tamyiz_normalize_image_bytes(
    const uint8_t* input_data,
    int32_t input_size
);

void tamyiz_free_image_result(TamyizImageResult* res);

// cover_action: 0 = keep existing, 1 = delete cover, 2 = replace with cover_data
int32_t tamyiz_save_cover_and_metadata(
    const char* input_path,
    const char* output_path,
    const char* title,
    const char* artist,
    const char* album,
    int32_t cover_action,
    const uint8_t* cover_data,
    int32_t cover_size,
    const char* cover_mime,
    const volatile int32_t* cancel_flag,
    TamyizProgressCb progress_cb,
    void* userdata,
    char** error_out
);

void tamyiz_free_cstr(char* s);

typedef struct {
    TamyizImageResult* items;
    int32_t count;
    int32_t video_width;
    int32_t video_height;
    int64_t duration_ms;
    char* error_msg;
} TamyizFrameBatchResult;

TamyizFrameBatchResult* tamyiz_extract_video_frames(
    const char* path,
    const int64_t* timestamps_ms,
    int32_t count,
    int32_t max_width,
    const volatile int32_t* cancel_flag,
    TamyizProgressCb progress_cb,
    void* userdata
);

void tamyiz_free_frame_batch(TamyizFrameBatchResult* batch);

TamyizImageResult* tamyiz_decode_image_to_rgb24(
    const uint8_t* input_data,
    int32_t input_size
);

TamyizImageResult* tamyiz_encode_rgb24_image(
    const uint8_t* rgb_data,
    int32_t width,
    int32_t height,
    int32_t is_png
);

typedef struct {
    char* codec_name;
    int32_t width;
    int32_t height;
    double fps;
    int64_t bitrate_kbps;
    int64_t duration_ms;
    int64_t file_size_bytes;
    char* error_msg;
} TamyizVideoDetails;

typedef struct {
    uint8_t* luma_data;
    int32_t luma_width;
    int32_t luma_height;
    uint8_t* preview_bytes;
    int32_t preview_size;
    int32_t preview_width;
    int32_t preview_height;
} TamyizCompareSample;

typedef struct {
    TamyizCompareSample* items;
    int32_t count;
    char* error_msg;
} TamyizCompareSampleBatch;

TamyizVideoDetails* tamyiz_probe_video_details(const char* path);
void tamyiz_free_video_details(TamyizVideoDetails* res);

TamyizCompareSampleBatch* tamyiz_sample_video_compare(
    const char* path,
    const int64_t* timestamps_ms,
    int32_t count,
    int32_t preview_max_width,
    const volatile int32_t* cancel_flag,
    TamyizProgressCb progress_cb,
    void* userdata
);

void tamyiz_free_compare_batch(TamyizCompareSampleBatch* batch);

typedef struct TamyizVideoDeck TamyizVideoDeck;

TamyizVideoDeck* tamyiz_deck_open(
    const char* path,
    int32_t max_width,
    int64_t* out_duration_ms,
    int32_t* out_src_width,
    int32_t* out_src_height,
    double* out_fps,
    char** error_out
);

const uint8_t* tamyiz_deck_step(
    TamyizVideoDeck* deck,
    int64_t target_ms,
    int32_t seek_first,
    int32_t* out_len,
    int32_t* out_w,
    int32_t* out_h,
    int64_t* out_pts_ms,
    int32_t* out_eof,
    char** error_out
);

void tamyiz_deck_close(TamyizVideoDeck* deck);

int32_t tamyiz_lossless_trim(
    const char* input_path,
    const char* output_path,
    int64_t start_ms,
    int64_t end_ms,
    const volatile int32_t* cancel_flag,
    TamyizProgressCb progress_cb,
    void* userdata,
    char** error_out
);

int32_t tamyiz_inspect_ff_metadata(
    const char* input_path,
    char** out_format_name,
    char** out_entries_tsv,
    char** error_out
);

int32_t tamyiz_strip_ff_metadata(
    const char* input_path,
    const char* output_path,
    char** error_out
);

// status: 0 = ok, 1 = truncated/decode warning, 2 = corrupt/unreadable
int32_t tamyiz_check_media_health(
    const char* input_path,
    char** out_detected_format,
    int32_t* out_width,
    int32_t* out_height,
    int64_t* out_duration_ms,
    char** out_detail
);

int32_t tamyiz_compute_visual_dhash(
    const char* input_path,
    int32_t is_video,
    int64_t seek_ms,
    uint64_t* out_hash,
    int32_t* out_src_width,
    int32_t* out_src_height,
    int64_t* out_duration_ms,
    char** error_out
);

#ifdef __cplusplus
}
#endif

#endif
