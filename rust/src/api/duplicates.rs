use std::collections::HashMap;
use std::fs::{self, File};
use std::io::{Read, Seek, SeekFrom};
use std::path::{Path, PathBuf};
use std::sync::atomic::Ordering;

use crate::frb_generated::StreamSink;
use crate::jobs::{register_job, unregister_job};

const PARTIAL_EDGE_BYTES: usize = 16 * 1024;
const HASH_CHUNK_BYTES: usize = 64 * 1024;

/// 0 = video, 1 = image, 2 = other file
#[derive(Debug, Clone)]
pub struct DuplicateItemData {
    pub name: String,
    pub full_path: String,
    pub parent_dir: String,
    pub relative_path: String,
}

#[derive(Debug, Clone)]
pub struct DuplicateGroupData {
    pub category: i32,
    pub size_bytes: i64,
    pub wasted_bytes: i64,
    pub sha256_prefix: String,
    pub files: Vec<DuplicateItemData>,
}

#[derive(Debug, Clone)]
pub struct DuplicateScanProgress {
    pub scanned_files: i32,
    pub candidate_files: i32,
    pub hashed_files: i32,
    pub duplicate_groups: Vec<DuplicateGroupData>,
    pub total_duplicate_files: i32,
    pub total_wasted_bytes: i64,
    pub done: bool,
    pub error: Option<String>,
}

pub fn scan_duplicates_directory(
    job_id: String,
    root_dir: String,
    sink: StreamSink<DuplicateScanProgress>,
) {
    let cancel_token = register_job(&job_id);
    std::thread::spawn(move || {
        let res = run_duplicate_scan(&root_dir, &cancel_token, &sink);
        unregister_job(&job_id);
        if let Err(err) = res {
            let _ = sink.add(DuplicateScanProgress {
                scanned_files: 0,
                candidate_files: 0,
                hashed_files: 0,
                duplicate_groups: Vec::new(),
                total_duplicate_files: 0,
                total_wasted_bytes: 0,
                done: true,
                error: Some(err),
            });
        }
    });
}

pub fn delete_file_at_path(path: String) -> Result<(), String> {
    let p = Path::new(&path);
    if !p.exists() || !p.is_file() {
        return Err("الملف غير موجود".to_string());
    }
    fs::remove_file(p).map_err(|e| format!("تعذر حذف الملف: {e}"))
}

#[derive(Clone)]
struct ScannedFile {
    path: PathBuf,
    size: u64,
}

fn run_duplicate_scan(
    root_dir: &str,
    cancel_token: &std::sync::atomic::AtomicI32,
    sink: &StreamSink<DuplicateScanProgress>,
) -> Result<(), String> {
    let root = Path::new(root_dir);
    if !root.exists() || !root.is_dir() {
        return Err("المجلد المحدد غير موجود أو لا يمكن قراءته".to_string());
    }

    let mut stack = vec![root.to_path_buf()];
    let mut by_size: HashMap<u64, Vec<ScannedFile>> = HashMap::new();
    let mut scanned_files: i32 = 0;

    while let Some(dir) = stack.pop() {
        if cancel_token.load(Ordering::SeqCst) != 0 {
            return Err("CANCELLED".to_string());
        }
        let entries = match fs::read_dir(&dir) {
            Ok(rd) => rd,
            Err(_) => continue,
        };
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
                stack.push(path);
            } else if ft.is_file() {
                let len = match entry.metadata() {
                    Ok(m) => m.len(),
                    Err(_) => continue,
                };
                scanned_files += 1;
                if len > 0 {
                    by_size.entry(len).or_default().push(ScannedFile { path, size: len });
                }
                if scanned_files % 100 == 0 {
                    let _ = sink.add(DuplicateScanProgress {
                        scanned_files,
                        candidate_files: 0,
                        hashed_files: 0,
                        duplicate_groups: Vec::new(),
                        total_duplicate_files: 0,
                        total_wasted_bytes: 0,
                        done: false,
                        error: None,
                    });
                }
            }
        }
    }

    let size_buckets: Vec<Vec<ScannedFile>> = by_size
        .into_values()
        .filter(|list| list.len() >= 2)
        .collect();
    let candidate_files: i32 = size_buckets.iter().map(|v| v.len() as i32).sum();

    let mut partial_buckets: Vec<Vec<ScannedFile>> = Vec::new();
    for bucket in size_buckets {
        if cancel_token.load(Ordering::SeqCst) != 0 {
            return Err("CANCELLED".to_string());
        }
        let mut by_partial: HashMap<[u8; 32], Vec<ScannedFile>> = HashMap::new();
        for item in bucket {
            if let Ok(p_hash) = partial_sha256(&item.path, item.size) {
                by_partial.entry(p_hash).or_default().push(item);
            }
        }
        for sub in by_partial.into_values() {
            if sub.len() >= 2 {
                partial_buckets.push(sub);
            }
        }
    }

    let mut hashed_files: i32 = 0;
    let mut final_groups: Vec<DuplicateGroupData> = Vec::new();

    for bucket in partial_buckets {
        if cancel_token.load(Ordering::SeqCst) != 0 {
            return Err("CANCELLED".to_string());
        }
        let size = bucket[0].size;
        let mut by_full: HashMap<[u8; 32], Vec<ScannedFile>> = HashMap::new();
        for item in bucket {
            if cancel_token.load(Ordering::SeqCst) != 0 {
                return Err("CANCELLED".to_string());
            }
            if let Ok(full_hash) = full_sha256(&item.path, cancel_token)? {
                by_full.entry(full_hash).or_default().push(item);
            }
            hashed_files += 1;
            if hashed_files % 10 == 0 {
                let _ = sink.add(DuplicateScanProgress {
                    scanned_files,
                    candidate_files,
                    hashed_files,
                    duplicate_groups: final_groups.clone(),
                    total_duplicate_files: final_groups
                        .iter()
                        .map(|g| (g.files.len() as i32) - 1)
                        .sum(),
                    total_wasted_bytes: final_groups.iter().map(|g| g.wasted_bytes).sum(),
                    done: false,
                    error: None,
                });
            }
        }

        for (hash_bytes, mut dup_items) in by_full {
            if dup_items.len() < 2 {
                continue;
            }
            dup_items.sort_by(|a, b| a.path.cmp(&b.path));
            let wasted = (dup_items.len() as i64 - 1) * (size as i64);
            let category = classify_category(&dup_items[0].path);
            let sha_prefix = hash_bytes[..6]
                .iter()
                .map(|b| format!("{b:02x}"))
                .collect::<String>();

            let files = dup_items
                .into_iter()
                .map(|it| {
                    let name = it
                        .path
                        .file_name()
                        .and_then(|s| s.to_str())
                        .unwrap_or_default()
                        .to_string();
                    let full_path = it.path.to_string_lossy().into_owned();
                    let parent_dir = it
                        .path
                        .parent()
                        .unwrap_or(root)
                        .to_string_lossy()
                        .into_owned();
                    let relative_path = match it.path.strip_prefix(root) {
                        Ok(rel) => format!("./{}", rel.to_string_lossy().replace('\\', "/")),
                        Err(_) => full_path.clone(),
                    };
                    DuplicateItemData {
                        name,
                        full_path,
                        parent_dir,
                        relative_path,
                    }
                })
                .collect();

            final_groups.push(DuplicateGroupData {
                category,
                size_bytes: size as i64,
                wasted_bytes: wasted,
                sha256_prefix: sha_prefix,
                files,
            });
        }
    }

    final_groups.sort_by(|a, b| b.wasted_bytes.cmp(&a.wasted_bytes));
    let total_duplicate_files: i32 = final_groups
        .iter()
        .map(|g| (g.files.len() as i32) - 1)
        .sum();
    let total_wasted_bytes: i64 = final_groups.iter().map(|g| g.wasted_bytes).sum();

    let _ = sink.add(DuplicateScanProgress {
        scanned_files,
        candidate_files,
        hashed_files,
        duplicate_groups: final_groups,
        total_duplicate_files,
        total_wasted_bytes,
        done: true,
        error: None,
    });
    Ok(())
}

pub(crate) fn classify_category(path: &Path) -> i32 {
    let ext = path
        .extension()
        .and_then(|s| s.to_str())
        .unwrap_or("")
        .to_ascii_lowercase();
    match ext.as_str() {
        "mp4" | "mkv" | "mov" | "webm" | "avi" | "m4v" | "flv" | "wmv" | "ts" | "3gp" => 0,
        "jpg" | "jpeg" | "png" | "webp" | "gif" | "bmp" | "heic" | "heif" | "avif" | "svg"
        | "tiff" | "tif" => 1,
        _ => 2,
    }
}

pub(crate) fn partial_sha256(path: &Path, size: u64) -> Result<[u8; 32], ()> {
    let mut file = File::open(path).map_err(|_| ())?;
    let mut hasher = Sha256::new();
    hasher.update(&size.to_le_bytes());

    let mut buf = [0u8; PARTIAL_EDGE_BYTES];
    let n1 = file.read(&mut buf).map_err(|_| ())?;
    hasher.update(&buf[..n1]);

    if size > (PARTIAL_EDGE_BYTES as u64) * 2 {
        file.seek(SeekFrom::Start(size - PARTIAL_EDGE_BYTES as u64))
            .map_err(|_| ())?;
        let n2 = file.read(&mut buf).map_err(|_| ())?;
        hasher.update(&buf[..n2]);
    }
    Ok(hasher.finalize())
}

pub(crate) fn full_sha256(
    path: &Path,
    cancel_token: &std::sync::atomic::AtomicI32,
) -> Result<Result<[u8; 32], ()>, String> {
    let mut file = match File::open(path) {
        Ok(f) => f,
        Err(_) => return Ok(Err(())),
    };
    let mut hasher = Sha256::new();
    let mut buf = [0u8; HASH_CHUNK_BYTES];
    loop {
        if cancel_token.load(Ordering::SeqCst) != 0 {
            return Err("CANCELLED".to_string());
        }
        let n = match file.read(&mut buf) {
            Ok(0) => break,
            Ok(n) => n,
            Err(_) => return Ok(Err(())),
        };
        hasher.update(&buf[..n]);
    }
    Ok(Ok(hasher.finalize()))
}

// Pure-Rust FIPS 180-4 SHA-256
struct Sha256 {
    state: [u32; 8],
    bit_len: u64,
    buffer: [u8; 64],
    buf_len: usize,
}

impl Sha256 {
    const K: [u32; 64] = [
        0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4,
        0xab1c5ed5, 0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe,
        0x9bdc06a7, 0xc19bf174, 0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f,
        0x4a7484aa, 0x5cb0a9dc, 0x76f988da, 0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7,
        0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967, 0x27b70a85, 0x2e1b2138, 0x4d2c6dfc,
        0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85, 0xa2bfe8a1, 0xa81a664b,
        0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070, 0x19a4c116,
        0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
        0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7,
        0xc67178f2,
    ];

    fn new() -> Self {
        Self {
            state: [
                0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a, 0x510e527f, 0x9b05688c, 0x1f83d9ab,
                0x5be0cd19,
            ],
            bit_len: 0,
            buffer: [0u8; 64],
            buf_len: 0,
        }
    }

    fn update(&mut self, data: &[u8]) {
        self.bit_len = self.bit_len.wrapping_add((data.len() as u64) * 8);
        let mut idx = 0;
        if self.buf_len > 0 {
            let take = (64 - self.buf_len).min(data.len());
            self.buffer[self.buf_len..self.buf_len + take].copy_from_slice(&data[..take]);
            self.buf_len += take;
            idx += take;
            if self.buf_len == 64 {
                let block = self.buffer;
                self.compress(&block);
                self.buf_len = 0;
            }
        }
        while idx + 64 <= data.len() {
            let block: [u8; 64] = data[idx..idx + 64].try_into().unwrap();
            self.compress(&block);
            idx += 64;
        }
        if idx < data.len() {
            let rem = data.len() - idx;
            self.buffer[..rem].copy_from_slice(&data[idx..]);
            self.buf_len = rem;
        }
    }

    fn finalize(mut self) -> [u8; 32] {
        self.buffer[self.buf_len] = 0x80;
        self.buf_len += 1;
        if self.buf_len > 56 {
            for b in &mut self.buffer[self.buf_len..64] {
                *b = 0;
            }
            let block = self.buffer;
            self.compress(&block);
            self.buf_len = 0;
        }
        for b in &mut self.buffer[self.buf_len..56] {
            *b = 0;
        }
        self.buffer[56..64].copy_from_slice(&self.bit_len.to_be_bytes());
        let block = self.buffer;
        self.compress(&block);

        let mut out = [0u8; 32];
        for (i, word) in self.state.iter().enumerate() {
            out[i * 4..i * 4 + 4].copy_from_slice(&word.to_be_bytes());
        }
        out
    }

    fn compress(&mut self, block: &[u8; 64]) {
        let mut w = [0u32; 64];
        for i in 0..16 {
            w[i] = u32::from_be_bytes(block[i * 4..i * 4 + 4].try_into().unwrap());
        }
        for i in 16..64 {
            let s0 = w[i - 15].rotate_right(7) ^ w[i - 15].rotate_right(18) ^ (w[i - 15] >> 3);
            let s1 = w[i - 2].rotate_right(17) ^ w[i - 2].rotate_right(19) ^ (w[i - 2] >> 10);
            w[i] = w[i - 16]
                .wrapping_add(s0)
                .wrapping_add(w[i - 7])
                .wrapping_add(s1);
        }

        let [mut a, mut b, mut c, mut d, mut e, mut f, mut g, mut h] = self.state;
        for i in 0..64 {
            let s1 = e.rotate_right(6) ^ e.rotate_right(11) ^ e.rotate_right(25);
            let ch = (e & f) ^ ((!e) & g);
            let temp1 = h
                .wrapping_add(s1)
                .wrapping_add(ch)
                .wrapping_add(Self::K[i])
                .wrapping_add(w[i]);
            let s0 = a.rotate_right(2) ^ a.rotate_right(13) ^ a.rotate_right(22);
            let maj = (a & b) ^ (a & c) ^ (b & c);
            let temp2 = s0.wrapping_add(maj);

            h = g;
            g = f;
            f = e;
            e = d.wrapping_add(temp1);
            d = c;
            c = b;
            b = a;
            a = temp1.wrapping_add(temp2);
        }

        self.state[0] = self.state[0].wrapping_add(a);
        self.state[1] = self.state[1].wrapping_add(b);
        self.state[2] = self.state[2].wrapping_add(c);
        self.state[3] = self.state[3].wrapping_add(d);
        self.state[4] = self.state[4].wrapping_add(e);
        self.state[5] = self.state[5].wrapping_add(f);
        self.state[6] = self.state[6].wrapping_add(g);
        self.state[7] = self.state[7].wrapping_add(h);
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::sync::atomic::AtomicI32;

    #[test]
    fn sha256_matches_nist_abc_vector() {
        let mut h = Sha256::new();
        h.update(b"abc");
        let digest = h.finalize();
        let hex: String = digest.iter().map(|b| format!("{b:02x}")).collect();
        assert_eq!(
            hex,
            "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
        );
    }

    #[test]
    fn detects_exact_duplicates_for_videos_images_and_files() {
        let tmp = std::env::temp_dir().join(format!("tamyiz_dups_{}", std::process::id()));
        let _ = fs::remove_dir_all(&tmp);
        fs::create_dir_all(tmp.join("sub")).unwrap();

        let vid_bytes = vec![0xAAu8; 4096];
        fs::write(tmp.join("clip1.mp4"), &vid_bytes).unwrap();
        fs::write(tmp.join("sub/clip1_copy.mp4"), &vid_bytes).unwrap();

        let img_bytes = vec![0x55u8; 1024];
        fs::write(tmp.join("pic_a.jpg"), &img_bytes).unwrap();
        fs::write(tmp.join("pic_b.jpg"), &img_bytes).unwrap();
        fs::write(tmp.join("sub/pic_c.jpg"), &img_bytes).unwrap();

        // Same size as img_bytes but different byte -> must NOT be grouped together!
        let mut different_img = img_bytes.clone();
        different_img[500] = 0x99;
        fs::write(tmp.join("unique.jpg"), &different_img).unwrap();

        let cancel = AtomicI32::new(0);
        let h_vid1 = full_sha256(&tmp.join("clip1.mp4"), &cancel).unwrap().unwrap();
        let h_vid2 = full_sha256(&tmp.join("sub/clip1_copy.mp4"), &cancel)
            .unwrap()
            .unwrap();
        assert_eq!(h_vid1, h_vid2);

        let h_img1 = full_sha256(&tmp.join("pic_a.jpg"), &cancel).unwrap().unwrap();
        let h_uniq = full_sha256(&tmp.join("unique.jpg"), &cancel).unwrap().unwrap();
        assert_ne!(h_img1, h_uniq);

        assert_eq!(classify_category(&tmp.join("clip1.mp4")), 0);
        assert_eq!(classify_category(&tmp.join("pic_a.jpg")), 1);
        assert_eq!(classify_category(&tmp.join("doc.pdf")), 2);

        let _ = fs::remove_dir_all(&tmp);
    }
}
