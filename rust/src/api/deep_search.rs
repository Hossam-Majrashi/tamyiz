use std::fs::{self, File};
use std::io::{Read, Seek, SeekFrom};
use std::path::{Path, PathBuf};
use std::sync::atomic::Ordering;

use crate::frb_generated::StreamSink;
use crate::jobs::{register_job, unregister_job};

const MAX_FULL_FILE_BYTES: u64 = 8 * 1024 * 1024;
const LARGE_FILE_EDGE_BYTES: usize = 512 * 1024;
const MAX_HITS_PER_FILE: usize = 3;
const MAX_TOTAL_HITS: usize = 500;

/// Match category: 0 = folder, 1 = filename, 2 = inside file content.
#[derive(Debug, Clone)]
pub struct DeepSearchHitData {
    pub kind: i32,
    pub name: String,
    pub full_path: String,
    pub parent_dir: String,
    pub relative_path: String,
    pub line_number: i32,
    pub snippet: String,
}

#[derive(Debug, Clone)]
pub struct DeepSearchProgress {
    pub scanned_files: i32,
    pub scanned_dirs: i32,
    pub hits: Vec<DeepSearchHitData>,
    pub truncated: bool,
    pub done: bool,
    pub error: Option<String>,
}

/// Normalizes Arabic and Latin text for forgiving search:
/// - strips Arabic diacritics (tashkeel) and tatweel
/// - folds أ / إ / آ / ٱ -> ا
/// - folds ة -> ه
/// - folds ى -> ي
/// - lowercases Unicode letters
pub fn normalize_search_text(input: &str) -> String {
    let mut out = String::with_capacity(input.len());
    for ch in input.chars() {
        match ch {
            // Arabic diacritics & tatweel
            '\u{0610}'..='\u{061A}'
            | '\u{0640}'
            | '\u{064B}'..='\u{065F}'
            | '\u{0670}'
            | '\u{06D6}'..='\u{06ED}' => {}
            // Alef variants -> bare Alef
            'أ' | 'إ' | 'آ' | 'ٱ' | 'ٲ' | 'ٳ' | 'ٵ' => out.push('ا'),
            // Taa Marbuta -> Haa
            'ة' => out.push('ه'),
            // Alef Maqsura -> Yaa
            'ى' => out.push('ي'),
            _ => {
                for lc in ch.to_lowercase() {
                    out.push(lc);
                }
            }
        }
    }
    out
}

pub fn deep_search_directory(
    job_id: String,
    root_dir: String,
    query: String,
    sink: StreamSink<DeepSearchProgress>,
) {
    let cancel_token = register_job(&job_id);

    std::thread::spawn(move || {
        let result = run_deep_search(&root_dir, &query, &cancel_token, &sink);
        unregister_job(&job_id);
        if let Err(err) = result {
            let _ = sink.add(DeepSearchProgress {
                scanned_files: 0,
                scanned_dirs: 0,
                hits: Vec::new(),
                truncated: false,
                done: true,
                error: Some(err),
            });
        }
    });
}

fn run_deep_search(
    root_dir: &str,
    query: &str,
    cancel_token: &std::sync::atomic::AtomicI32,
    sink: &StreamSink<DeepSearchProgress>,
) -> Result<(), String> {
    let root = Path::new(root_dir);
    if !root.exists() || !root.is_dir() {
        return Err("المجلد المحدد غير موجود أو لا يمكن قراءته".to_string());
    }

    let norm_query = normalize_search_text(query.trim());
    if norm_query.is_empty() {
        let _ = sink.add(DeepSearchProgress {
            scanned_files: 0,
            scanned_dirs: 0,
            hits: Vec::new(),
            truncated: false,
            done: true,
            error: None,
        });
        return Ok(());
    }

    let mut stack: Vec<PathBuf> = vec![root.to_path_buf()];
    let mut hits: Vec<DeepSearchHitData> = Vec::new();
    let mut scanned_files: i32 = 0;
    let mut scanned_dirs: i32 = 0;
    let mut truncated = false;
    let mut tick_counter: i32 = 0;

    while let Some(dir) = stack.pop() {
        if cancel_token.load(Ordering::SeqCst) != 0 {
            return Err("CANCELLED".to_string());
        }

        let entries = match fs::read_dir(&dir) {
            Ok(rd) => rd,
            Err(_) => continue,
        };

        let mut subdirs: Vec<PathBuf> = Vec::new();
        let mut files: Vec<PathBuf> = Vec::new();

        for entry_res in entries {
            if cancel_token.load(Ordering::SeqCst) != 0 {
                return Err("CANCELLED".to_string());
            }
            let entry = match entry_res {
                Ok(e) => e,
                Err(_) => continue,
            };
            let ft = match entry.file_type() {
                Ok(ft) => ft,
                Err(_) => continue,
            };
            if ft.is_symlink() {
                continue;
            }
            let path = entry.path();
            if ft.is_dir() {
                subdirs.push(path);
            } else if ft.is_file() {
                files.push(path);
            }
        }

        subdirs.sort();
        files.sort();

        for subdir in &subdirs {
            scanned_dirs += 1;
            tick_counter += 1;
            if let Some(name) = subdir.file_name().and_then(|s| s.to_str()) {
                if normalize_search_text(name).contains(&norm_query) {
                    push_hit(
                        &mut hits,
                        &mut truncated,
                        DeepSearchHitData {
                            kind: 0,
                            name: name.to_string(),
                            full_path: subdir.to_string_lossy().into_owned(),
                            parent_dir: subdir
                                .parent()
                                .unwrap_or(root)
                                .to_string_lossy()
                                .into_owned(),
                            relative_path: relative_display(root, subdir),
                            line_number: 0,
                            snippet: String::new(),
                        },
                    );
                }
            }
        }

        // Push in reverse so stack pops alphabetically first
        for subdir in subdirs.into_iter().rev() {
            stack.push(subdir);
        }

        for file_path in files {
            if cancel_token.load(Ordering::SeqCst) != 0 {
                return Err("CANCELLED".to_string());
            }
            scanned_files += 1;
            tick_counter += 1;

            let file_name = file_path
                .file_name()
                .and_then(|s| s.to_str())
                .unwrap_or_default()
                .to_string();
            let full_str = file_path.to_string_lossy().into_owned();
            let parent_str = file_path
                .parent()
                .unwrap_or(root)
                .to_string_lossy()
                .into_owned();
            let rel_str = relative_display(root, &file_path);

            if !file_name.is_empty() && normalize_search_text(&file_name).contains(&norm_query) {
                push_hit(
                    &mut hits,
                    &mut truncated,
                    DeepSearchHitData {
                        kind: 1,
                        name: file_name.clone(),
                        full_path: full_str.clone(),
                        parent_dir: parent_str.clone(),
                        relative_path: rel_str.clone(),
                        line_number: 0,
                        snippet: String::new(),
                    },
                );
            }

            if hits.len() < MAX_TOTAL_HITS {
                for (line_no, snippet) in search_file_contents(&file_path, &norm_query) {
                    push_hit(
                        &mut hits,
                        &mut truncated,
                        DeepSearchHitData {
                            kind: 2,
                            name: file_name.clone(),
                            full_path: full_str.clone(),
                            parent_dir: parent_str.clone(),
                            relative_path: rel_str.clone(),
                            line_number: line_no,
                            snippet,
                        },
                    );
                    if hits.len() >= MAX_TOTAL_HITS {
                        break;
                    }
                }
            }

            if tick_counter >= 30 {
                tick_counter = 0;
                let _ = sink.add(DeepSearchProgress {
                    scanned_files,
                    scanned_dirs,
                    hits: hits.clone(),
                    truncated,
                    done: false,
                    error: None,
                });
            }
        }
    }

    let _ = sink.add(DeepSearchProgress {
        scanned_files,
        scanned_dirs,
        hits,
        truncated,
        done: true,
        error: None,
    });
    Ok(())
}

fn push_hit(hits: &mut Vec<DeepSearchHitData>, truncated: &mut bool, hit: DeepSearchHitData) {
    if hits.len() >= MAX_TOTAL_HITS {
        *truncated = true;
        return;
    }
    hits.push(hit);
}

fn relative_display(root: &Path, target: &Path) -> String {
    match target.strip_prefix(root) {
        Ok(rel) => {
            let s = rel.to_string_lossy();
            if s.is_empty() {
                ".".to_string()
            } else {
                format!("./{}", s.replace('\\', "/"))
            }
        }
        Err(_) => target.to_string_lossy().into_owned(),
    }
}

fn search_file_contents(path: &Path, norm_query: &str) -> Vec<(i32, String)> {
    let bytes = match read_searchable_bytes(path) {
        Some(b) if !b.is_empty() => b,
        _ => return Vec::new(),
    };

    if let Some(decoded_utf16) = try_decode_utf16(&bytes) {
        return scan_lines_for_query(&decoded_utf16, norm_query);
    }

    // Try UTF-8 text first; if mostly printable text, scan line-by-line
    if !looks_like_binary(&bytes) {
        let text = String::from_utf8_lossy(&bytes);
        return scan_lines_for_query(&text, norm_query);
    }

    // Binary/media/container fallback: scan extracted printable UTF-8/ASCII runs
    let printable = extract_printable_text(&bytes);
    if printable.is_empty() {
        return Vec::new();
    }
    scan_lines_for_query(&printable, norm_query)
        .into_iter()
        .map(|(_, snippet)| (0, snippet))
        .collect()
}

fn read_searchable_bytes(path: &Path) -> Option<Vec<u8>> {
    let mut file = File::open(path).ok()?;
    let meta_len = file.metadata().ok()?.len();
    if meta_len == 0 {
        return Some(Vec::new());
    }

    if meta_len <= MAX_FULL_FILE_BYTES {
        let mut buf = Vec::with_capacity(meta_len as usize);
        file.read_to_end(&mut buf).ok()?;
        return Some(buf);
    }

    // Large file (e.g. video/ISO): scan head + tail regions for tags/metadata
    let mut buf = vec![0u8; LARGE_FILE_EDGE_BYTES * 2];
    let head_read = file.read(&mut buf[..LARGE_FILE_EDGE_BYTES]).ok()?;
    buf.truncate(head_read);
    if meta_len > LARGE_FILE_EDGE_BYTES as u64 {
        let tail_start = meta_len.saturating_sub(LARGE_FILE_EDGE_BYTES as u64);
        if file.seek(SeekFrom::Start(tail_start)).is_ok() {
            let mut tail = vec![0u8; LARGE_FILE_EDGE_BYTES];
            if let Ok(tail_read) = file.read(&mut tail) {
                buf.push(b'\n');
                buf.extend_from_slice(&tail[..tail_read]);
            }
        }
    }
    Some(buf)
}

fn try_decode_utf16(bytes: &[u8]) -> Option<String> {
    if bytes.len() < 4 {
        return None;
    }
    let (is_le, start) = if bytes.starts_with(&[0xFF, 0xFE]) {
        (true, 2)
    } else if bytes.starts_with(&[0xFE, 0xFF]) {
        (false, 2)
    } else {
        // Heuristic for BOM-less UTF-16LE
        let sample = &bytes[..bytes.len().min(256)];
        let even_zeros = sample.iter().step_by(2).filter(|&&b| b == 0).count();
        let odd_zeros = sample.iter().skip(1).step_by(2).filter(|&&b| b == 0).count();
        if odd_zeros > sample.len() / 6 && even_zeros == 0 {
            (true, 0)
        } else {
            return None;
        }
    };

    let units: Vec<u16> = bytes[start..]
        .chunks_exact(2)
        .map(|pair| {
            if is_le {
                u16::from_le_bytes([pair[0], pair[1]])
            } else {
                u16::from_be_bytes([pair[0], pair[1]])
            }
        })
        .collect();
    Some(String::from_utf16_lossy(&units))
}

fn looks_like_binary(bytes: &[u8]) -> bool {
    let check_len = bytes.len().min(4096);
    if check_len == 0 {
        return false;
    }
    let mut nul_count = 0usize;
    for &b in &bytes[..check_len] {
        if b == 0 {
            nul_count += 1;
        }
    }
    nul_count > 0
}

fn extract_printable_text(bytes: &[u8]) -> String {
    let lossy = String::from_utf8_lossy(bytes);
    let mut out = String::new();
    let mut current = String::new();
    for ch in lossy.chars() {
        let is_readable = !ch.is_control() && ch != '\u{FFFD}'
            || ch == '\t'
            || ch == ' ';
        if is_readable {
            current.push(ch);
        } else {
            if current.chars().count() >= 4 {
                if !out.is_empty() {
                    out.push('\n');
                }
                out.push_str(current.trim());
            }
            current.clear();
        }
    }
    if current.chars().count() >= 4 {
        if !out.is_empty() {
            out.push('\n');
        }
        out.push_str(current.trim());
    }
    out
}

fn scan_lines_for_query(text: &str, norm_query: &str) -> Vec<(i32, String)> {
    let mut hits = Vec::new();
    for (idx, line) in text.lines().enumerate() {
        let trimmed = line.trim();
        if trimmed.is_empty() {
            continue;
        }
        let norm_line = normalize_search_text(trimmed);
        if let Some(pos) = norm_line.find(norm_query) {
            let snippet = build_snippet(trimmed, &norm_line, pos, norm_query.len());
            hits.push(((idx + 1) as i32, snippet));
            if hits.len() >= MAX_HITS_PER_FILE {
                break;
            }
        }
    }
    hits
}

fn build_snippet(original: &str, norm_line: &str, norm_pos: usize, norm_len: usize) -> String {
    let total_chars = original.chars().count();
    if total_chars <= 140 {
        return original.to_string();
    }

    // Approximate char index in original based on normalized character offset
    let norm_char_idx = norm_line[..norm_pos.min(norm_line.len())].chars().count();
    let norm_match_chars = norm_line
        .get(norm_pos..(norm_pos + norm_len).min(norm_line.len()))
        .map(|s| s.chars().count())
        .unwrap_or(10);

    let start_char = norm_char_idx.saturating_sub(45);
    let end_char = (norm_char_idx + norm_match_chars + 75).min(total_chars);

    let slice: String = original
        .chars()
        .skip(start_char)
        .take(end_char.saturating_sub(start_char))
        .collect();
    let prefix = if start_char > 0 { "..." } else { "" };
    let suffix = if end_char < total_chars { "..." } else { "" };
    format!("{}{}{}", prefix, slice.trim(), suffix)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn arabic_normalization_matches_alef_and_taa_marbuta_and_diacritics() {
        assert_eq!(normalize_search_text("الإدارة"), "الاداره");
        assert_eq!(normalize_search_text("إدارة"), "اداره");
        assert_eq!(normalize_search_text("آمال"), "امال");
        assert_eq!(normalize_search_text("مَدْرَسَةٌ"), "مدرسه");
        assert_eq!(normalize_search_text("مدرسه"), "مدرسه");
        assert_eq!(normalize_search_text("مستشفى"), "مستشفي");

        let text_norm = normalize_search_text("مذكرة الإدارة العليا للمدرسة");
        let query_norm = normalize_search_text("اداره");
        assert!(text_norm.contains(&query_norm));
        assert!(normalize_search_text("مدرسة النجاح").contains(&normalize_search_text("مدرسه")));
    }

    #[test]
    fn search_finds_folders_filenames_and_contents_recursively() {
        let tmp = std::env::temp_dir().join(format!("tamyiz_ds_{}", std::process::id()));
        let _ = fs::remove_dir_all(&tmp);
        let sub = tmp.join("وثائق_الإدارة");
        fs::create_dir_all(&sub).unwrap();
        fs::write(sub.join("مذكرة_سنوية.txt"), "ملخص عام بدون الكلمة").unwrap();
        fs::write(
            sub.join("notes.md"),
            "السطر الأول\nتقرير المدرسة والإدارة المالي\nالسطر الأخير",
        )
        .unwrap();

        let mut bin = vec![0u8, 1, 2, 3, 255, 0, 0];
        bin.extend_from_slice("خطة_إدارة_الأرشيف".as_bytes());
        bin.extend_from_slice(&[0u8, 4, 5, 6]);
        fs::write(sub.join("archive.bin"), bin).unwrap();

        let norm_q = normalize_search_text("اداره");
        assert!(normalize_search_text("وثائق_الإدارة").contains(&norm_q));
        let notes_hits = search_file_contents(&sub.join("notes.md"), &norm_q);
        assert_eq!(notes_hits.len(), 1);
        assert_eq!(notes_hits[0].0, 2);
        assert!(notes_hits[0].1.contains("الإدارة"));

        let bin_hits = search_file_contents(&sub.join("archive.bin"), &norm_q);
        assert_eq!(bin_hits.len(), 1);
        assert!(bin_hits[0].1.contains("إدارة"));

        assert!(
            normalize_search_text("مذكرة_سنوية.txt").contains(&normalize_search_text("مذكره"))
        );
        let _ = fs::remove_dir_all(&tmp);
    }
}
