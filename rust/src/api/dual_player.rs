use std::collections::HashMap;
use std::ffi::c_void;
use std::slice;
use std::sync::{Arc, Mutex, OnceLock};

use crate::ffi;

#[derive(Debug, Clone)]
pub struct DualPlayerFrameData {
    pub rgba_bytes: Vec<u8>,
    pub width: i32,
    pub height: i32,
    pub pts_ms: i64,
    pub eof: bool,
}

#[derive(Debug, Clone)]
pub struct DualPlayerInfo {
    pub duration1_ms: i64,
    pub duration2_ms: i64,
    pub max_duration_ms: i64,
    pub src_width1: i32,
    pub src_height1: i32,
    pub fps1: f64,
    pub src_width2: i32,
    pub src_height2: i32,
    pub fps2: f64,
    pub initial_frame1: DualPlayerFrameData,
    pub initial_frame2: DualPlayerFrameData,
}

#[derive(Debug, Clone)]
pub struct DualPlayerFramePair {
    pub frame1: DualPlayerFrameData,
    pub frame2: DualPlayerFrameData,
}

struct DeckHandle {
    ptr: *mut c_void,
}

unsafe impl Send for DeckHandle {}

impl Drop for DeckHandle {
    fn drop(&mut self) {
        if !self.ptr.is_null() {
            unsafe {
                ffi::tamyiz_deck_close(self.ptr);
            }
            self.ptr = std::ptr::null_mut();
        }
    }
}

struct DualSession {
    deck1: Mutex<DeckHandle>,
    deck2: Mutex<DeckHandle>,
}

static SESSIONS: OnceLock<Mutex<HashMap<String, Arc<DualSession>>>> = OnceLock::new();

fn sessions_map() -> &'static Mutex<HashMap<String, Arc<DualSession>>> {
    SESSIONS.get_or_init(|| Mutex::new(HashMap::new()))
}

fn open_deck(path: &str, max_width: i32) -> Result<(DeckHandle, i64, i32, i32, f64), String> {
    let c_path = ffi::to_cstring(path)?;
    let mut dur_ms: i64 = 0;
    let mut src_w: i32 = 0;
    let mut src_h: i32 = 0;
    let mut fps: f64 = 0.0;
    let mut err_ptr: *mut std::os::raw::c_char = std::ptr::null_mut();

    let ptr = unsafe {
        ffi::tamyiz_deck_open(
            c_path.as_ptr(),
            max_width,
            &mut dur_ms,
            &mut src_w,
            &mut src_h,
            &mut fps,
            &mut err_ptr,
        )
    };
    if ptr.is_null() {
        let msg = if !err_ptr.is_null() {
            let s = unsafe { ffi::cstr_to_string(err_ptr) };
            unsafe { ffi::tamyiz_free_cstr(err_ptr) };
            s
        } else {
            "Failed to open video deck".to_string()
        };
        return Err(msg);
    }

    Ok((DeckHandle { ptr }, dur_ms, src_w, src_h, fps))
}

fn step_deck(
    handle: &Mutex<DeckHandle>,
    target_ms: i64,
    seek_first: bool,
) -> Result<DualPlayerFrameData, String> {
    let guard = handle
        .lock()
        .map_err(|_| "Video deck lock poisoned".to_string())?;
    let mut out_len: i32 = 0;
    let mut out_w: i32 = 0;
    let mut out_h: i32 = 0;
    let mut out_pts: i64 = 0;
    let mut out_eof: i32 = 0;
    let mut err_ptr: *mut std::os::raw::c_char = std::ptr::null_mut();

    let data_ptr = unsafe {
        ffi::tamyiz_deck_step(
            guard.ptr,
            target_ms,
            if seek_first { 1 } else { 0 },
            &mut out_len,
            &mut out_w,
            &mut out_h,
            &mut out_pts,
            &mut out_eof,
            &mut err_ptr,
        )
    };

    if data_ptr.is_null() {
        let msg = if !err_ptr.is_null() {
            let s = unsafe { ffi::cstr_to_string(err_ptr) };
            unsafe { ffi::tamyiz_free_cstr(err_ptr) };
            s
        } else {
            "Failed to decode video frame".to_string()
        };
        return Err(msg);
    }

    let bytes = if out_len > 0 {
        unsafe { slice::from_raw_parts(data_ptr, out_len as usize) }.to_vec()
    } else {
        Vec::new()
    };

    Ok(DualPlayerFrameData {
        rgba_bytes: bytes,
        width: out_w,
        height: out_h,
        pts_ms: out_pts,
        eof: out_eof != 0,
    })
}

pub fn dual_player_open(
    session_id: String,
    path1: String,
    path2: String,
    max_width: i32,
) -> Result<DualPlayerInfo, String> {
    let (h1, d1, w1, h1_px, fps1) = open_deck(&path1, max_width)?;
    let (h2, d2, w2, h2_px, fps2) = open_deck(&path2, max_width)?;

    let session = Arc::new(DualSession {
        deck1: Mutex::new(h1),
        deck2: Mutex::new(h2),
    });

    let f1 = step_deck(&session.deck1, 0, true)?;
    let f2 = step_deck(&session.deck2, 0, true)?;

    if let Ok(mut map) = sessions_map().lock() {
        map.insert(session_id, session);
    }

    Ok(DualPlayerInfo {
        duration1_ms: d1,
        duration2_ms: d2,
        max_duration_ms: d1.max(d2),
        src_width1: w1,
        src_height1: h1_px,
        fps1,
        src_width2: w2,
        src_height2: h2_px,
        fps2,
        initial_frame1: f1,
        initial_frame2: f2,
    })
}

pub fn dual_player_seek(session_id: String, target_ms: i64) -> Result<DualPlayerFramePair, String> {
    let session = {
        let map = sessions_map()
            .lock()
            .map_err(|_| "Session map lock failed".to_string())?;
        map.get(&session_id)
            .cloned()
            .ok_or_else(|| "Dual player session not found".to_string())?
    };

    let (r1, r2) = std::thread::scope(|s| {
        let j1 = s.spawn(|| step_deck(&session.deck1, target_ms, true));
        let j2 = s.spawn(|| step_deck(&session.deck2, target_ms, true));
        (
            j1.join().unwrap_or_else(|_| Err("Thread panic".to_string())),
            j2.join().unwrap_or_else(|_| Err("Thread panic".to_string())),
        )
    });

    Ok(DualPlayerFramePair {
        frame1: r1?,
        frame2: r2?,
    })
}

pub fn dual_player_step_next(
    session_id: String,
    target_ms: i64,
) -> Result<DualPlayerFramePair, String> {
    let session = {
        let map = sessions_map()
            .lock()
            .map_err(|_| "Session map lock failed".to_string())?;
        map.get(&session_id)
            .cloned()
            .ok_or_else(|| "Dual player session not found".to_string())?
    };

    let (r1, r2) = std::thread::scope(|s| {
        let j1 = s.spawn(|| step_deck(&session.deck1, target_ms, false));
        let j2 = s.spawn(|| step_deck(&session.deck2, target_ms, false));
        (
            j1.join().unwrap_or_else(|_| Err("Thread panic".to_string())),
            j2.join().unwrap_or_else(|_| Err("Thread panic".to_string())),
        )
    });

    Ok(DualPlayerFramePair {
        frame1: r1?,
        frame2: r2?,
    })
}

pub fn dual_player_close(session_id: String) {
    if let Ok(mut map) = sessions_map().lock() {
        map.remove(&session_id);
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::fs;
    use std::process::Command;

    #[test]
    fn dual_player_opens_steps_and_seeks_two_videos_in_sync() {
        let tmp = std::env::temp_dir().join(format!("tamyiz_dual_{}", std::process::id()));
        let _ = fs::remove_dir_all(&tmp);
        fs::create_dir_all(&tmp).unwrap();
        let v1 = tmp.join("v1.mp4");
        let v2 = tmp.join("v2.mkv");

        let s1 = Command::new("ffmpeg")
            .args([
                "-y",
                "-f",
                "lavfi",
                "-i",
                "testsrc=size=320x180:rate=24:duration=2",
                "-c:v",
                "mpeg4",
                v1.to_str().unwrap(),
            ])
            .status()
            .unwrap();
        let s2 = Command::new("ffmpeg")
            .args([
                "-y",
                "-f",
                "lavfi",
                "-i",
                "testsrc=size=640x360:rate=30:duration=2",
                "-c:v",
                "mpeg4",
                v2.to_str().unwrap(),
            ])
            .status()
            .unwrap();
        assert!(s1.success() && s2.success());

        let sid = "test_dual_1".to_string();
        let info = dual_player_open(
            sid.clone(),
            v1.to_string_lossy().into_owned(),
            v2.to_string_lossy().into_owned(),
            720,
        )
        .unwrap();

        assert_eq!(info.src_width1, 320);
        assert_eq!(info.src_width2, 640);
        assert!(info.max_duration_ms >= 1800);
        assert_eq!(info.initial_frame1.rgba_bytes.len(), 320 * 180 * 4);
        assert_eq!(info.initial_frame2.rgba_bytes.len(), 640 * 360 * 4);

        let stepped = dual_player_step_next(sid.clone(), 500).unwrap();
        assert!(stepped.frame1.pts_ms >= 480);
        assert!(stepped.frame2.pts_ms >= 480);

        let seeked = dual_player_seek(sid.clone(), 1200).unwrap();
        assert!(seeked.frame1.pts_ms >= 1000);
        assert!(seeked.frame2.pts_ms >= 1000);

        dual_player_close(sid);
        let _ = fs::remove_dir_all(&tmp);
    }
}
