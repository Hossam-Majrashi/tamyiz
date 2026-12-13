use std::fs;
use std::path::{Path, PathBuf};
use std::ptr;
use std::sync::atomic::Ordering;

use crate::ffi;
use crate::frb_generated::StreamSink;
use crate::jobs::{register_job, unregister_job};

use super::duplicates::classify_category;

#[derive(Debug, Clone)]
pub struct VisualSimilarItem {
    pub name: String,
    pub full_path: String,
    pub parent_dir: String,
    pub relative_path: String,
    pub is_video: bool,
    pub width: i32,
    pub height: i32,
    pub size_bytes: i64,
    pub duration_ms: i64,
    pub dhash_hex: String,
}

#[derive(Debug, Clone)]
pub struct VisualSimilarGroup {
    pub is_video: bool,
    pub similarity_pct: i32,
    pub total_size_bytes: i64,
    pub items: Vec<VisualSimilarItem>,
}

#[derive(Debug, Clone)]
pub struct VisualSimilarityProgress {
    pub scanned_files: i32,
    pub hashed_files: i32,
    pub groups: Vec<VisualSimilarGroup>,
    pub done: bool,
    pub error: Option<String>,
}

struct HashedMedia {
    dhash: u64,
    is_video: bool,
    item: VisualSimilarItem,
}

pub fn scan_visual_similarity(
    job_id: String,
    root_dir: String,
    max_hamming_bits: i32,
    sink: StreamSink<VisualSimilarityProgress>,
) {
    let cancel_token = register_job(&job_id);
    std::thread::spawn(move || {
        let res = run_visual_similarity(&root_dir, max_hamming_bits, &cancel_token, &sink);
        unregister_job(&job_id);
        if let Err(err) = res {
            let _ = sink.add(VisualSimilarityProgress {
                scanned_files: 0,
                hashed_files: 0,
                groups: Vec::new(),
                done: true,
                error: Some(err),
            });
        }
    });
}

fn run_visual_similarity(
    root_dir: &str,
    max_hamming_bits: i32,
    cancel_token: &std::sync::atomic::AtomicI32,
    sink: &StreamSink<VisualSimilarityProgress>,
) -> Result<(), String> {
    let root = Path::new(root_dir);
    if !root.is_dir() {
        return Err("المجلد المحدد غير موجود".to_string());
    }
    let threshold = max_hamming_bits.clamp(0, 24) as u32;

    let mut stack = vec![root.to_path_buf()];
    let mut media_paths: Vec<(PathBuf, bool, i64)> = Vec::new();
    let mut scanned = 0i32;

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
                scanned += 1;
                let cat = classify_category(&p);
                if cat == 0 || cat == 1 {
                    let size = fs::metadata(&p).map(|m| m.len() as i64).unwrap_or(0);
                    if size > 0 {
                        media_paths.push((p, cat == 0, size));
                    }
                }
            }
        }
    }

    let mut hashed_list: Vec<HashedMedia> = Vec::with_capacity(media_paths.len());
    let mut hashed_files = 0i32;

    for (p, is_video, size_bytes) in media_paths {
        if cancel_token.load(Ordering::SeqCst) != 0 {
            return Err("تم إلغاء الفحص".to_string());
        }
        let full_path = p.to_string_lossy().into_owned();
        if let Ok(c_path) = ffi::to_cstring(&full_path) {
            let mut hash: u64 = 0;
            let mut w: i32 = 0;
            let mut h: i32 = 0;
            let mut dur: i64 = 0;
            let mut err: *mut libc::c_char = ptr::null_mut();
            let rc = unsafe {
                ffi::tamyiz_compute_visual_dhash(
                    c_path.as_ptr(),
                    if is_video { 1 } else { 0 },
                    0,
                    &mut hash,
                    &mut w,
                    &mut h,
                    &mut dur,
                    &mut err,
                )
            };
            if !err.is_null() {
                unsafe { ffi::tamyiz_free_cstr(err) };
            }
            if rc == 0 {
                hashed_files += 1;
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
                hashed_list.push(HashedMedia {
                    dhash: hash,
                    is_video,
                    item: VisualSimilarItem {
                        name,
                        full_path,
                        parent_dir,
                        relative_path,
                        is_video,
                        width: w,
                        height: h,
                        size_bytes,
                        duration_ms: dur,
                        dhash_hex: format!("{hash:016x}"),
                    },
                });
            }
        }
        if hashed_files % 5 == 0 {
            let _ = sink.add(VisualSimilarityProgress {
                scanned_files: scanned,
                hashed_files,
                groups: Vec::new(),
                done: false,
                error: None,
            });
        }
    }

    let n = hashed_list.len();
    let mut visited = vec![false; n];
    let mut groups = Vec::new();

    for i in 0..n {
        if visited[i] {
            continue;
        }
        let mut members = vec![i];
        let mut worst_dist = 0u32;
        for j in (i + 1)..n {
            if visited[j] || hashed_list[i].is_video != hashed_list[j].is_video {
                continue;
            }
            let dist = (hashed_list[i].dhash ^ hashed_list[j].dhash).count_ones();
            if dist <= threshold {
                visited[j] = true;
                worst_dist = worst_dist.max(dist);
                members.push(j);
            }
        }
        if members.len() >= 2 {
            visited[i] = true;
            let mut items: Vec<VisualSimilarItem> =
                members.into_iter().map(|idx| hashed_list[idx].item.clone()).collect();
            items.sort_by(|a, b| (b.width * b.height).cmp(&(a.width * a.height)).then(b.size_bytes.cmp(&a.size_bytes)));
            let total_size_bytes: i64 = items.iter().map(|x| x.size_bytes).sum();
            let similarity_pct = (((64 - worst_dist) as f64 / 64.0) * 100.0).round() as i32;
            groups.push(VisualSimilarGroup {
                is_video: hashed_list[i].is_video,
                similarity_pct,
                total_size_bytes,
                items,
            });
        }
    }

    groups.sort_by(|a, b| b.total_size_bytes.cmp(&a.total_size_bytes));
    let _ = sink.add(VisualSimilarityProgress {
        scanned_files: scanned,
        hashed_files,
        groups,
        done: true,
        error: None,
    });
    Ok(())
}
