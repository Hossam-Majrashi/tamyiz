use std::fs;
use std::path::Path;
use std::ptr;

use crate::ffi;

#[derive(Debug, Clone)]
pub struct MetadataTagItem {
    pub scope: String,
    pub key: String,
    pub value: String,
    pub is_sensitive: bool,
}

#[derive(Debug, Clone)]
pub struct MetadataInspectResult {
    pub file_name: String,
    pub format_name: String,
    pub size_bytes: i64,
    pub sensitive_count: i32,
    pub tags: Vec<MetadataTagItem>,
    pub clean_supported: bool,
}

fn is_sensitive_key(key: &str) -> bool {
    let k = key.to_ascii_lowercase();
    k.contains("gps")
        || k.contains("location")
        || k.contains("latitude")
        || k.contains("longitude")
        || k.contains("camera")
        || k.contains("make")
        || k.contains("model")
        || k.contains("serial")
        || k.contains("author")
        || k.contains("artist")
        || k.contains("creator")
        || k.contains("software")
        || k.contains("encoder")
        || k.contains("creation_time")
        || k.contains("date")
        || k.contains("exif")
        || k.contains("xmp")
        || k.contains("iptc")
        || k.contains("com.apple.quicktime.location")
}

fn parse_jpeg_markers(data: &[u8]) -> Vec<MetadataTagItem> {
    let mut tags = Vec::new();
    if data.len() < 4 || data[0] != 0xFF || data[1] != 0xD8 {
        return tags;
    }
    let mut i = 2usize;
    while i + 4 <= data.len() {
        if data[i] != 0xFF {
            i += 1;
            continue;
        }
        let marker = data[i + 1];
        if marker == 0xDA || marker == 0xD9 {
            break;
        }
        if marker == 0x00 || (0xD0..=0xD8).contains(&marker) {
            i += 2;
            continue;
        }
        let seg_len = u16::from_be_bytes([data[i + 2], data[i + 3]]) as usize;
        if seg_len < 2 || i + 2 + seg_len > data.len() {
            break;
        }
        let payload = &data[i + 4..i + 2 + seg_len];
        if marker == 0xE1 {
            if payload.starts_with(b"Exif\0\0") {
                tags.push(MetadataTagItem {
                    scope: "EXIF APP1".to_string(),
                    key: "EXIF Block".to_string(),
                    value: format!("{} bytes", payload.len()),
                    is_sensitive: true,
                });
                if payload.windows(3).any(|w| w == b"GPS")
                    || payload.windows(2).any(|w| w == [0x88, 0x25] || w == [0x25, 0x88])
                {
                    tags.push(MetadataTagItem {
                        scope: "EXIF GPS".to_string(),
                        key: "GPS IFD Detected".to_string(),
                        value: "يحتوي على بيانات موقع جغرافي (GPS)".to_string(),
                        is_sensitive: true,
                    });
                }
            } else if payload.starts_with(b"http://ns.adobe.com/xap/") {
                tags.push(MetadataTagItem {
                    scope: "XMP APP1".to_string(),
                    key: "Adobe XMP Profile".to_string(),
                    value: format!("{} bytes", payload.len()),
                    is_sensitive: true,
                });
            }
        } else if marker == 0xED {
            tags.push(MetadataTagItem {
                scope: "IPTC APP13".to_string(),
                key: "Photoshop/IPTC Block".to_string(),
                value: format!("{} bytes", payload.len()),
                is_sensitive: true,
            });
        } else if marker == 0xFE {
            let comment = String::from_utf8_lossy(payload).trim().to_string();
            tags.push(MetadataTagItem {
                scope: "JPEG Comment".to_string(),
                key: "COM".to_string(),
                value: comment,
                is_sensitive: true,
            });
        }
        i += 2 + seg_len;
    }
    tags
}

fn parse_png_metadata_chunks(data: &[u8]) -> Vec<MetadataTagItem> {
    const PNG_SIG: &[u8] = b"\x89PNG\r\n\x1a\n";
    let mut tags = Vec::new();
    if data.len() < 8 || &data[..8] != PNG_SIG {
        return tags;
    }
    let mut i = 8usize;
    while i + 12 <= data.len() {
        let len = u32::from_be_bytes([data[i], data[i + 1], data[i + 2], data[i + 3]]) as usize;
        let ctype = &data[i + 4..i + 8];
        if i + 12 + len > data.len() {
            break;
        }
        let payload = &data[i + 8..i + 8 + len];
        let name = String::from_utf8_lossy(ctype).to_string();
        if matches!(ctype, b"tEXt" | b"iTXt" | b"zTXt" | b"eXIf" | b"tIME") {
            let preview = if ctype == b"tEXt" {
                let parts: Vec<&[u8]> = payload.splitn(2, |b| *b == 0).collect();
                if parts.len() == 2 {
                    format!(
                        "{} = {}",
                        String::from_utf8_lossy(parts[0]),
                        String::from_utf8_lossy(parts[1])
                    )
                } else {
                    format!("{} bytes", len)
                }
            } else {
                format!("{} bytes", len)
            };
            tags.push(MetadataTagItem {
                scope: "PNG Chunk".to_string(),
                key: name,
                value: preview,
                is_sensitive: true,
            });
        }
        i += 12 + len;
    }
    tags
}

pub fn inspect_file_metadata(path: String) -> Result<MetadataInspectResult, String> {
    let p = Path::new(&path);
    if !p.is_file() {
        return Err("الملف غير موجود".to_string());
    }
    let file_name = p
        .file_name()
        .map(|s| s.to_string_lossy().into_owned())
        .unwrap_or_default();
    let size_bytes = fs::metadata(p).map(|m| m.len() as i64).unwrap_or(0);

    let mut tags = Vec::new();
    let mut format_name = p
        .extension()
        .map(|s| s.to_string_lossy().to_ascii_lowercase())
        .unwrap_or_else(|| "unknown".to_string());

    if let Ok(bytes) = fs::read(p) {
        if bytes.starts_with(&[0xFF, 0xD8]) {
            format_name = "jpeg".to_string();
            tags.extend(parse_jpeg_markers(&bytes));
        } else if bytes.starts_with(b"\x89PNG\r\n\x1a\n") {
            format_name = "png".to_string();
            tags.extend(parse_png_metadata_chunks(&bytes));
        }
    }

    if let Ok(c_in) = ffi::to_cstring(&path) {
        let mut fmt_ptr: *mut libc::c_char = ptr::null_mut();
        let mut tsv_ptr: *mut libc::c_char = ptr::null_mut();
        let mut err_ptr: *mut libc::c_char = ptr::null_mut();
        let rc = unsafe {
            ffi::tamyiz_inspect_ff_metadata(
                c_in.as_ptr(),
                &mut fmt_ptr,
                &mut tsv_ptr,
                &mut err_ptr,
            )
        };
        if rc == 0 {
            if !fmt_ptr.is_null() {
                let fnm = unsafe { ffi::cstr_to_string(fmt_ptr) };
                if !fnm.is_empty() && !fnm.contains("pipe") {
                    format_name = fnm;
                }
                unsafe { ffi::tamyiz_free_cstr(fmt_ptr) };
            }
            if !tsv_ptr.is_null() {
                let raw = unsafe { ffi::cstr_to_string(tsv_ptr) };
                unsafe { ffi::tamyiz_free_cstr(tsv_ptr) };
                for line in raw.lines() {
                    let cols: Vec<&str> = line.splitn(3, '\t').collect();
                    if cols.len() == 3 {
                        tags.push(MetadataTagItem {
                            scope: cols[0].to_string(),
                            key: cols[1].to_string(),
                            value: cols[2].to_string(),
                            is_sensitive: is_sensitive_key(cols[1]),
                        });
                    }
                }
            }
        } else if !err_ptr.is_null() {
            unsafe { ffi::tamyiz_free_cstr(err_ptr) };
        }
    }

    let sensitive_count = tags.iter().filter(|t| t.is_sensitive).count() as i32;
    let ext = p
        .extension()
        .map(|s| s.to_string_lossy().to_ascii_lowercase())
        .unwrap_or_default();
    let clean_supported = matches!(
        ext.as_str(),
        "jpg" | "jpeg" | "png" | "mp4" | "mkv" | "mov" | "webm" | "mp3" | "m4a" | "flac"
    );

    Ok(MetadataInspectResult {
        file_name,
        format_name,
        size_bytes,
        sensitive_count,
        tags,
        clean_supported,
    })
}

fn strip_jpeg_bytes(data: &[u8]) -> Result<Vec<u8>, String> {
    if data.len() < 4 || data[0] != 0xFF || data[1] != 0xD8 {
        return Err("ملف JPEG غير صالح".to_string());
    }
    let mut out = Vec::with_capacity(data.len());
    out.extend_from_slice(&[0xFF, 0xD8]);
    let mut i = 2usize;
    while i < data.len() {
        if data[i] != 0xFF {
            out.extend_from_slice(&data[i..]);
            break;
        }
        if i + 1 >= data.len() {
            break;
        }
        let marker = data[i + 1];
        if marker == 0xDA || marker == 0xD9 {
            out.extend_from_slice(&data[i..]);
            break;
        }
        if marker == 0x00 || (0xD0..=0xD8).contains(&marker) {
            out.extend_from_slice(&data[i..i + 2]);
            i += 2;
            continue;
        }
        if i + 4 > data.len() {
            break;
        }
        let seg_len = u16::from_be_bytes([data[i + 2], data[i + 3]]) as usize;
        if seg_len < 2 || i + 2 + seg_len > data.len() {
            return Err("بنية JPEG تالفة".to_string());
        }
        // Keep JFIF APP0 (0xE0) and ICC profile APP2 (0xE2) for color accuracy; strip EXIF/XMP/IPTC/COM
        let strip = (0xE1..=0xEF).contains(&marker) && marker != 0xE2 || marker == 0xFE;
        if !strip {
            out.extend_from_slice(&data[i..i + 2 + seg_len]);
        }
        i += 2 + seg_len;
    }
    Ok(out)
}

fn strip_png_bytes(data: &[u8]) -> Result<Vec<u8>, String> {
    const PNG_SIG: &[u8] = b"\x89PNG\r\n\x1a\n";
    if data.len() < 8 || &data[..8] != PNG_SIG {
        return Err("ملف PNG غير صالح".to_string());
    }
    let mut out = Vec::with_capacity(data.len());
    out.extend_from_slice(PNG_SIG);
    let mut i = 8usize;
    while i + 12 <= data.len() {
        let len = u32::from_be_bytes([data[i], data[i + 1], data[i + 2], data[i + 3]]) as usize;
        let ctype = &data[i + 4..i + 8];
        if i + 12 + len > data.len() {
            return Err("بنية PNG تالفة".to_string());
        }
        if !matches!(ctype, b"tEXt" | b"iTXt" | b"zTXt" | b"eXIf" | b"tIME") {
            out.extend_from_slice(&data[i..i + 12 + len]);
        }
        i += 12 + len;
    }
    Ok(out)
}

pub fn strip_file_metadata(input_path: String, output_path: String) -> Result<i64, String> {
    let p = Path::new(&input_path);
    if !p.is_file() {
        return Err("الملف غير موجود".to_string());
    }
    let bytes = fs::read(p).map_err(|e| format!("تعذر القراءة: {e}"))?;
    if bytes.starts_with(&[0xFF, 0xD8]) {
        let cleaned = strip_jpeg_bytes(&bytes)?;
        fs::write(&output_path, &cleaned).map_err(|e| format!("تعذر الحفظ: {e}"))?;
        return Ok(cleaned.len() as i64);
    }
    if bytes.starts_with(b"\x89PNG\r\n\x1a\n") {
        let cleaned = strip_png_bytes(&bytes)?;
        fs::write(&output_path, &cleaned).map_err(|e| format!("تعذر الحفظ: {e}"))?;
        return Ok(cleaned.len() as i64);
    }

    let c_in = ffi::to_cstring(&input_path)?;
    let c_out = ffi::to_cstring(&output_path)?;
    let mut err_ptr: *mut libc::c_char = ptr::null_mut();
    let rc = unsafe { ffi::tamyiz_strip_ff_metadata(c_in.as_ptr(), c_out.as_ptr(), &mut err_ptr) };
    if rc != 0 {
        let msg = if !err_ptr.is_null() {
            let s = unsafe { ffi::cstr_to_string(err_ptr) };
            unsafe { ffi::tamyiz_free_cstr(err_ptr) };
            s
        } else {
            "فشل مسح البيانات الوصفية".to_string()
        };
        let _ = fs::remove_file(&output_path);
        return Err(msg);
    }
    Ok(fs::metadata(&output_path).map(|m| m.len() as i64).unwrap_or(0))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn strip_jpeg_removes_exif_app1_chunk_without_touching_image() {
        let mut fake_jpg = vec![0xFF, 0xD8];
        // APP1 EXIF segment
        let mut exif = b"Exif\0\0GPS_DATA_HERE".to_vec();
        let seg_len = (exif.len() + 2) as u16;
        fake_jpg.extend_from_slice(&[0xFF, 0xE1]);
        fake_jpg.extend_from_slice(&seg_len.to_be_bytes());
        fake_jpg.append(&mut exif);
        // SOS + EOI
        fake_jpg.extend_from_slice(&[0xFF, 0xDA, 0x00, 0x04, 0x11, 0x22, 0xFF, 0xD9]);

        let tags = parse_jpeg_markers(&fake_jpg);
        assert!(tags.iter().any(|t| t.is_sensitive));

        let cleaned = strip_jpeg_bytes(&fake_jpg).unwrap();
        assert!(parse_jpeg_markers(&cleaned).is_empty());
        assert!(cleaned.starts_with(&[0xFF, 0xD8]));
    }
}
