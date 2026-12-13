use std::collections::HashSet;
use std::fs;
use std::path::{Path, PathBuf};

use crate::ffi;

use super::deep_search::normalize_search_text;

#[derive(Debug, Clone)]
pub struct RenameRuleConfig {
    pub find_text: String,
    pub replace_text: String,
    pub prefix: String,
    pub suffix: String,
    /// Optional pattern supporting `{name}`, `{n}`, `{ext}`, `{res}`.
    /// When empty, keeps original stem and applies find/replace + prefix/suffix.
    pub pattern: String,
    pub start_index: i32,
    pub arabic_normalize_match: bool,
    pub lowercase: bool,
    pub replace_spaces: bool,
    pub recursive: bool,
}

#[derive(Debug, Clone)]
pub struct RenamePreviewItem {
    pub old_name: String,
    pub new_name: String,
    pub old_path: String,
    pub new_path: String,
    pub parent_dir: String,
    pub resolution_tag: String,
    pub changed: bool,
    pub collision: bool,
}

#[derive(Debug, Clone)]
pub struct BatchRenameApplyResult {
    pub renamed_count: i32,
    pub skipped_count: i32,
    pub errors: Vec<String>,
    pub applied_pairs: Vec<String>,
}

fn collect_files(root: &Path, recursive: bool) -> Vec<PathBuf> {
    let mut files = Vec::new();
    let mut stack = vec![root.to_path_buf()];
    while let Some(dir) = stack.pop() {
        let entries = match fs::read_dir(&dir) {
            Ok(e) => e,
            Err(_) => continue,
        };
        for entry in entries.flatten() {
            let p = entry.path();
            if p.is_dir() {
                if recursive
                    && !p
                        .file_name()
                        .and_then(|s| s.to_str())
                        .map(|s| s.starts_with('.'))
                        .unwrap_or(false)
                {
                    stack.push(p);
                }
            } else if p.is_file() {
                files.push(p);
            }
        }
    }
    files.sort();
    files
}

fn quick_resolution_tag(path: &Path) -> String {
    let ext = path
        .extension()
        .and_then(|s| s.to_str())
        .unwrap_or("")
        .to_ascii_lowercase();
    if !matches!(
        ext.as_str(),
        "mp4" | "mkv" | "mov" | "webm" | "avi" | "m4v" | "jpg" | "jpeg" | "png" | "webp"
    ) {
        return String::new();
    }
    if let Ok(c_path) = ffi::to_cstring(&path.to_string_lossy()) {
        let det = unsafe { ffi::tamyiz_probe_video_details(c_path.as_ptr()) };
        if !det.is_null() {
            unsafe {
                let tag = if (*det).error_msg.is_null() && (*det).height > 0 {
                    format!("{}p", (*det).height)
                } else {
                    String::new()
                };
                ffi::tamyiz_free_video_details(det);
                return tag;
            }
        }
    }
    String::new()
}

fn apply_find_replace(stem: &str, find: &str, replace: &str, arabic_norm: bool) -> String {
    if find.is_empty() {
        return stem.to_string();
    }
    if !arabic_norm {
        return stem.replace(find, replace);
    }
    if stem.contains(find) {
        return stem.replace(find, replace);
    }
    let norm_stem = normalize_search_text(stem);
    let norm_find = normalize_search_text(find);
    if norm_find.is_empty() || !norm_stem.contains(&norm_find) {
        return stem.to_string();
    }
    // Map normalized match back safely: replace normalized form when stem matches canonically
    norm_stem.replace(&norm_find, replace)
}

pub fn preview_batch_rename(
    root_dir: String,
    config: RenameRuleConfig,
) -> Result<Vec<RenamePreviewItem>, String> {
    let root = Path::new(&root_dir);
    if !root.is_dir() {
        return Err("المجلد المحدد غير موجود".to_string());
    }
    let files = collect_files(root, config.recursive);
    let mut items = Vec::with_capacity(files.len());
    let mut seen_targets: HashSet<String> = HashSet::new();

    for (idx, p) in files.iter().enumerate() {
        let old_name = p
            .file_name()
            .map(|s| s.to_string_lossy().into_owned())
            .unwrap_or_default();
        let parent_dir = p
            .parent()
            .map(|s| s.to_string_lossy().into_owned())
            .unwrap_or_else(|| root_dir.clone());
        let stem = p
            .file_stem()
            .map(|s| s.to_string_lossy().into_owned())
            .unwrap_or_else(|| old_name.clone());
        let ext = p
            .extension()
            .map(|s| s.to_string_lossy().into_owned())
            .unwrap_or_default();

        let res_tag = if config.pattern.contains("{res}") {
            quick_resolution_tag(p)
        } else {
            String::new()
        };

        let n_val = config.start_index.max(0) + (idx as i32);
        let num_str = format!("{:03}", n_val);

        let mut base = if config.pattern.trim().is_empty() {
            stem.clone()
        } else {
            let mut out = config
                .pattern
                .replace("{name}", &stem)
                .replace("{n}", &num_str)
                .replace("{ext}", &ext);
            if !res_tag.is_empty() {
                out = out.replace("{res}", &res_tag);
            } else {
                out = out.replace("_{res}", "").replace("-{res}", "").replace("{res}", "");
            }
            out
        };

        base = apply_find_replace(
            &base,
            &config.find_text,
            &config.replace_text,
            config.arabic_normalize_match,
        );
        if !config.prefix.is_empty() {
            base = format!("{}{}", config.prefix, base);
        }
        if !config.suffix.is_empty() {
            base = format!("{}{}", base, config.suffix);
        }
        if config.replace_spaces {
            base = base.replace(' ', "_");
        }
        if config.lowercase {
            base = base.to_lowercase();
        }
        if config.arabic_normalize_match && config.find_text.is_empty() && config.pattern.is_empty()
        {
            base = normalize_search_text(&base);
        }

        let sanitized: String = base
            .chars()
            .filter(|c| !matches!(c, '/' | '\\' | '\0'))
            .collect();
        let final_stem = if sanitized.trim().is_empty() {
            stem
        } else {
            sanitized
        };

        let new_name = if ext.is_empty() {
            final_stem
        } else {
            format!("{final_stem}.{ext}")
        };
        let new_path = Path::new(&parent_dir)
            .join(&new_name)
            .to_string_lossy()
            .into_owned();
        let old_path = p.to_string_lossy().into_owned();
        let changed = new_name != old_name;
        let collision = !seen_targets.insert(new_path.clone())
            || (changed && Path::new(&new_path).exists());

        items.push(RenamePreviewItem {
            old_name,
            new_name,
            old_path,
            new_path,
            parent_dir,
            resolution_tag: res_tag,
            changed,
            collision,
        });
    }

    Ok(items)
}

pub fn apply_batch_rename(items: Vec<RenamePreviewItem>) -> Result<BatchRenameApplyResult, String> {
    let mut renamed = 0i32;
    let mut skipped = 0i32;
    let mut errors = Vec::new();
    let mut applied_pairs = Vec::new();

    for item in items {
        if !item.changed || item.collision {
            skipped += 1;
            continue;
        }
        match fs::rename(&item.old_path, &item.new_path) {
            Ok(_) => {
                renamed += 1;
                applied_pairs.push(format!("{}\t{}", item.old_path, item.new_path));
            }
            Err(e) => errors.push(format!("{}: {e}", item.old_name)),
        }
    }

    Ok(BatchRenameApplyResult {
        renamed_count: renamed,
        skipped_count: skipped,
        errors,
        applied_pairs,
    })
}

pub fn undo_batch_rename(applied_pairs: Vec<String>) -> Result<i32, String> {
    let mut undone = 0i32;
    for pair in applied_pairs.into_iter().rev() {
        let mut parts = pair.splitn(2, '\t');
        if let (Some(old_p), Some(new_p)) = (parts.next(), parts.next()) {
            if Path::new(new_p).exists() && !Path::new(old_p).exists() {
                if fs::rename(new_p, old_p).is_ok() {
                    undone += 1;
                }
            }
        }
    }
    Ok(undone)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn batch_rename_preview_apply_and_undo_roundtrip() {
        let dir = std::env::temp_dir().join(format!("tamyiz_rename_{}", std::process::id()));
        fs::create_dir_all(&dir).unwrap();
        let f1 = dir.join("clip one.txt");
        let f2 = dir.join("clip two.txt");
        fs::write(&f1, b"1").unwrap();
        fs::write(&f2, b"2").unwrap();

        let cfg = RenameRuleConfig {
            find_text: String::new(),
            replace_text: String::new(),
            prefix: String::new(),
            suffix: String::new(),
            pattern: "Video_{n}".to_string(),
            start_index: 1,
            arabic_normalize_match: false,
            lowercase: false,
            replace_spaces: true,
            recursive: false,
        };
        let prev = preview_batch_rename(dir.to_string_lossy().into(), cfg).unwrap();
        assert_eq!(prev.len(), 2);
        assert!(prev.iter().all(|p| p.changed && !p.collision));

        let applied = apply_batch_rename(prev).unwrap();
        assert_eq!(applied.renamed_count, 2);
        assert!(dir.join("Video_001.txt").is_file());

        let undone = undo_batch_rename(applied.applied_pairs).unwrap();
        assert_eq!(undone, 2);
        assert!(f1.is_file());

        let _ = fs::remove_dir_all(&dir);
    }
}
