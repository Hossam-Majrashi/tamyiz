use std::collections::{BTreeMap, HashMap};
use std::fs;
use std::path::{Path, PathBuf};
use std::sync::atomic::Ordering;

use crate::frb_generated::StreamSink;
use crate::jobs::{register_job, unregister_job};

use super::duplicates::full_sha256;

/// status: 0 = only_in_a, 1 = only_in_b, 2 = different, 3 = identical_same_path, 4 = identical_moved
#[derive(Debug, Clone)]
pub struct FolderDiffEntry {
    pub status: i32,
    pub relative_path: String,
    pub other_relative_path: String,
    pub full_path_a: String,
    pub parent_dir_a: String,
    pub full_path_b: String,
    pub parent_dir_b: String,
    pub size_a: i64,
    pub size_b: i64,
}

#[derive(Debug, Clone)]
pub struct FolderDiffProgress {
    pub scanned_a: i32,
    pub scanned_b: i32,
    pub only_in_a_count: i32,
    pub only_in_b_count: i32,
    pub different_count: i32,
    pub identical_count: i32,
    pub moved_count: i32,
    pub entries: Vec<FolderDiffEntry>,
    pub done: bool,
    pub error: Option<String>,
}

#[derive(Clone)]
struct IndexedFile {
    rel: String,
    full: PathBuf,
    parent: String,
    size: i64,
}

fn collect_tree(root: &Path, cancel: &std::sync::atomic::AtomicI32) -> Result<BTreeMap<String, IndexedFile>, String> {
    let mut map = BTreeMap::new();
    let mut stack = vec![root.to_path_buf()];
    while let Some(dir) = stack.pop() {
        if cancel.load(Ordering::SeqCst) != 0 {
            return Err("تم إلغاء المقارنة".to_string());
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
                if let Ok(rel_p) = p.strip_prefix(root) {
                    let rel = rel_p.to_string_lossy().replace('\\', "/");
                    let size = fs::metadata(&p).map(|m| m.len() as i64).unwrap_or(0);
                    let parent = p
                        .parent()
                        .map(|s| s.to_string_lossy().into_owned())
                        .unwrap_or_default();
                    map.insert(
                        rel.clone(),
                        IndexedFile {
                            rel,
                            full: p,
                            parent,
                            size,
                        },
                    );
                }
            }
        }
    }
    Ok(map)
}

pub fn compare_two_folders(
    job_id: String,
    dir_a: String,
    dir_b: String,
    sink: StreamSink<FolderDiffProgress>,
) {
    let cancel_token = register_job(&job_id);
    std::thread::spawn(move || {
        let res = run_folder_diff(&dir_a, &dir_b, &cancel_token, &sink);
        unregister_job(&job_id);
        if let Err(err) = res {
            let _ = sink.add(FolderDiffProgress {
                scanned_a: 0,
                scanned_b: 0,
                only_in_a_count: 0,
                only_in_b_count: 0,
                different_count: 0,
                identical_count: 0,
                moved_count: 0,
                entries: Vec::new(),
                done: true,
                error: Some(err),
            });
        }
    });
}

fn run_folder_diff(
    dir_a: &str,
    dir_b: &str,
    cancel: &std::sync::atomic::AtomicI32,
    sink: &StreamSink<FolderDiffProgress>,
) -> Result<(), String> {
    let ra = Path::new(dir_a);
    let rb = Path::new(dir_b);
    if !ra.is_dir() || !rb.is_dir() {
        return Err("يرجى التأكد من اختيار مجلدين صالحين".to_string());
    }
    let map_a = collect_tree(ra, cancel)?;
    let map_b = collect_tree(rb, cancel)?;

    let scanned_a = map_a.len() as i32;
    let scanned_b = map_b.len() as i32;
    let _ = sink.add(FolderDiffProgress {
        scanned_a,
        scanned_b,
        only_in_a_count: 0,
        only_in_b_count: 0,
        different_count: 0,
        identical_count: 0,
        moved_count: 0,
        entries: Vec::new(),
        done: false,
        error: None,
    });

    let mut entries = Vec::new();
    let mut unmatched_a: Vec<&IndexedFile> = Vec::new();
    let mut unmatched_b: Vec<&IndexedFile> = Vec::new();
    let mut different_count = 0i32;
    let mut identical_count = 0i32;

    for (rel, fa) in &map_a {
        if let Some(fb) = map_b.get(rel) {
            let same = if fa.size == fb.size {
                let ha = full_sha256(&fa.full, cancel)?;
                let hb = full_sha256(&fb.full, cancel)?;
                matches!((ha, hb), (Ok(a), Ok(b)) if a == b)
            } else {
                false
            };
            if same {
                identical_count += 1;
                entries.push(FolderDiffEntry {
                    status: 3,
                    relative_path: fa.rel.clone(),
                    other_relative_path: fb.rel.clone(),
                    full_path_a: fa.full.to_string_lossy().into_owned(),
                    parent_dir_a: fa.parent.clone(),
                    full_path_b: fb.full.to_string_lossy().into_owned(),
                    parent_dir_b: fb.parent.clone(),
                    size_a: fa.size,
                    size_b: fb.size,
                });
            } else {
                different_count += 1;
                entries.push(FolderDiffEntry {
                    status: 2,
                    relative_path: fa.rel.clone(),
                    other_relative_path: fb.rel.clone(),
                    full_path_a: fa.full.to_string_lossy().into_owned(),
                    parent_dir_a: fa.parent.clone(),
                    full_path_b: fb.full.to_string_lossy().into_owned(),
                    parent_dir_b: fb.parent.clone(),
                    size_a: fa.size,
                    size_b: fb.size,
                });
            }
        } else {
            unmatched_a.push(fa);
        }
    }

    for (rel, fb) in &map_b {
        if !map_a.contains_key(rel) {
            unmatched_b.push(fb);
        }
    }

    // Detect renamed / moved files across Folder A & Folder B using SHA-256
    let b_sizes: std::collections::HashSet<i64> = unmatched_b.iter().map(|b| b.size).collect();
    let a_sizes: std::collections::HashSet<i64> = unmatched_a.iter().map(|a| a.size).collect();
    let mut b_by_hash: HashMap<[u8; 32], Vec<usize>> = HashMap::new();
    for (idx, fb) in unmatched_b.iter().enumerate() {
        if a_sizes.contains(&fb.size) {
            if let Ok(h) = full_sha256(&fb.full, cancel)? {
                b_by_hash.entry(h).or_default().push(idx);
            }
        }
    }

    let mut matched_b_idx: std::collections::HashSet<usize> = std::collections::HashSet::new();
    let mut moved_count = 0i32;
    let mut only_in_a_count = 0i32;

    for fa in unmatched_a {
        let mut matched_b: Option<usize> = None;
        if b_sizes.contains(&fa.size) {
            if let Ok(h) = full_sha256(&fa.full, cancel)? {
                if let Some(cands) = b_by_hash.get(&h) {
                    matched_b = cands.iter().copied().find(|i| !matched_b_idx.contains(i));
                }
            }
        }
        if let Some(bi) = matched_b {
            matched_b_idx.insert(bi);
            moved_count += 1;
            let fb = unmatched_b[bi];
            entries.push(FolderDiffEntry {
                status: 4,
                relative_path: fa.rel.clone(),
                other_relative_path: fb.rel.clone(),
                full_path_a: fa.full.to_string_lossy().into_owned(),
                parent_dir_a: fa.parent.clone(),
                full_path_b: fb.full.to_string_lossy().into_owned(),
                parent_dir_b: fb.parent.clone(),
                size_a: fa.size,
                size_b: fb.size,
            });
        } else {
            only_in_a_count += 1;
            entries.push(FolderDiffEntry {
                status: 0,
                relative_path: fa.rel.clone(),
                other_relative_path: String::new(),
                full_path_a: fa.full.to_string_lossy().into_owned(),
                parent_dir_a: fa.parent.clone(),
                full_path_b: String::new(),
                parent_dir_b: String::new(),
                size_a: fa.size,
                size_b: 0,
            });
        }
    }

    let mut only_in_b_count = 0i32;
    for (idx, fb) in unmatched_b.iter().enumerate() {
        if !matched_b_idx.contains(&idx) {
            only_in_b_count += 1;
            entries.push(FolderDiffEntry {
                status: 1,
                relative_path: fb.rel.clone(),
                other_relative_path: String::new(),
                full_path_a: String::new(),
                parent_dir_a: String::new(),
                full_path_b: fb.full.to_string_lossy().into_owned(),
                parent_dir_b: fb.parent.clone(),
                size_a: 0,
                size_b: fb.size,
            });
        }
    }

    // Put action-needed entries first (0, 1, 2, 4, 3)
    entries.sort_by_key(|e| match e.status {
        2 => 0,
        0 => 1,
        1 => 2,
        4 => 3,
        _ => 4,
    });

    let _ = sink.add(FolderDiffProgress {
        scanned_a,
        scanned_b,
        only_in_a_count,
        only_in_b_count,
        different_count,
        identical_count,
        moved_count,
        entries,
        done: true,
        error: None,
    });
    Ok(())
}
