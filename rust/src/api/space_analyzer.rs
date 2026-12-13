use std::collections::HashMap;
use std::fs;
use std::path::Path;
use std::sync::atomic::Ordering;

use crate::frb_generated::StreamSink;
use crate::jobs::{register_job, unregister_job};

use super::duplicates::classify_category;

#[derive(Debug, Clone)]
pub struct SpaceFolderEntry {
    pub name: String,
    pub full_path: String,
    pub total_bytes: i64,
    pub file_count: i32,
    pub share_pct: f64,
}

#[derive(Debug, Clone)]
pub struct SpaceFileEntry {
    pub name: String,
    pub full_path: String,
    pub parent_dir: String,
    pub relative_path: String,
    /// 0=video, 1=image, 2=audio, 3=doc, 4=other
    pub category: i32,
    pub size_bytes: i64,
    pub share_pct: f64,
}

#[derive(Debug, Clone)]
pub struct SpaceAnalyzerProgress {
    pub scanned_files: i32,
    pub total_bytes: i64,
    pub video_bytes: i64,
    pub image_bytes: i64,
    pub audio_bytes: i64,
    pub doc_bytes: i64,
    pub other_bytes: i64,
    pub folders: Vec<SpaceFolderEntry>,
    pub largest_files: Vec<SpaceFileEntry>,
    pub done: bool,
    pub error: Option<String>,
}

fn classify_space_category(path: &Path) -> i32 {
    let base = classify_category(path);
    if base == 0 {
        return 0;
    }
    if base == 1 {
        return 1;
    }
    let ext = path
        .extension()
        .and_then(|s| s.to_str())
        .unwrap_or("")
        .to_ascii_lowercase();
    if matches!(ext.as_str(), "mp3" | "m4a" | "flac" | "wav" | "ogg" | "opus" | "aac") {
        return 2;
    }
    if matches!(ext.as_str(), "pdf" | "doc" | "docx" | "txt" | "md" | "xlsx" | "pptx" | "csv" | "json") {
        return 3;
    }
    4
}

pub fn analyze_directory_space(
    job_id: String,
    root_dir: String,
    sink: StreamSink<SpaceAnalyzerProgress>,
) {
    let cancel_token = register_job(&job_id);
    std::thread::spawn(move || {
        let res = run_space_analysis(&root_dir, &cancel_token, &sink);
        unregister_job(&job_id);
        if let Err(err) = res {
            let _ = sink.add(SpaceAnalyzerProgress {
                scanned_files: 0,
                total_bytes: 0,
                video_bytes: 0,
                image_bytes: 0,
                audio_bytes: 0,
                doc_bytes: 0,
                other_bytes: 0,
                folders: Vec::new(),
                largest_files: Vec::new(),
                done: true,
                error: Some(err),
            });
        }
    });
}

fn run_space_analysis(
    root_dir: &str,
    cancel: &std::sync::atomic::AtomicI32,
    sink: &StreamSink<SpaceAnalyzerProgress>,
) -> Result<(), String> {
    let root = Path::new(root_dir);
    if !root.is_dir() {
        return Err("المجلد المحدد غير موجود".to_string());
    }

    let mut stack = vec![root.to_path_buf()];
    let mut scanned = 0i32;
    let mut total_bytes = 0i64;
    let mut video_bytes = 0i64;
    let mut image_bytes = 0i64;
    let mut audio_bytes = 0i64;
    let mut doc_bytes = 0i64;
    let mut other_bytes = 0i64;

    let mut folder_stats: HashMap<String, (String, i64, i32)> = HashMap::new();
    let mut all_files: Vec<SpaceFileEntry> = Vec::new();

    while let Some(dir) = stack.pop() {
        if cancel.load(Ordering::SeqCst) != 0 {
            return Err("تم إلغاء التحليل".to_string());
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
                let size = fs::metadata(&p).map(|m| m.len() as i64).unwrap_or(0);
                scanned += 1;
                total_bytes += size;

                let cat = classify_space_category(&p);
                match cat {
                    0 => video_bytes += size,
                    1 => image_bytes += size,
                    2 => audio_bytes += size,
                    3 => doc_bytes += size,
                    _ => other_bytes += size,
                }

                // Aggregate into top-level immediate child bucket (or "(ملفات الجذر)" for root-level files)
                let (bucket_name, bucket_path) = match p.strip_prefix(root) {
                    Ok(rel) => {
                        let mut comps = rel.components();
                        let first = comps.next();
                        let has_more = comps.next().is_some();
                        if has_more {
                            let cname = first
                                .map(|c| c.as_os_str().to_string_lossy().into_owned())
                                .unwrap_or_else(|| ".".to_string());
                            let cpath = root.join(&cname).to_string_lossy().into_owned();
                            (cname, cpath)
                        } else {
                            ("(ملفات الجذر)".to_string(), root_dir.to_string())
                        }
                    }
                    Err(_) => (".".to_string(), root_dir.to_string()),
                };

                let entry_stat = folder_stats
                    .entry(bucket_path.clone())
                    .or_insert_with(|| (bucket_name, 0, 0));
                entry_stat.1 += size;
                entry_stat.2 += 1;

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
                all_files.push(SpaceFileEntry {
                    name,
                    full_path,
                    parent_dir,
                    relative_path,
                    category: cat,
                    size_bytes: size,
                    share_pct: 0.0,
                });

                if scanned % 80 == 0 {
                    let _ = sink.add(SpaceAnalyzerProgress {
                        scanned_files: scanned,
                        total_bytes,
                        video_bytes,
                        image_bytes,
                        audio_bytes,
                        doc_bytes,
                        other_bytes,
                        folders: Vec::new(),
                        largest_files: Vec::new(),
                        done: false,
                        error: None,
                    });
                }
            }
        }
    }

    let denom = total_bytes.max(1) as f64;
    let mut folders: Vec<SpaceFolderEntry> = folder_stats
        .into_iter()
        .map(|(full_path, (name, bytes, file_count))| SpaceFolderEntry {
            name,
            full_path,
            total_bytes: bytes,
            file_count,
            share_pct: ((bytes as f64) / denom) * 100.0,
        })
        .collect();
    folders.sort_by(|a, b| b.total_bytes.cmp(&a.total_bytes));

    all_files.sort_by(|a, b| b.size_bytes.cmp(&a.size_bytes));
    all_files.truncate(60);
    for f in &mut all_files {
        f.share_pct = ((f.size_bytes as f64) / denom) * 100.0;
    }

    let _ = sink.add(SpaceAnalyzerProgress {
        scanned_files: scanned,
        total_bytes,
        video_bytes,
        image_bytes,
        audio_bytes,
        doc_bytes,
        other_bytes,
        folders,
        largest_files: all_files,
        done: true,
        error: None,
    });
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn classify_space_category_covers_video_image_audio_doc_other() {
        assert_eq!(classify_space_category(Path::new("a.mp4")), 0);
        assert_eq!(classify_space_category(Path::new("b.png")), 1);
        assert_eq!(classify_space_category(Path::new("c.flac")), 2);
        assert_eq!(classify_space_category(Path::new("d.pdf")), 3);
        assert_eq!(classify_space_category(Path::new("e.bin")), 4);
    }
}
