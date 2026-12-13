use std::ffi::{CStr, CString};
use std::os::raw::{c_char, c_double, c_int, c_void};
use std::slice;

#[repr(C)]
pub struct TamyizProbeResult {
    pub format_name: *mut c_char,
    pub is_video: i32,
    pub duration_ms: i64,
    pub bitrate_kbps: i64,
    pub video_width: i32,
    pub video_height: i32,
    pub title: *mut c_char,
    pub artist: *mut c_char,
    pub album: *mut c_char,
    pub cover_data: *mut u8,
    pub cover_size: i32,
    pub cover_width: i32,
    pub cover_height: i32,
    pub cover_mime: *mut c_char,
    pub error_msg: *mut c_char,
}

#[repr(C)]
pub struct TamyizImageResult {
    pub data: *mut u8,
    pub size: i32,
    pub width: i32,
    pub height: i32,
    pub mime: *mut c_char,
    pub error_msg: *mut c_char,
}

#[repr(C)]
pub struct TamyizFrameBatchResult {
    pub items: *mut TamyizImageResult,
    pub count: i32,
    pub video_width: i32,
    pub video_height: i32,
    pub duration_ms: i64,
    pub error_msg: *mut c_char,
}

pub type TamyizProgressCb = Option<extern "C" fn(progress: c_double, userdata: *mut c_void)>;

extern "C" {
    pub fn tamyiz_probe_media(path: *const c_char) -> *mut TamyizProbeResult;
    pub fn tamyiz_free_probe_result(res: *mut TamyizProbeResult);

    pub fn tamyiz_capture_video_frame(
        path: *const c_char,
        timestamp_ms: i64,
        max_width: i32,
        cancel_flag: *const i32,
    ) -> *mut TamyizImageResult;

    pub fn tamyiz_normalize_image_bytes(
        input_data: *const u8,
        input_size: i32,
    ) -> *mut TamyizImageResult;

    pub fn tamyiz_free_image_result(res: *mut TamyizImageResult);

    pub fn tamyiz_save_cover_and_metadata(
        input_path: *const c_char,
        output_path: *const c_char,
        title: *const c_char,
        artist: *const c_char,
        album: *const c_char,
        cover_action: c_int,
        cover_data: *const u8,
        cover_size: i32,
        cover_mime: *const c_char,
        cancel_flag: *const i32,
        progress_cb: TamyizProgressCb,
        userdata: *mut c_void,
        error_out: *mut *mut c_char,
    ) -> i32;

    pub fn tamyiz_free_cstr(s: *mut c_char);

    pub fn tamyiz_extract_video_frames(
        path: *const c_char,
        timestamps_ms: *const i64,
        count: i32,
        max_width: i32,
        cancel_flag: *const i32,
        progress_cb: TamyizProgressCb,
        userdata: *mut c_void,
    ) -> *mut TamyizFrameBatchResult;

    pub fn tamyiz_free_frame_batch(batch: *mut TamyizFrameBatchResult);

    pub fn tamyiz_decode_image_to_rgb24(
        input_data: *const u8,
        input_size: i32,
    ) -> *mut TamyizImageResult;

    pub fn tamyiz_encode_rgb24_image(
        rgb_data: *const u8,
        width: i32,
        height: i32,
        is_png: i32,
    ) -> *mut TamyizImageResult;

    pub fn tamyiz_probe_video_details(path: *const c_char) -> *mut TamyizVideoDetails;
    pub fn tamyiz_free_video_details(res: *mut TamyizVideoDetails);

    pub fn tamyiz_sample_video_compare(
        path: *const c_char,
        timestamps_ms: *const i64,
        count: i32,
        preview_max_width: i32,
        cancel_flag: *const i32,
        progress_cb: TamyizProgressCb,
        userdata: *mut c_void,
    ) -> *mut TamyizCompareSampleBatch;

    pub fn tamyiz_free_compare_batch(batch: *mut TamyizCompareSampleBatch);

    pub fn tamyiz_deck_open(
        path: *const c_char,
        max_width: i32,
        out_duration_ms: *mut i64,
        out_src_width: *mut i32,
        out_src_height: *mut i32,
        out_fps: *mut f64,
        error_out: *mut *mut c_char,
    ) -> *mut c_void;

    pub fn tamyiz_deck_step(
        deck: *mut c_void,
        target_ms: i64,
        seek_first: i32,
        out_len: *mut i32,
        out_w: *mut i32,
        out_h: *mut i32,
        out_pts_ms: *mut i64,
        out_eof: *mut i32,
        error_out: *mut *mut c_char,
    ) -> *const u8;

    pub fn tamyiz_deck_close(deck: *mut c_void);

    pub fn tamyiz_lossless_trim(
        input_path: *const c_char,
        output_path: *const c_char,
        start_ms: i64,
        end_ms: i64,
        cancel_flag: *const i32,
        progress_cb: TamyizProgressCb,
        userdata: *mut c_void,
        error_out: *mut *mut c_char,
    ) -> i32;

    pub fn tamyiz_inspect_ff_metadata(
        input_path: *const c_char,
        out_format_name: *mut *mut c_char,
        out_entries_tsv: *mut *mut c_char,
        error_out: *mut *mut c_char,
    ) -> i32;

    pub fn tamyiz_strip_ff_metadata(
        input_path: *const c_char,
        output_path: *const c_char,
        error_out: *mut *mut c_char,
    ) -> i32;

    pub fn tamyiz_check_media_health(
        input_path: *const c_char,
        out_detected_format: *mut *mut c_char,
        out_width: *mut i32,
        out_height: *mut i32,
        out_duration_ms: *mut i64,
        out_detail: *mut *mut c_char,
    ) -> i32;

    pub fn tamyiz_compute_visual_dhash(
        input_path: *const c_char,
        is_video: i32,
        seek_ms: i64,
        out_hash: *mut u64,
        out_src_width: *mut i32,
        out_src_height: *mut i32,
        out_duration_ms: *mut i64,
        error_out: *mut *mut c_char,
    ) -> i32;
}

#[repr(C)]
pub struct TamyizVideoDetails {
    pub codec_name: *mut c_char,
    pub width: i32,
    pub height: i32,
    pub fps: f64,
    pub bitrate_kbps: i64,
    pub duration_ms: i64,
    pub file_size_bytes: i64,
    pub error_msg: *mut c_char,
}

#[repr(C)]
pub struct TamyizCompareSample {
    pub luma_data: *mut u8,
    pub luma_width: i32,
    pub luma_height: i32,
    pub preview_bytes: *mut u8,
    pub preview_size: i32,
    pub preview_width: i32,
    pub preview_height: i32,
}

#[repr(C)]
pub struct TamyizCompareSampleBatch {
    pub items: *mut TamyizCompareSample,
    pub count: i32,
    pub error_msg: *mut c_char,
}

pub unsafe fn cstr_to_string(ptr: *const c_char) -> String {
    if ptr.is_null() {
        return String::new();
    }
    CStr::from_ptr(ptr).to_string_lossy().into_owned()
}

pub fn to_cstring(s: &str) -> Result<CString, String> {
    CString::new(s).map_err(|_| "String contains interior NUL byte".to_string())
}

pub unsafe fn copy_bytes(ptr: *const u8, len: i32) -> Vec<u8> {
    if ptr.is_null() || len <= 0 {
        return Vec::new();
    }
    slice::from_raw_parts(ptr, len as usize).to_vec()
}
