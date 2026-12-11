use std::ffi::c_void;
use std::os::raw::c_double;
use std::slice;

use crate::ffi;
use crate::frb_generated::StreamSink;
use crate::jobs::{register_job, unregister_job};

#[derive(Debug, Clone)]
pub struct LaqtatFrameData {
    pub timestamp_ms: i64,
    pub jpeg_bytes: Vec<u8>,
    pub width: i32,
    pub height: i32,
}

#[derive(Debug, Clone)]
pub struct LaqtatExtractResult {
    pub duration_ms: i64,
    pub video_width: i32,
    pub video_height: i32,
    pub frames: Vec<LaqtatFrameData>,
}

#[derive(Debug, Clone)]
pub struct LaqtatExtractProgress {
    pub progress: f64,
    pub done: bool,
    pub result: Option<LaqtatExtractResult>,
    pub error: Option<String>,
}

#[derive(Debug, Clone)]
pub struct LaqtatTileInput {
    pub jpeg_bytes: Vec<u8>,
    pub label: String,
}

pub fn compute_laqtat_timestamps(duration_ms: i64, count: i32, seed: i32) -> Vec<i64> {
    let n = count.max(1) as i64;
    if duration_ms <= 0 {
        return vec![0; n as usize];
    }

    let step = duration_ms as f64 / (n + 1) as f64;
    let mut out = Vec::with_capacity(n as usize);
    for i in 0..n {
        let base = step * (i + 1) as f64;
        let ts = if seed <= 0 {
            base.round() as i64
        } else {
            // Deterministic jitter within [-32%, +32%] of one step when regenerating
            let h = ((seed as u64).wrapping_mul(2654435761) ^ ((i as u64 + 1).wrapping_mul(2246822519)))
                % 65;
            let offset_frac = (h as f64 - 32.0) / 100.0;
            (base + step * offset_frac).round() as i64
        };
        out.push(ts.clamp(0, (duration_ms - 50).max(0)));
    }
    out
}

struct ExtractBridge<'a> {
    sink: &'a StreamSink<LaqtatExtractProgress>,
}

extern "C" fn on_extract_progress(progress: c_double, userdata: *mut c_void) {
    if userdata.is_null() {
        return;
    }
    let bridge = unsafe { &*(userdata as *const ExtractBridge<'_>) };
    let _ = bridge.sink.add(LaqtatExtractProgress {
        progress,
        done: false,
        result: None,
        error: None,
    });
}

pub fn extract_laqtat_frames(
    job_id: String,
    path: String,
    count: i32,
    high_quality: bool,
    seed: i32,
    sink: StreamSink<LaqtatExtractProgress>,
) -> Result<(), String> {
    let cancel_token = register_job(&job_id);
    let c_path = ffi::to_cstring(&path)?;

    let _ = sink.add(LaqtatExtractProgress {
        progress: 0.0,
        done: false,
        result: None,
        error: None,
    });

    // Probe duration and verify video stream first
    let probe_ptr = unsafe { ffi::tamyiz_probe_media(c_path.as_ptr()) };
    if probe_ptr.is_null() {
        unregister_job(&job_id);
        let msg = "Out of memory probing video".to_string();
        let _ = sink.add(LaqtatExtractProgress {
            progress: 0.0,
            done: true,
            result: None,
            error: Some(msg.clone()),
        });
        return Err(msg);
    }

    let (duration_ms, is_video, probe_err) = unsafe {
        let p = &*probe_ptr;
        let err = if !p.error_msg.is_null() {
            Some(ffi::cstr_to_string(p.error_msg))
        } else {
            None
        };
        (p.duration_ms, p.is_video != 0, err)
    };
    unsafe { ffi::tamyiz_free_probe_result(probe_ptr) };

    if let Some(err) = probe_err {
        unregister_job(&job_id);
        let _ = sink.add(LaqtatExtractProgress {
            progress: 0.0,
            done: true,
            result: None,
            error: Some(err.clone()),
        });
        return Err(err);
    }
    if !is_video {
        unregister_job(&job_id);
        let msg = "Selected file does not contain a video stream".to_string();
        let _ = sink.add(LaqtatExtractProgress {
            progress: 0.0,
            done: true,
            result: None,
            error: Some(msg.clone()),
        });
        return Err(msg);
    }

    let timestamps = compute_laqtat_timestamps(duration_ms, count, seed);
    let max_width = if high_quality { 960 } else { 480 };
    let bridge = ExtractBridge { sink: &sink };

    let batch_ptr = unsafe {
        ffi::tamyiz_extract_video_frames(
            c_path.as_ptr(),
            timestamps.as_ptr(),
            timestamps.len() as i32,
            max_width,
            cancel_token.as_ptr(),
            Some(on_extract_progress),
            (&bridge as *const ExtractBridge<'_>) as *mut c_void,
        )
    };
    unregister_job(&job_id);

    if batch_ptr.is_null() {
        let msg = "Out of memory extracting frames".to_string();
        let _ = sink.add(LaqtatExtractProgress {
            progress: 0.0,
            done: true,
            result: None,
            error: Some(msg.clone()),
        });
        return Err(msg);
    }

    let result = unsafe {
        let batch = &*batch_ptr;
        if !batch.error_msg.is_null() {
            Err(ffi::cstr_to_string(batch.error_msg))
        } else {
            let items = slice::from_raw_parts(batch.items, batch.count as usize);
            let mut frames = Vec::with_capacity(items.len());
            for (idx, item) in items.iter().enumerate() {
                frames.push(LaqtatFrameData {
                    timestamp_ms: timestamps[idx],
                    jpeg_bytes: ffi::copy_bytes(item.data, item.size),
                    width: item.width,
                    height: item.height,
                });
            }
            Ok(LaqtatExtractResult {
                duration_ms: if batch.duration_ms > 0 {
                    batch.duration_ms
                } else {
                    duration_ms
                },
                video_width: batch.video_width,
                video_height: batch.video_height,
                frames,
            })
        }
    };
    unsafe { ffi::tamyiz_free_frame_batch(batch_ptr) };

    match result {
        Ok(res) => {
            let _ = sink.add(LaqtatExtractProgress {
                progress: 1.0,
                done: true,
                result: Some(res),
                error: None,
            });
            Ok(())
        }
        Err(err) => {
            let _ = sink.add(LaqtatExtractProgress {
                progress: 0.0,
                done: true,
                result: None,
                error: Some(err.clone()),
            });
            Err(err)
        }
    }
}

pub fn export_laqtat_sheet(
    tiles: Vec<LaqtatTileInput>,
    is_png: bool,
) -> Result<Vec<u8>, String> {
    if tiles.is_empty() {
        return Err("No frames to export".to_string());
    }

    struct DecodedTile {
        rgb: Vec<u8>,
        w: usize,
        h: usize,
        label: String,
    }

    let mut decoded = Vec::with_capacity(tiles.len());
    for tile in tiles {
        let img_ptr = unsafe {
            ffi::tamyiz_decode_image_to_rgb24(tile.jpeg_bytes.as_ptr(), tile.jpeg_bytes.len() as i32)
        };
        if img_ptr.is_null() {
            return Err("Out of memory decoding tile".to_string());
        }
        let dec = unsafe {
            let res = &*img_ptr;
            if !res.error_msg.is_null() {
                let err = ffi::cstr_to_string(res.error_msg);
                ffi::tamyiz_free_image_result(img_ptr);
                return Err(err);
            }
            let out = DecodedTile {
                rgb: ffi::copy_bytes(res.data, res.size),
                w: res.width as usize,
                h: res.height as usize,
                label: tile.label,
            };
            ffi::tamyiz_free_image_result(img_ptr);
            out
        };
        decoded.push(dec);
    }

    let tile_w = decoded[0].w.max(1);
    let tile_h = decoded[0].h.max(1);
    let cols = if decoded.len() <= 4 { 2 } else { 4 };
    let rows = (decoded.len() + cols - 1) / cols;

    let pad = (tile_w / 48).max(8);
    let gap = (tile_w / 64).max(6);
    let mut canvas_w = pad * 2 + cols * tile_w + (cols - 1) * gap;
    let mut canvas_h = pad * 2 + rows * tile_h + (rows - 1) * gap;
    if canvas_w % 2 != 0 {
        canvas_w += 1;
    }
    if canvas_h % 2 != 0 {
        canvas_h += 1;
    }

    // Background #232627 -> (35, 38, 39)
    let mut canvas = vec![0u8; canvas_w * canvas_h * 3];
    for px in canvas.chunks_exact_mut(3) {
        px[0] = 35;
        px[1] = 38;
        px[2] = 39;
    }

    let font_scale = (tile_w / 240).clamp(1, 4);

    for (idx, tile) in decoded.iter().enumerate() {
        let col = idx % cols;
        let row = idx / cols;
        let dst_x0 = pad + col * (tile_w + gap);
        let dst_y0 = pad + row * (tile_h + gap);

        let copy_w = tile.w.min(tile_w);
        let copy_h = tile.h.min(tile_h);
        for y in 0..copy_h {
            let src_start = y * tile.w * 3;
            let dst_start = ((dst_y0 + y) * canvas_w + dst_x0) * 3;
            canvas[dst_start..dst_start + copy_w * 3]
                .copy_from_slice(&tile.rgb[src_start..src_start + copy_w * 3]);
        }

        draw_timestamp_badge(
            &mut canvas,
            canvas_w,
            canvas_h,
            dst_x0,
            dst_y0,
            copy_w,
            copy_h,
            &tile.label,
            font_scale,
        );
    }

    let encoded_ptr = unsafe {
        ffi::tamyiz_encode_rgb24_image(
            canvas.as_ptr(),
            canvas_w as i32,
            canvas_h as i32,
            if is_png { 1 } else { 0 },
        )
    };
    if encoded_ptr.is_null() {
        return Err("Out of memory encoding sheet".to_string());
    }

    let out = unsafe {
        let res = &*encoded_ptr;
        if !res.error_msg.is_null() {
            Err(ffi::cstr_to_string(res.error_msg))
        } else {
            Ok(ffi::copy_bytes(res.data, res.size))
        }
    };
    unsafe { ffi::tamyiz_free_image_result(encoded_ptr) };
    out
}

fn glyph_5x7(ch: char) -> [u8; 7] {
    match ch {
        '0' => [0b01110, 0b10001, 0b10011, 0b10101, 0b11001, 0b10001, 0b01110],
        '1' => [0b00100, 0b01100, 0b00100, 0b00100, 0b00100, 0b00100, 0b01110],
        '2' => [0b01110, 0b10001, 0b00001, 0b00110, 0b01000, 0b10000, 0b11111],
        '3' => [0b11110, 0b00001, 0b00001, 0b01110, 0b00001, 0b00001, 0b11110],
        '4' => [0b00010, 0b00110, 0b01010, 0b10010, 0b11111, 0b00010, 0b00010],
        '5' => [0b11111, 0b10000, 0b11110, 0b00001, 0b00001, 0b10001, 0b01110],
        '6' => [0b00110, 0b01000, 0b10000, 0b11110, 0b10001, 0b10001, 0b01110],
        '7' => [0b11111, 0b00001, 0b00010, 0b00100, 0b01000, 0b01000, 0b01000],
        '8' => [0b01110, 0b10001, 0b10001, 0b01110, 0b10001, 0b10001, 0b01110],
        '9' => [0b01110, 0b10001, 0b10001, 0b01111, 0b00001, 0b00010, 0b01100],
        ':' => [0b00000, 0b00100, 0b00100, 0b00000, 0b00100, 0b00100, 0b00000],
        '.' => [0b00000, 0b00000, 0b00000, 0b00000, 0b00000, 0b01100, 0b01100],
        _ => [0; 7],
    }
}

#[allow(clippy::too_many_arguments)]
fn draw_timestamp_badge(
    canvas: &mut [u8],
    canvas_w: usize,
    canvas_h: usize,
    tile_x: usize,
    tile_y: usize,
    tile_w: usize,
    tile_h: usize,
    label: &str,
    scale: usize,
) {
    if label.is_empty() || tile_w < 40 || tile_h < 24 {
        return;
    }
    let char_w = 5 * scale;
    let char_h = 7 * scale;
    let spacing = scale;
    let text_w = label.chars().count() * (char_w + spacing) - spacing;
    let pad_x = 4 * scale;
    let pad_y = 3 * scale;
    let box_w = text_w + pad_x * 2;
    let box_h = char_h + pad_y * 2;
    let margin = 6 * scale;

    if box_w + margin * 2 > tile_w || box_h + margin * 2 > tile_h {
        return;
    }

    let bx0 = tile_x + tile_w - margin - box_w;
    let by0 = tile_y + tile_h - margin - box_h;

    for y in by0..(by0 + box_h).min(canvas_h) {
        for x in bx0..(bx0 + box_w).min(canvas_w) {
            let idx = (y * canvas_w + x) * 3;
            // Semi-dark pill #16171A blended 85%
            canvas[idx] = ((canvas[idx] as u16 * 15 + 22 * 85) / 100) as u8;
            canvas[idx + 1] = ((canvas[idx + 1] as u16 * 15 + 23 * 85) / 100) as u8;
            canvas[idx + 2] = ((canvas[idx + 2] as u16 * 15 + 26 * 85) / 100) as u8;
        }
    }

    let mut cx = bx0 + pad_x;
    let cy = by0 + pad_y;
    for ch in label.chars() {
        let g = glyph_5x7(ch);
        for (row_idx, row_bits) in g.iter().enumerate() {
            for col_idx in 0..5 {
                if (row_bits >> (4 - col_idx)) & 1 == 1 {
                    for sy in 0..scale {
                        for sx in 0..scale {
                            let px = cx + col_idx * scale + sx;
                            let py = cy + row_idx * scale + sy;
                            if px < canvas_w && py < canvas_h {
                                let idx = (py * canvas_w + px) * 3;
                                canvas[idx] = 232;
                                canvas[idx + 1] = 232;
                                canvas[idx + 2] = 234;
                            }
                        }
                    }
                }
            }
        }
        cx += char_w + spacing;
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::fs;
    use std::process::Command;

    #[test]
    fn timestamps_match_canonical_spacing_and_export_sheet() {
        // Matches LaqtatDesktop.dc.html: ~39.3s video with 16 frames -> 2.3s, 4.6s, ...
        let ts = compute_laqtat_timestamps(39_300, 16, 0);
        assert_eq!(ts.len(), 16);
        assert!((ts[0] - 2312).abs() <= 2);
        assert!((ts[15] - 36988).abs() <= 2);

        // Regenerate seed shifts timestamps while remaining in range
        let ts_regen = compute_laqtat_timestamps(39_300, 16, 1);
        assert_ne!(ts, ts_regen);
        assert!(ts_regen.iter().all(|&t| t >= 0 && t < 39_300));

        // End-to-end FFmpeg extraction + PNG/JPG sheet export
        let dir = std::env::temp_dir().join(format!("tamyiz_laqtat_{}", std::process::id()));
        let _ = fs::remove_dir_all(&dir);
        fs::create_dir_all(&dir).unwrap();
        let src = dir.join("sample.mp4");
        let status = Command::new("ffmpeg")
            .arg("-y")
            .args([
                "-f", "lavfi", "-i", "testsrc=size=320x180:rate=24:duration=2",
                "-c:v", "mpeg4",
                src.to_str().unwrap(),
            ])
            .status()
            .unwrap();
        assert!(status.success());

        let c_path = ffi::to_cstring(src.to_str().unwrap()).unwrap();
        let timestamps = compute_laqtat_timestamps(2000, 4, 0);
        let cancel = std::sync::atomic::AtomicI32::new(0);
        let batch_ptr = unsafe {
            ffi::tamyiz_extract_video_frames(
                c_path.as_ptr(),
                timestamps.as_ptr(),
                4,
                240,
                cancel.as_ptr(),
                None,
                std::ptr::null_mut(),
            )
        };
        assert!(!batch_ptr.is_null());
        let tiles = unsafe {
            let b = &*batch_ptr;
            assert!(b.error_msg.is_null());
            assert_eq!(b.count, 4);
            let items = slice::from_raw_parts(b.items, 4);
            items
                .iter()
                .enumerate()
                .map(|(i, item)| LaqtatTileInput {
                    jpeg_bytes: ffi::copy_bytes(item.data, item.size),
                    label: format!("00:0{}.0", i + 1),
                })
                .collect::<Vec<_>>()
        };
        unsafe { ffi::tamyiz_free_frame_batch(batch_ptr) };

        let png_bytes = export_laqtat_sheet(tiles.clone(), true).unwrap();
        assert!(png_bytes.starts_with(&[0x89, b'P', b'N', b'G']));

        let jpg_bytes = export_laqtat_sheet(tiles, false).unwrap();
        assert!(jpg_bytes.starts_with(&[0xFF, 0xD8, 0xFF]));

        let _ = fs::remove_dir_all(&dir);
    }
}
