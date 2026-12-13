use std::fs::{self, File};
use std::io::Read;
use std::path::{Path, PathBuf};
use std::ptr;
use std::sync::atomic::Ordering;

use crate::ffi;
use crate::frb_generated::StreamSink;
use crate::jobs::{register_job, unregister_job};

/// status: 0 = healthy, 1 = warning / mismatch, 2 = corrupt / unreadable
#[derive(Debug, Clone)]
pub struct MediaHealthItem {
    pub name: String,
    pub full_path: String,
    pub parent_dir: String,
    pub relative_path: String,
    pub detected_format: String,
    pub width: i32,
    pub height: i32,
    pub duration_ms: i64,
    pub status: i32,
    pub detail: String,
}

#[derive(Debug, Clone)]
pub struct MediaHealthProgress {
    pub scanned_files: i32,
    pub healthy_count: i32,
    pub warning_count: i32,
    pub corrupt_count: i32,
    pub items: Vec<MediaHealthItem>,
    pub done: bool,
    pub error: Option<String>,
}

fn is_media_extension(ext: &str) -> bool {
    matches!(
        ext,
        "mp4"
            | "mkv"
            | "mov"
            | "webm"
            | "avi"
            | "m4v"
            | "flv"
            | "mp3"
            | "m4a"
            | "flac"
            | "wav"
            | "ogg"
            | "opus"
            | "jpg"
            | "jpeg"
            | "png"
            | "webp"
            | "gif"
            | "bmp"
            | "avif"
    )
}

fn detect_magic_kind(path: &Path) -> Option<&'static str> {
    let mut f = File::open(path).ok()?;
    let mut h = [0u8; 16];
    let n = f.read(&mut h).ok()?;
    if n >= 8 && &h[..8] == b"\x89PNG\r\n\x1a\n" {
        return Some("png");
    }
    if n >= 3 && h[0] == 0xFF && h[1] == 0xD8 && h[2] == 0xFF {
        return Some("jpg");
    }
    if n >= 12 && &h[..4] == b"RIFF" && &h[8..12] == b"WEBP" {
        return Some("webp");
    }
    if n >= 4 && &h[..4] == b"fLaC" {
        return Some("flac");
    }
    if n >= 4 && &h[..4] == b"\x1A\x45\xDF\xA3" {
        return Some("mkv/webm");
    }
    if n >= 12 && &h[4..8] == b"ftyp" {
        return Some("mp4/mov");
    }
    None
}

fn extension_matches_magic(ext: &str, magic: &str) -> bool {
    match magic {
        "png" => ext == "png",
        "jpg" => ext == "jpg" || ext == "jpeg",
        "webp" => ext == "webp",
        "flac" => ext == "flac",
        "mkv/webm" => ext == "mkv" || ext == "webm",
        "mp4/mov" => matches!(ext, "mp4" | "mov" | "m4v" | "m4a"),
        _ => true,
    }
}

pub fn scan_media_health_directory(
    job_id: String,
    root_dir: String,
    sink: StreamSink<MediaHealthProgress>,
) {
    let cancel_token = register_job(&job_id);
    std::thread::spawn(move || {
        let res = run_health_scan(&root_dir, &cancel_token, &sink);
        unregister_job(&job_id);
        if let Err(err) = res {
            let _ = sink.add(MediaHealthProgress {
                scanned_files: 0,
                healthy_count: 0,
                warning_count: 0,
                corrupt_count: 0,
                items: Vec::new(),
                done: true,
                error: Some(err),
            });
        }
    });
}

fn run_health_scan(
    root_dir: &str,
    cancel_token: &std::sync::atomic::AtomicI32,
    sink: &StreamSink<MediaHealthProgress>,
) -> Result<(), String> {
    let root = Path::new(root_dir);
    if !root.is_dir() {
        return Err("المجلد المحدد غير موجود".to_string());
    }

    let mut stack = vec![root.to_path_buf()];
    let mut media_files: Vec<PathBuf> = Vec::new();
    while let Some(dir) = stack.pop() {
        if cancel_token.load(Ordering::SeqCst) != 0 {
            return Err("تم إلغاء الفحص".to_string());
        }
        let entries = match fs::read_dir(&dir) {
            Ok(e) => e,
            Err(_) => continue,
        };
        for entry in entries.flatten() {
            let p = entry.path();
            if p.is_dir() {
                if p.file_name()
                    .and_then(|s| s.to_str())
                    .map(|s| s.starts_with('.'))
                    .unwrap_or(false)
                {
                    continue;
                }
                stack.push(p);
            } else if p.is_file() {
                let ext = p
                    .extension()
                    .and_then(|s| s.to_str())
                    .unwrap_or("")
                    .to_ascii_lowercase();
                if is_media_extension(&ext) {
                    media_files.push(p);
                }
            }
        }
    }

    let mut items = Vec::new();
    let mut scanned = 0i32;
    let mut healthy = 0i32;
    let mut warning = 0i32;
    let mut corrupt = 0i32;

    for p in media_files {
        if cancel_token.load(Ordering::SeqCst) != 0 {
            return Err("تم إلغاء الفحص".to_string());
        }
        scanned += 1;
        let full_path = p.to_string_lossy().into_owned();
        let name = p
            .file_name()
            .map(|s| s.to_string_lossy().into_owned())
            .unwrap_or_default();
        let parent_dir = p
            .parent()
            .map(|s| s.to_string_lossy().into_owned())
            .unwrap_or_else(|| root_dir.to_string());
        let relative_path = match p.strip_prefix(root) {
            Ok(rel) => format!("./{}", rel.to_string_lossy().replace('\\', "/")),
            Err(_) => full_path.clone(),
        };
        let ext = p
            .extension()
            .and_then(|s| s.to_str())
            .unwrap_or("")
            .to_ascii_lowercase();

        let size = fs::metadata(&p).map(|m| m.len()).unwrap_or(0);
        let (mut status, mut detected, mut w, mut h, mut dur, mut detail) = if size == 0 {
            (2, "empty".to_string(), 0, 0, 0, "حجم الملف صفر بايت".to_string())
        } else if let Ok(c_path) = ffi::to_cstring(&full_path) {
            let mut fmt_ptr: *mut libc::c_char = ptr::null_mut();
            let mut det_ptr: *mut libc::c_char = ptr::null_mut();
            let mut ww = 0i32;
            let mut hh = 0i32;
            let mut dd = 0i64;
            let st = unsafe {
                ffi::tamyiz_check_media_health(
                    c_path.as_ptr(),
                    &mut fmt_ptr,
                    &mut ww,
                    &mut hh,
                    &mut dd,
                    &mut det_ptr,
                )
            };
            let fmt_s = if !fmt_ptr.is_null() {
                let s = unsafe { ffi::cstr_to_string(fmt_ptr) };
                unsafe { ffi::tamyiz_free_cstr(fmt_ptr) };
                s
            } else {
                "unknown".to_string()
            };
            let det_s = if !det_ptr.is_null() {
                let s = unsafe { ffi::cstr_to_string(det_ptr) };
                unsafe { ffi::tamyiz_free_cstr(det_ptr) };
                s
            } else {
                String::new()
            };
            (st, fmt_s, ww, hh, dd, det_s)
        } else {
            (2, "error".to_string(), 0, 0, 0, "مسار غير صالح".to_string())
        };

        if status == 0 {
            if let Some(magic) = detect_magic_kind(&p) {
                if !extension_matches_magic(&ext, magic) {
                    status = 1;
                    detected = magic.to_string();
                    detail = format!("الامتداد .{ext} يخالف التوقيع الفعلي ({magic})");
                }
            }
        }
        let _ = (&mut w, &mut h, &mut dur);

        match status {
            0 => healthy += 1,
            1 => warning += 1,
            _ => corrupt += 1,
        }

        items.push(MediaHealthItem {
            name,
            full_path,
            parent_dir,
            relative_path,
            detected_format: detected,
            width: w,
            height: h,
            duration_ms: dur,
            status,
            detail,
        });

        if scanned % 6 == 0 {
            let _ = sink.add(MediaHealthProgress {
                scanned_files: scanned,
                healthy_count: healthy,
                warning_count: warning,
                corrupt_count: corrupt,
                items: items.clone(),
                done: false,
                error: None,
            });
        }
    }

    // Sort corrupt/warning first so issues appear immediately
    items.sort_by(|a, b| b.status.cmp(&a.status).then(a.name.cmp(&b.name)));

    let _ = sink.add(MediaHealthProgress {
        scanned_files: scanned,
        healthy_count: healthy,
        warning_count: warning,
        corrupt_count: corrupt,
        items,
        done: true,
        error: None,
    });
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn extension_magic_mismatch_is_caught() {
        let dir = std::env::temp_dir().join(format!("tamyiz_health_{}", std::process::id()));
        fs::create_dir_all(&dir).unwrap();
        let fake_png = dir.join("actually_jpeg.png");
        fs::write(&fake_png, &[0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10]).unwrap();
        let magic = detect_magic_kind(&fake_png).unwrap();
        assert_eq!(magic, "jpg");
        assert!(!extension_matches_magic("png", magic));
        let _ = fs::remove_dir_all(&dir);
    }
}
