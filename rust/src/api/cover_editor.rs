use std::ffi::c_void;
use std::fs;
use std::os::raw::{c_char, c_double};
use std::path::{Path, PathBuf};

use crate::ffi;
use crate::frb_generated::StreamSink;
use crate::jobs::{cancel_job_by_id, register_job, unregister_job};

pub fn cancel_job(job_id: String) -> bool {
    cancel_job_by_id(&job_id)
}

#[derive(Debug, Clone)]
pub struct MediaCoverInfo {
    pub format_name: String,
    pub is_video: bool,
    pub duration_ms: i64,
    pub bitrate_kbps: i64,
    pub video_width: i32,
    pub video_height: i32,
    pub title: String,
    pub artist: String,
    pub album: String,
    pub cover_bytes: Option<Vec<u8>>,
    pub cover_width: i32,
    pub cover_height: i32,
    pub cover_mime: String,
}

#[derive(Debug, Clone)]
pub struct ImagePayload {
    pub bytes: Vec<u8>,
    pub width: i32,
    pub height: i32,
    pub mime: String,
}

#[derive(Debug, Clone)]
pub enum CoverSaveAction {
    Keep,
    Delete,
    Replace,
}

#[derive(Debug, Clone)]
pub struct CoverSaveProgress {
    pub progress: f64,
    pub done: bool,
    pub output_path: Option<String>,
    pub error: Option<String>,
}

pub fn probe_media_cover(path: String) -> Result<MediaCoverInfo, String> {
    let c_path = ffi::to_cstring(&path)?;
    unsafe {
        let ptr = ffi::tamyiz_probe_media(c_path.as_ptr());
        if ptr.is_null() {
            return Err("Out of memory probing media file".to_string());
        }
        let res = &*ptr;
        if !res.error_msg.is_null() {
            let err = ffi::cstr_to_string(res.error_msg);
            ffi::tamyiz_free_probe_result(ptr);
            return Err(err);
        }

        let cover_bytes = if !res.cover_data.is_null() && res.cover_size > 0 {
            Some(ffi::copy_bytes(res.cover_data, res.cover_size))
        } else {
            None
        };

        let info = MediaCoverInfo {
            format_name: ffi::cstr_to_string(res.format_name),
            is_video: res.is_video != 0,
            duration_ms: res.duration_ms,
            bitrate_kbps: res.bitrate_kbps,
            video_width: res.video_width,
            video_height: res.video_height,
            title: ffi::cstr_to_string(res.title),
            artist: ffi::cstr_to_string(res.artist),
            album: ffi::cstr_to_string(res.album),
            cover_bytes,
            cover_width: res.cover_width,
            cover_height: res.cover_height,
            cover_mime: ffi::cstr_to_string(res.cover_mime),
        };
        ffi::tamyiz_free_probe_result(ptr);
        Ok(info)
    }
}

pub fn capture_video_frame(
    job_id: String,
    path: String,
    timestamp_ms: i64,
    max_width: i32,
) -> Result<ImagePayload, String> {
    let c_path = ffi::to_cstring(&path)?;
    let cancel_token = register_job(&job_id);
    let result = unsafe {
        let ptr = ffi::tamyiz_capture_video_frame(
            c_path.as_ptr(),
            timestamp_ms,
            max_width,
            cancel_token.as_ptr(),
        );
        if ptr.is_null() {
            Err("Out of memory capturing video frame".to_string())
        } else {
            let res = &*ptr;
            let out = if !res.error_msg.is_null() {
                Err(ffi::cstr_to_string(res.error_msg))
            } else {
                Ok(ImagePayload {
                    bytes: ffi::copy_bytes(res.data, res.size),
                    width: res.width,
                    height: res.height,
                    mime: ffi::cstr_to_string(res.mime),
                })
            };
            ffi::tamyiz_free_image_result(ptr);
            out
        }
    };
    unregister_job(&job_id);
    result
}

pub fn inspect_cover_image(bytes: Vec<u8>) -> Result<ImagePayload, String> {
    if bytes.is_empty() {
        return Err("Empty image payload".to_string());
    }
    unsafe {
        let ptr = ffi::tamyiz_normalize_image_bytes(bytes.as_ptr(), bytes.len() as i32);
        if ptr.is_null() {
            return Err("Out of memory inspecting cover image".to_string());
        }
        let res = &*ptr;
        let out = if !res.error_msg.is_null() {
            Err(ffi::cstr_to_string(res.error_msg))
        } else {
            Ok(ImagePayload {
                bytes: ffi::copy_bytes(res.data, res.size),
                width: res.width,
                height: res.height,
                mime: ffi::cstr_to_string(res.mime),
            })
        };
        ffi::tamyiz_free_image_result(ptr);
        out
    }
}

struct ProgressBridge<'a> {
    sink: &'a StreamSink<CoverSaveProgress>,
}

extern "C" fn on_save_progress(progress: c_double, userdata: *mut c_void) {
    if userdata.is_null() {
        return;
    }
    let bridge = unsafe { &*(userdata as *const ProgressBridge<'_>) };
    let _ = bridge.sink.add(CoverSaveProgress {
        progress,
        done: false,
        output_path: None,
        error: None,
    });
}

fn build_temp_output_path(target_path: &Path) -> PathBuf {
    let parent = target_path.parent().unwrap_or_else(|| Path::new("."));
    let stem = target_path
        .file_stem()
        .and_then(|s| s.to_str())
        .unwrap_or("tamyiz_out");
    let ext = target_path
        .extension()
        .and_then(|s| s.to_str())
        .unwrap_or("tmp");
    let pid = std::process::id();
    parent.join(format!(".{stem}.tamyiz_{pid}.{ext}"))
}

pub fn save_cover_and_metadata(
    job_id: String,
    input_path: String,
    output_path: String,
    title: String,
    artist: String,
    album: String,
    cover_action: CoverSaveAction,
    cover_bytes: Option<Vec<u8>>,
    cover_mime: String,
    sink: StreamSink<CoverSaveProgress>,
) -> Result<(), String> {
    let cancel_token = register_job(&job_id);
    let target = PathBuf::from(&output_path);
    let temp_output = build_temp_output_path(&target);
    let temp_str = temp_output.to_string_lossy().into_owned();

    let c_in = ffi::to_cstring(&input_path)?;
    let c_out = ffi::to_cstring(&temp_str)?;
    let c_title = ffi::to_cstring(&title)?;
    let c_artist = ffi::to_cstring(&artist)?;
    let c_album = ffi::to_cstring(&album)?;
    let c_mime = ffi::to_cstring(&cover_mime)?;

    let action_code = match cover_action {
        CoverSaveAction::Keep => 0,
        CoverSaveAction::Delete => 1,
        CoverSaveAction::Replace => 2,
    };

    let (cover_ptr, cover_len) = match &cover_bytes {
        Some(bytes) if !bytes.is_empty() => (bytes.as_ptr(), bytes.len() as i32),
        _ => (std::ptr::null(), 0),
    };

    let _ = sink.add(CoverSaveProgress {
        progress: 0.0,
        done: false,
        output_path: None,
        error: None,
    });

    let bridge = ProgressBridge { sink: &sink };
    let mut err_ptr: *mut c_char = std::ptr::null_mut();

    let rc = unsafe {
        ffi::tamyiz_save_cover_and_metadata(
            c_in.as_ptr(),
            c_out.as_ptr(),
            c_title.as_ptr(),
            c_artist.as_ptr(),
            c_album.as_ptr(),
            action_code,
            cover_ptr,
            cover_len,
            c_mime.as_ptr(),
            cancel_token.as_ptr(),
            Some(on_save_progress),
            (&bridge as *const ProgressBridge<'_>) as *mut c_void,
            &mut err_ptr,
        )
    };

    unregister_job(&job_id);

    if rc != 0 {
        let _ = fs::remove_file(&temp_output);
        let msg = unsafe {
            let s = ffi::cstr_to_string(err_ptr);
            ffi::tamyiz_free_cstr(err_ptr);
            if s.is_empty() {
                "Failed to save file".to_string()
            } else {
                s
            }
        };
        let _ = sink.add(CoverSaveProgress {
            progress: 0.0,
            done: true,
            output_path: None,
            error: Some(msg.clone()),
        });
        return Err(msg);
    }

    if let Err(e) = fs::rename(&temp_output, &target) {
        // Fallback copy+remove across filesystems
        if let Err(copy_err) = fs::copy(&temp_output, &target) {
            let _ = fs::remove_file(&temp_output);
            let msg = format!("Failed to write output file: {e}; {copy_err}");
            let _ = sink.add(CoverSaveProgress {
                progress: 0.0,
                done: true,
                output_path: None,
                error: Some(msg.clone()),
            });
            return Err(msg);
        }
        let _ = fs::remove_file(&temp_output);
    }

    let _ = sink.add(CoverSaveProgress {
        progress: 1.0,
        done: true,
        output_path: Some(output_path),
        error: None,
    });
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::process::Command;
    use std::sync::atomic::AtomicI32;

    fn run_ffmpeg(args: &[&str]) {
        let status = Command::new("ffmpeg")
            .arg("-y")
            .args(args)
            .status()
            .expect("ffmpeg CLI available for Rust integration test");
        assert!(status.success(), "ffmpeg failed for args: {args:?}");
    }

    fn save_sync(
        in_path: &Path,
        out_path: &Path,
        title: &str,
        artist: &str,
        album: &str,
        action: CoverSaveAction,
        cover: Option<Vec<u8>>,
        mime: &str,
    ) -> Result<(), String> {
        let c_in = ffi::to_cstring(&in_path.to_string_lossy())?;
        let c_out = ffi::to_cstring(&out_path.to_string_lossy())?;
        let c_title = ffi::to_cstring(title)?;
        let c_artist = ffi::to_cstring(artist)?;
        let c_album = ffi::to_cstring(album)?;
        let c_mime = ffi::to_cstring(mime)?;
        let action_code = match action {
            CoverSaveAction::Keep => 0,
            CoverSaveAction::Delete => 1,
            CoverSaveAction::Replace => 2,
        };
        let (ptr, len) = match &cover {
            Some(b) => (b.as_ptr(), b.len() as i32),
            None => (std::ptr::null(), 0),
        };
        let cancel = AtomicI32::new(0);
        let mut err_ptr: *mut c_char = std::ptr::null_mut();
        let rc = unsafe {
            ffi::tamyiz_save_cover_and_metadata(
                c_in.as_ptr(),
                c_out.as_ptr(),
                c_title.as_ptr(),
                c_artist.as_ptr(),
                c_album.as_ptr(),
                action_code,
                ptr,
                len,
                c_mime.as_ptr(),
                cancel.as_ptr(),
                None,
                std::ptr::null_mut(),
                &mut err_ptr,
            )
        };
        if rc != 0 {
            let msg = unsafe {
                let s = ffi::cstr_to_string(err_ptr);
                ffi::tamyiz_free_cstr(err_ptr);
                s
            };
            return Err(msg);
        }
        Ok(())
    }

    #[test]
    fn roundtrip_cover_and_metadata_all_formats() {
        let dir = std::env::temp_dir().join(format!("tamyiz_test_{}", std::process::id()));
        let _ = fs::remove_dir_all(&dir);
        fs::create_dir_all(&dir).unwrap();

        let cover_jpg = dir.join("cover.jpg");
        run_ffmpeg(&[
            "-f", "lavfi", "-i", "color=c=0x22C48A:s=120x160:d=0.1",
            "-frames:v", "1", cover_jpg.to_str().unwrap(),
        ]);
        let cover_bytes = fs::read(&cover_jpg).unwrap();
        let inspected = inspect_cover_image(cover_bytes.clone()).unwrap();
        assert_eq!(inspected.width, 120);
        assert_eq!(inspected.height, 160);
        assert_eq!(inspected.mime, "image/jpeg");

        for ext in ["mp3", "m4a", "flac"] {
            let src = dir.join(format!("sample.{ext}"));
            let out1 = dir.join(format!("out1.{ext}"));
            let out2 = dir.join(format!("out2.{ext}"));
            run_ffmpeg(&[
                "-f", "lavfi", "-i", "sine=frequency=440:duration=1",
                src.to_str().unwrap(),
            ]);

            save_sync(
                &src,
                &out1,
                "عنوان عربي",
                "فنان التجربة",
                "ألبوم تمييز",
                CoverSaveAction::Replace,
                Some(cover_bytes.clone()),
                "image/jpeg",
            )
            .unwrap_or_else(|e| panic!("replace failed for {ext}: {e}"));

            let info = probe_media_cover(out1.to_string_lossy().into_owned()).unwrap();
            assert!(!info.is_video, "{ext} should not be video");
            assert_eq!(info.title, "عنوان عربي");
            assert_eq!(info.artist, "فنان التجربة");
            assert_eq!(info.album, "ألبوم تمييز");
            assert!(info.cover_bytes.is_some(), "{ext} missing cover after save");
            assert_eq!(info.cover_width, 120);
            assert_eq!(info.cover_height, 160);

            save_sync(
                &out1,
                &out2,
                "عنوان جديد",
                "",
                "ألبوم",
                CoverSaveAction::Delete,
                None,
                "",
            )
            .unwrap_or_else(|e| panic!("delete failed for {ext}: {e}"));

            let info2 = probe_media_cover(out2.to_string_lossy().into_owned()).unwrap();
            assert_eq!(info2.title, "عنوان جديد");
            assert_eq!(info2.artist, "");
            assert!(info2.cover_bytes.is_none(), "{ext} cover should be deleted");
        }

        for ext in ["mp4", "mkv"] {
            let src = dir.join(format!("sample.{ext}"));
            let out1 = dir.join(format!("out1.{ext}"));
            run_ffmpeg(&[
                "-f", "lavfi", "-i", "testsrc=size=320x180:rate=24:duration=2",
                "-f", "lavfi", "-i", "sine=frequency=440:duration=2",
                "-c:v", "mpeg4", "-c:a", "aac",
                src.to_str().unwrap(),
            ]);

            let frame = capture_video_frame(
                "test_cap".to_string(),
                src.to_string_lossy().into_owned(),
                800,
                240,
            )
            .unwrap();
            assert!(!frame.bytes.is_empty());
            assert_eq!(frame.width, 240);

            save_sync(
                &src,
                &out1,
                "محاضرة فيديو",
                "المحاضر",
                "سلسلة",
                CoverSaveAction::Replace,
                Some(frame.bytes.clone()),
                "image/jpeg",
            )
            .unwrap_or_else(|e| panic!("video save failed for {ext}: {e}"));

            let info = probe_media_cover(out1.to_string_lossy().into_owned()).unwrap();
            assert!(info.is_video, "{ext} should be detected as video");
            assert_eq!(info.video_width, 320);
            assert_eq!(info.video_height, 180);
            assert_eq!(info.title, "محاضرة فيديو");
            assert!(info.cover_bytes.is_some(), "{ext} missing cover after save");
        }

        let _ = fs::remove_dir_all(&dir);
    }
}
