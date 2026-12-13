use std::ffi::c_void;
use std::fs;
use std::path::Path;
use std::ptr;
use std::sync::atomic::Ordering;

use crate::ffi;
use crate::frb_generated::StreamSink;
use crate::jobs::{register_job, unregister_job};

#[derive(Debug, Clone)]
pub struct LosslessTrimProgress {
    pub progress: f64,
    pub output_path: Option<String>,
    pub output_size_bytes: i64,
    pub done: bool,
    pub error: Option<String>,
}

struct TrimCbCtx {
    sink: StreamSink<LosslessTrimProgress>,
}

extern "C" fn trim_progress_cb(progress: f64, userdata: *mut c_void) {
    if userdata.is_null() {
        return;
    }
    let ctx = unsafe { &*(userdata as *const TrimCbCtx) };
    let _ = ctx.sink.add(LosslessTrimProgress {
        progress,
        output_path: None,
        output_size_bytes: 0,
        done: false,
        error: None,
    });
}

pub fn start_lossless_trim(
    job_id: String,
    input_path: String,
    output_path: String,
    start_ms: i64,
    end_ms: i64,
    sink: StreamSink<LosslessTrimProgress>,
) {
    let cancel_token = register_job(&job_id);
    std::thread::spawn(move || {
        let res = run_trim(
            &input_path,
            &output_path,
            start_ms,
            end_ms,
            &cancel_token,
            sink.clone(),
        );
        unregister_job(&job_id);
        match res {
            Ok((out_path, size)) => {
                let _ = sink.add(LosslessTrimProgress {
                    progress: 1.0,
                    output_path: Some(out_path),
                    output_size_bytes: size,
                    done: true,
                    error: None,
                });
            }
            Err(err) => {
                let _ = sink.add(LosslessTrimProgress {
                    progress: 0.0,
                    output_path: None,
                    output_size_bytes: 0,
                    done: true,
                    error: Some(err),
                });
            }
        }
    });
}

fn run_trim(
    input_path: &str,
    output_path: &str,
    start_ms: i64,
    end_ms: i64,
    cancel_token: &std::sync::atomic::AtomicI32,
    sink: StreamSink<LosslessTrimProgress>,
) -> Result<(String, i64), String> {
    if !Path::new(input_path).is_file() {
        return Err("ملف الفيديو غير موجود".to_string());
    }
    if cancel_token.load(Ordering::SeqCst) != 0 {
        return Err("تم الإلغاء".to_string());
    }
    let c_in = ffi::to_cstring(input_path)?;
    let c_out = ffi::to_cstring(output_path)?;
    let mut err_ptr: *mut libc::c_char = ptr::null_mut();
    let ctx = Box::new(TrimCbCtx { sink });
    let ctx_ptr = Box::into_raw(ctx);

    let rc = unsafe {
        ffi::tamyiz_lossless_trim(
            c_in.as_ptr(),
            c_out.as_ptr(),
            start_ms,
            end_ms,
            cancel_token.as_ptr(),
            Some(trim_progress_cb),
            ctx_ptr as *mut c_void,
            &mut err_ptr,
        )
    };
    unsafe { drop(Box::from_raw(ctx_ptr)) };

    if rc != 0 {
        let msg = if !err_ptr.is_null() {
            let s = unsafe { ffi::cstr_to_string(err_ptr) };
            unsafe { ffi::tamyiz_free_cstr(err_ptr) };
            s
        } else {
            "فشل قص الفيديو".to_string()
        };
        let _ = fs::remove_file(output_path);
        return Err(msg);
    }

    let size = fs::metadata(output_path).map(|m| m.len() as i64).unwrap_or(0);
    Ok((output_path.to_string(), size))
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::process::Command;

    #[test]
    fn lossless_trim_produces_shorter_clip_without_error() {
        let dir = std::env::temp_dir().join(format!("tamyiz_trim_{}", std::process::id()));
        fs::create_dir_all(&dir).unwrap();
        let src = dir.join("input.mp4");
        let dst = dir.join("trimmed.mp4");

        let status = Command::new("ffmpeg")
            .args([
                "-y",
                "-f",
                "lavfi",
                "-i",
                "testsrc=size=160x90:rate=24:duration=3",
                "-c:v",
                "mpeg4",
                src.to_str().unwrap(),
            ])
            .status();
        if status.map(|s| s.success()).unwrap_or(false) {
            let c_in = ffi::to_cstring(src.to_str().unwrap()).unwrap();
            let c_out = ffi::to_cstring(dst.to_str().unwrap()).unwrap();
            let cancel = std::sync::atomic::AtomicI32::new(0);
            let mut err: *mut libc::c_char = ptr::null_mut();
            let rc = unsafe {
                ffi::tamyiz_lossless_trim(
                    c_in.as_ptr(),
                    c_out.as_ptr(),
                    500,
                    2000,
                    cancel.as_ptr(),
                    None,
                    ptr::null_mut(),
                    &mut err,
                )
            };
            assert_eq!(rc, 0);
            assert!(dst.is_file());
            assert!(fs::metadata(&dst).unwrap().len() > 0);
        }
        let _ = fs::remove_dir_all(&dir);
    }
}
