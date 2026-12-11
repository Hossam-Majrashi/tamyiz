use std::ffi::c_void;
use std::os::raw::c_double;
use std::slice;

use crate::ffi;
use crate::frb_generated::StreamSink;
use crate::jobs::{register_job, unregister_job};

#[derive(Debug, Clone)]
pub struct CompareVideoDetails {
    pub codec_name: String,
    pub width: i32,
    pub height: i32,
    pub fps: f64,
    pub bitrate_kbps: i64,
    pub duration_ms: i64,
    pub file_size_bytes: i64,
}

#[derive(Debug, Clone)]
pub struct CompareFramePair {
    pub timestamp_ms: i64,
    pub frame1_bytes: Vec<u8>,
    pub frame2_bytes: Vec<u8>,
    pub heatmap_bytes: Vec<u8>,
    pub sharpness1: f64,
    pub sharpness2: f64,
    pub blockiness1: f64,
    pub blockiness2: f64,
    /// 1 = video 1 better, 2 = video 2 better, 0 = tie
    pub winner: i32,
}

#[derive(Debug, Clone)]
pub struct CompareAnalysisResult {
    pub video1: CompareVideoDetails,
    pub video2: CompareVideoDetails,
    /// 1 = video 1 better, 2 = video 2 better, 0 = tie
    pub winner: i32,
    pub confidence_label: String,
    pub win_count_video1: i32,
    pub win_count_video2: i32,
    pub total_frames: i32,
    pub reasons: Vec<String>,
    pub sharpness1: f64,
    pub sharpness2: f64,
    pub blockiness1: f64,
    pub blockiness2: f64,
    pub effective_height1: i32,
    pub effective_height2: i32,
    pub upscaled1: bool,
    pub upscaled2: bool,
    pub frames: Vec<CompareFramePair>,
}

#[derive(Debug, Clone)]
pub struct CompareAnalysisProgress {
    pub progress: f64,
    pub stage_label: String,
    pub done: bool,
    pub result: Option<CompareAnalysisResult>,
    pub error: Option<String>,
}

pub fn probe_video_for_compare(path: String) -> Result<CompareVideoDetails, String> {
    let c_path = ffi::to_cstring(&path)?;
    unsafe {
        let ptr = ffi::tamyiz_probe_video_details(c_path.as_ptr());
        if ptr.is_null() {
            return Err("Out of memory probing video".to_string());
        }
        let res = &*ptr;
        if !res.error_msg.is_null() {
            let err = ffi::cstr_to_string(res.error_msg);
            ffi::tamyiz_free_video_details(ptr);
            return Err(err);
        }
        let info = CompareVideoDetails {
            codec_name: ffi::cstr_to_string(res.codec_name),
            width: res.width,
            height: res.height,
            fps: res.fps,
            bitrate_kbps: res.bitrate_kbps,
            duration_ms: res.duration_ms,
            file_size_bytes: res.file_size_bytes,
        };
        ffi::tamyiz_free_video_details(ptr);
        Ok(info)
    }
}

struct SampleBridge<'a> {
    sink: &'a StreamSink<CompareAnalysisProgress>,
    base: f64,
    span: f64,
    stage_label: &'a str,
}

extern "C" fn on_sample_progress(progress: c_double, userdata: *mut c_void) {
    if userdata.is_null() {
        return;
    }
    let bridge = unsafe { &*(userdata as *const SampleBridge<'_>) };
    let _ = bridge.sink.add(CompareAnalysisProgress {
        progress: (bridge.base + progress * bridge.span).clamp(0.0, 0.99),
        stage_label: bridge.stage_label.to_string(),
        done: false,
        result: None,
        error: None,
    });
}

struct OwnedSample {
    luma: Vec<u8>,
    luma_w: usize,
    luma_h: usize,
    preview_bytes: Vec<u8>,
}

fn sample_video_owned(
    path: &str,
    timestamps: &[i64],
    cancel_ptr: *const i32,
    sink: &StreamSink<CompareAnalysisProgress>,
    base: f64,
    span: f64,
    stage_label: &str,
) -> Result<Vec<OwnedSample>, String> {
    let c_path = ffi::to_cstring(path)?;
    let bridge = SampleBridge {
        sink,
        base,
        span,
        stage_label,
    };

    let batch_ptr = unsafe {
        ffi::tamyiz_sample_video_compare(
            c_path.as_ptr(),
            timestamps.as_ptr(),
            timestamps.len() as i32,
            1280,
            cancel_ptr,
            Some(on_sample_progress),
            (&bridge as *const SampleBridge<'_>) as *mut c_void,
        )
    };
    if batch_ptr.is_null() {
        return Err("Out of memory sampling video".to_string());
    }

    let out = unsafe {
        let batch = &*batch_ptr;
        if !batch.error_msg.is_null() {
            Err(ffi::cstr_to_string(batch.error_msg))
        } else {
            let items = slice::from_raw_parts(batch.items, batch.count as usize);
            let mut vec = Vec::with_capacity(items.len());
            for item in items {
                let luma_len = (item.luma_width.max(0) as usize) * (item.luma_height.max(0) as usize);
                vec.push(OwnedSample {
                    luma: ffi::copy_bytes(item.luma_data, luma_len as i32),
                    luma_w: item.luma_width as usize,
                    luma_h: item.luma_height as usize,
                    preview_bytes: ffi::copy_bytes(item.preview_bytes, item.preview_size),
                });
            }
            Ok(vec)
        }
    };
    unsafe { ffi::tamyiz_free_compare_batch(batch_ptr) };
    out
}

pub fn analyze_video_comparison(
    job_id: String,
    path1: String,
    path2: String,
    sample_count: i32,
    sink: StreamSink<CompareAnalysisProgress>,
) -> Result<(), String> {
    let cancel_token = register_job(&job_id);
    let count = sample_count.clamp(4, 30);

    let emit_err = |err: String| {
        let _ = sink.add(CompareAnalysisProgress {
            progress: 0.0,
            stage_label: String::new(),
            done: true,
            result: None,
            error: Some(err.clone()),
        });
        Err(err)
    };

    let _ = sink.add(CompareAnalysisProgress {
        progress: 0.02,
        stage_label: "جاري قراءة خصائص الفيديوهين...".to_string(),
        done: false,
        result: None,
        error: None,
    });

    let video1 = match probe_video_for_compare(path1.clone()) {
        Ok(v) => v,
        Err(e) => {
            unregister_job(&job_id);
            return emit_err(e);
        }
    };
    let video2 = match probe_video_for_compare(path2.clone()) {
        Ok(v) => v,
        Err(e) => {
            unregister_job(&job_id);
            return emit_err(e);
        }
    };

    let common_dur = match (video1.duration_ms > 0, video2.duration_ms > 0) {
        (true, true) => video1.duration_ms.min(video2.duration_ms),
        (true, false) => video1.duration_ms,
        (false, true) => video2.duration_ms,
        (false, false) => 0,
    };

    let timestamps = compute_aligned_timestamps(common_dur, count);

    let samples1 = match sample_video_owned(
        &path1,
        &timestamps,
        cancel_token.as_ptr(),
        &sink,
        0.05,
        0.40,
        "جاري فحص لقطات الفيديو 1...",
    ) {
        Ok(s) => s,
        Err(e) => {
            unregister_job(&job_id);
            return emit_err(e);
        }
    };

    let samples2 = match sample_video_owned(
        &path2,
        &timestamps,
        cancel_token.as_ptr(),
        &sink,
        0.45,
        0.40,
        "جاري فحص لقطات الفيديو 2...",
    ) {
        Ok(s) => s,
        Err(e) => {
            unregister_job(&job_id);
            return emit_err(e);
        }
    };

    let _ = sink.add(CompareAnalysisProgress {
        progress: 0.88,
        stage_label: "جاري حساب الحدة والتكتل والدقة الفعلية...".to_string(),
        done: false,
        result: None,
        error: None,
    });

    let n = samples1.len().min(samples2.len());
    let mut frames = Vec::with_capacity(n);
    let mut sharp1_sum = 0.0;
    let mut sharp2_sum = 0.0;
    let mut block1_sum = 0.0;
    let mut block2_sum = 0.0;
    let mut eff_ratio1_sum = 0.0;
    let mut eff_ratio2_sum = 0.0;
    let mut wins1 = 0i32;
    let mut wins2 = 0i32;

    for i in 0..n {
        if cancel_token.load(std::sync::atomic::Ordering::SeqCst) != 0 {
            unregister_job(&job_id);
            return emit_err("CANCELLED".to_string());
        }

        let s1 = &samples1[i];
        let s2 = &samples2[i];

        let m1 = analyze_luma_metrics(&s1.luma, s1.luma_w, s1.luma_h);
        let m2 = analyze_luma_metrics(&s2.luma, s2.luma_w, s2.luma_h);

        sharp1_sum += m1.sharpness;
        sharp2_sum += m2.sharpness;
        block1_sum += m1.blockiness;
        block2_sum += m2.blockiness;
        eff_ratio1_sum += m1.effective_scale;
        eff_ratio2_sum += m2.effective_scale;

        let eff_h1 = (s1.luma_h as f64) * m1.effective_scale;
        let eff_h2 = (s2.luma_h as f64) * m2.effective_scale;
        let fscore1 = frame_quality_score(m1.sharpness, m1.blockiness, eff_h1);
        let fscore2 = frame_quality_score(m2.sharpness, m2.blockiness, eff_h2);

        let frame_winner = if fscore1 > fscore2 * 1.03 {
            wins1 += 1;
            1
        } else if fscore2 > fscore1 * 1.03 {
            wins2 += 1;
            2
        } else {
            0
        };

        let heatmap_bytes = build_diff_heatmap_png(
            &s1.luma,
            s1.luma_w,
            s1.luma_h,
            &s2.luma,
            s2.luma_w,
            s2.luma_h,
        )?;

        frames.push(CompareFramePair {
            timestamp_ms: timestamps[i],
            frame1_bytes: s1.preview_bytes.clone(),
            frame2_bytes: s2.preview_bytes.clone(),
            heatmap_bytes,
            sharpness1: m1.sharpness,
            sharpness2: m2.sharpness,
            blockiness1: m1.blockiness,
            blockiness2: m2.blockiness,
            winner: frame_winner,
        });
    }

    unregister_job(&job_id);

    let denom = n.max(1) as f64;
    let avg_sharp1 = sharp1_sum / denom;
    let avg_sharp2 = sharp2_sum / denom;
    let avg_block1 = block1_sum / denom;
    let avg_block2 = block2_sum / denom;
    let avg_scale1 = eff_ratio1_sum / denom;
    let avg_scale2 = eff_ratio2_sum / denom;

    let (eff_h1, upscaled1) = resolve_effective_height(video1.height, avg_scale1);
    let (eff_h2, upscaled2) = resolve_effective_height(video2.height, avg_scale2);

    let summary = compute_verdict_and_reasons(
        &video1,
        &video2,
        avg_sharp1,
        avg_sharp2,
        avg_block1,
        avg_block2,
        eff_h1,
        eff_h2,
        upscaled1,
        upscaled2,
        wins1,
        wins2,
        n as i32,
    );

    let result = CompareAnalysisResult {
        video1,
        video2,
        winner: summary.winner,
        confidence_label: summary.confidence_label,
        win_count_video1: wins1,
        win_count_video2: wins2,
        total_frames: n as i32,
        reasons: summary.reasons,
        sharpness1: avg_sharp1,
        sharpness2: avg_sharp2,
        blockiness1: avg_block1,
        blockiness2: avg_block2,
        effective_height1: eff_h1,
        effective_height2: eff_h2,
        upscaled1,
        upscaled2,
        frames,
    };

    let _ = sink.add(CompareAnalysisProgress {
        progress: 1.0,
        stage_label: "اكتملت المقارنة".to_string(),
        done: true,
        result: Some(result),
        error: None,
    });
    Ok(())
}

pub(crate) fn compute_aligned_timestamps(duration_ms: i64, count: i32) -> Vec<i64> {
    let n = count.max(1) as i64;
    if duration_ms <= 0 {
        return vec![0; n as usize];
    }
    let step = duration_ms as f64 / (n + 1) as f64;
    (0..n)
        .map(|i| {
            let ts = (step * (i + 1) as f64).round() as i64;
            ts.clamp(0, (duration_ms - 50).max(0))
        })
        .collect()
}

pub(crate) struct LumaMetrics {
    pub sharpness: f64,
    pub blockiness: f64,
    pub effective_scale: f64,
}

pub(crate) fn analyze_luma_metrics(luma: &[u8], w: usize, h: usize) -> LumaMetrics {
    if w < 16 || h < 16 || luma.len() < w * h {
        return LumaMetrics {
            sharpness: 0.0,
            blockiness: 1.0,
            effective_scale: 1.0,
        };
    }

    // 1. Sharpness via mean discrete Laplacian energy
    let mut lap_sum: u64 = 0;
    let mut lap_count: u64 = 0;
    for y in 1..(h - 1) {
        let row = y * w;
        for x in 1..(w - 1) {
            let c = luma[row + x] as i32;
            let lap = (4 * c
                - luma[row + x - 1] as i32
                - luma[row + x + 1] as i32
                - luma[row - w + x] as i32
                - luma[row + w + x] as i32)
                .abs() as u64;
            lap_sum += lap;
            lap_count += 1;
        }
    }
    let sharpness = if lap_count > 0 {
        (lap_sum as f64 / lap_count as f64) * 12.0
    } else {
        0.0
    };

    // 2. 8x8 DCT block-boundary discontinuity ratio (Wang et al.)
    let mut bh_sum: u64 = 0;
    let mut bh_cnt: u64 = 0;
    let mut ih_sum: u64 = 0;
    let mut ih_cnt: u64 = 0;

    for y in 0..h {
        let row = y * w;
        for x in 1..w {
            let d = (luma[row + x] as i32 - luma[row + x - 1] as i32).abs() as u64;
            if x % 8 == 0 {
                bh_sum += d;
                bh_cnt += 1;
            } else {
                ih_sum += d;
                ih_cnt += 1;
            }
        }
    }

    let mut bv_sum: u64 = 0;
    let mut bv_cnt: u64 = 0;
    let mut iv_sum: u64 = 0;
    let mut iv_cnt: u64 = 0;

    for y in 1..h {
        let row = y * w;
        let prev = (y - 1) * w;
        for x in 0..w {
            let d = (luma[row + x] as i32 - luma[prev + x] as i32).abs() as u64;
            if y % 8 == 0 {
                bv_sum += d;
                bv_cnt += 1;
            } else {
                iv_sum += d;
                iv_cnt += 1;
            }
        }
    }

    let bh = if bh_cnt > 0 { bh_sum as f64 / bh_cnt as f64 } else { 0.0 };
    let ih = if ih_cnt > 0 { (ih_sum as f64 / ih_cnt as f64).max(0.5) } else { 1.0 };
    let bv = if bv_cnt > 0 { bv_sum as f64 / bv_cnt as f64 } else { 0.0 };
    let iv = if iv_cnt > 0 { (iv_sum as f64 / iv_cnt as f64).max(0.5) } else { 1.0 };
    let blockiness = ((bh / ih) + (bv / iv)) * 0.5;

    // 3. Upscale detection: compare stride-1 vs stride-2 second-difference curvature
    // on strong edges while skipping 8x8 block boundaries (which add synthetic 1px steps).
    let mut d1_sum: f64 = 0.0;
    let mut d2_sum: f64 = 0.0;
    for y in 2..(h - 2) {
        if y % 8 == 0 || (y + 1) % 8 == 0 || (y - 1) % 8 == 0 {
            continue;
        }
        let row = y * w;
        for x in 2..(w - 2) {
            if x % 8 == 0 || (x + 1) % 8 == 0 || (x - 1) % 8 == 0 {
                continue;
            }
            let gx2 = (luma[row + x + 2] as i32 - luma[row + x - 2] as i32).abs();
            let gy2 = (luma[(y + 2) * w + x] as i32 - luma[(y - 2) * w + x] as i32).abs();
            if gx2 + gy2 > 20 {
                let c = luma[row + x] as i32;
                let curv1 = (luma[row + x - 1] as i32 - 2 * c + luma[row + x + 1] as i32).abs()
                    + (luma[(y - 1) * w + x] as i32 - 2 * c + luma[(y + 1) * w + x] as i32).abs();
                let curv2 = (luma[row + x - 2] as i32 - 2 * c + luma[row + x + 2] as i32).abs()
                    + (luma[(y - 2) * w + x] as i32 - 2 * c + luma[(y + 2) * w + x] as i32).abs();
                d1_sum += curv1 as f64;
                d2_sum += curv2 as f64;
            }
        }
    }

    let effective_scale = if d2_sum > 1000.0 {
        let ratio = d1_sum / d2_sum;
        // Native sharp video typically has ratio >= 0.45; upscaled video drops to 0.12..0.38
        (ratio / 0.46).sqrt().clamp(0.35, 1.0)
    } else {
        1.0
    };

    LumaMetrics {
        sharpness,
        blockiness,
        effective_scale,
    }
}

pub(crate) fn resolve_effective_height(nominal_height: i32, avg_scale: f64) -> (i32, bool) {
    if nominal_height <= 0 {
        return (0, false);
    }
    if avg_scale >= 0.88 {
        return (nominal_height, false);
    }
    let raw_eff = ((nominal_height as f64) * avg_scale).round() as i32;
    let tiers = [240, 360, 480, 540, 720, 900, 1080, 1440, 2160];
    let mut best_tier = raw_eff;
    let mut best_dist = i32::MAX;
    for tier in tiers {
        if tier < nominal_height {
            let d = (raw_eff - tier).abs();
            if d < best_dist {
                best_dist = d;
                best_tier = tier;
            }
        }
    }
    let chosen = if best_dist <= 75 { best_tier } else { (raw_eff / 10) * 10 };
    (chosen.max(144), chosen < nominal_height - 40)
}

fn frame_quality_score(sharpness: f64, blockiness: f64, eff_height: f64) -> f64 {
    let sharp_term = sharpness.max(0.0);
    let block_penalty = (blockiness - 0.95).max(0.05);
    let res_factor = (eff_height / 720.0).clamp(0.25, 3.0);
    (sharp_term * res_factor) / block_penalty
}

struct VerdictSummary {
    winner: i32,
    confidence_label: String,
    reasons: Vec<String>,
}

#[allow(clippy::too_many_arguments)]
fn compute_verdict_and_reasons(
    v1: &CompareVideoDetails,
    v2: &CompareVideoDetails,
    sharp1: f64,
    sharp2: f64,
    block1: f64,
    block2: f64,
    eff_h1: i32,
    eff_h2: i32,
    upscaled1: bool,
    upscaled2: bool,
    wins1: i32,
    wins2: i32,
    total_frames: i32,
) -> VerdictSummary {
    let s_max = sharp1.max(sharp2).max(1.0);
    let s_norm1 = sharp1 / s_max;
    let s_norm2 = sharp2 / s_max;

    let inv_b1 = 1.0 / block1.max(0.8);
    let inv_b2 = 1.0 / block2.max(0.8);
    let b_max = inv_b1.max(inv_b2);
    let b_norm1 = inv_b1 / b_max;
    let b_norm2 = inv_b2 / b_max;

    let r_max = (eff_h1.max(eff_h2) as f64).max(1.0);
    let r_norm1 = eff_h1 as f64 / r_max;
    let r_norm2 = eff_h2 as f64 / r_max;

    let br_max = (v1.bitrate_kbps.max(v2.bitrate_kbps) as f64).max(1.0);
    let br_norm1 = v1.bitrate_kbps as f64 / br_max;
    let br_norm2 = v2.bitrate_kbps as f64 / br_max;

    let total1 = 0.35 * s_norm1 + 0.25 * b_norm1 + 0.25 * r_norm1 + 0.15 * br_norm1;
    let total2 = 0.35 * s_norm2 + 0.25 * b_norm2 + 0.25 * r_norm2 + 0.15 * br_norm2;
    let diff = (total1 - total2).abs();

    let winner = if diff < 0.025 && (wins1 - wins2).abs() <= 1 {
        0
    } else if total1 > total2 {
        1
    } else {
        2
    };

    let win_frames = if winner == 1 {
        wins1
    } else if winner == 2 {
        wins2
    } else {
        wins1.max(wins2)
    };
    let win_frac = if total_frames > 0 {
        win_frames as f64 / total_frames as f64
    } else {
        0.0
    };

    let confidence_label = if winner == 0 {
        "نتيجة متقاربة".to_string()
    } else if diff >= 0.12 || win_frac >= 0.75 {
        "ثقة عالية".to_string()
    } else if diff >= 0.05 || win_frac >= 0.55 {
        "ثقة متوسطة".to_string()
    } else {
        "فارق بسيط".to_string()
    };

    let mut reasons = Vec::with_capacity(3);

    // Reason 1: Real vs upscaled resolution
    if winner == 2 && upscaled1 && !upscaled2 {
        reasons.push(format!(
            "دقة حقيقية {}p، والفيديو 1 مكبّر من ~{}p",
            eff_h2, eff_h1
        ));
    } else if winner == 1 && upscaled2 && !upscaled1 {
        reasons.push(format!(
            "دقة حقيقية {}p، والفيديو 2 مكبّر من ~{}p",
            eff_h1, eff_h2
        ));
    } else if eff_h1 != eff_h2 {
        let (win_id, hi_h, lo_h, lo_up) = if eff_h2 > eff_h1 {
            (2, eff_h2, eff_h1, upscaled1)
        } else {
            (1, eff_h1, eff_h2, upscaled2)
        };
        let prefix = if lo_up { "~" } else { "" };
        reasons.push(format!(
            "الدقة الفعلية للفيديو {} أعلى ({}p مقابل {}{}p)",
            win_id, hi_h, prefix, lo_h
        ));
    } else {
        let up_note = if upscaled1 && upscaled2 {
            " (كلاهما مكبّر)"
        } else {
            " (دقة أصلية)"
        };
        reasons.push(format!(
            "تطابق الدقة الفعلية عند {}p{}",
            eff_h1, up_note
        ));
    }

    // Reason 2: Sharpness % difference
    if sharp1 > 0.1 && sharp2 > 0.1 {
        if sharp2 >= sharp1 {
            let pct = (((sharp2 - sharp1) / sharp1) * 100.0).round() as i32;
            if winner == 1 {
                reasons.push(format!(
                    "حدة الفيديو 1 ({:.0}) قريبة من الفيديو 2 ({:.0})",
                    sharp1, sharp2
                ));
            } else {
                reasons.push(format!(
                    "الحدة أعلى بنسبة {}% ({:.0} مقابل {:.0})",
                    pct, sharp2, sharp1
                ));
            }
        } else {
            let pct = (((sharp1 - sharp2) / sharp2) * 100.0).round() as i32;
            if winner == 2 {
                reasons.push(format!(
                    "حدة الفيديو 2 ({:.0}) قريبة من الفيديو 1 ({:.0})",
                    sharp2, sharp1
                ));
            } else {
                reasons.push(format!(
                    "الحدة أعلى بنسبة {}% ({:.0} مقابل {:.0})",
                    pct, sharp1, sharp2
                ));
            }
        }
    } else {
        reasons.push("الحدة متقاربة في اللقطات المفحوصة".to_string());
    }

    // Reason 3: Blockiness or bitrate comparison
    if (block1 - block2).abs() >= 0.03 {
        if block2 < block1 {
            reasons.push(format!(
                "تكتل الضغط أقل في الفيديو 2 ({:.2} مقابل {:.2})",
                block2, block1
            ));
        } else {
            reasons.push(format!(
                "تكتل الضغط أقل في الفيديو 1 ({:.2} مقابل {:.2})",
                block1, block2
            ));
        }
    } else {
        let mbps1 = v1.bitrate_kbps as f64 / 1000.0;
        let mbps2 = v2.bitrate_kbps as f64 / 1000.0;
        reasons.push(format!(
            "معدل البت {:.1} Mbps مقابل {:.1} Mbps",
            mbps1, mbps2
        ));
    }

    VerdictSummary {
        winner,
        confidence_label,
        reasons,
    }
}

fn build_diff_heatmap_png(
    luma1: &[u8],
    w1: usize,
    h1: usize,
    luma2: &[u8],
    w2: usize,
    h2: usize,
) -> Result<Vec<u8>, String> {
    if w1 == 0 || h1 == 0 || w2 == 0 || h2 == 0 {
        return Err("Empty luma frame for heatmap".to_string());
    }
    let target_w = w1.max(w2).min(960);
    let target_h = h1.max(h2).min(540);
    let mut rgb = vec![0u8; target_w * target_h * 3];

    for y in 0..target_h {
        let y1 = (y * h1) / target_h;
        let y2 = (y * h2) / target_h;
        for x in 0..target_w {
            let x1 = (x * w1) / target_w;
            let x2 = (x * w2) / target_w;
            let p1 = luma1[y1 * w1 + x1] as i32;
            let p2 = luma2[y2 * w2 + x2] as i32;
            let d = ((p1 - p2).abs() * 4).min(255) as u8;
            let (r, g, b) = heatmap_palette(d);
            let idx = (y * target_w + x) * 3;
            rgb[idx] = r;
            rgb[idx + 1] = g;
            rgb[idx + 2] = b;
        }
    }

    let encoded_ptr = unsafe {
        ffi::tamyiz_encode_rgb24_image(rgb.as_ptr(), target_w as i32, target_h as i32, 1)
    };
    if encoded_ptr.is_null() {
        return Err("Out of memory encoding heatmap".to_string());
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

fn heatmap_palette(v: u8) -> (u8, u8, u8) {
    let t = v as f32 / 255.0;
    if t < 0.15 {
        // Near-identical: dark slate #1C2029
        (28, 32, 41)
    } else if t < 0.45 {
        // Mild difference: slate -> #6FA8FF blue
        let u = (t - 0.15) / 0.30;
        (
            (28.0 + u * (111.0 - 28.0)) as u8,
            (32.0 + u * (168.0 - 32.0)) as u8,
            (41.0 + u * (255.0 - 41.0)) as u8,
        )
    } else if t < 0.75 {
        // Moderate difference: blue -> #FFA24C amber
        let u = (t - 0.45) / 0.30;
        (
            (111.0 + u * (255.0 - 111.0)) as u8,
            (168.0 + u * (162.0 - 168.0)) as u8,
            (255.0 + u * (76.0 - 255.0)) as u8,
        )
    } else {
        // High difference: amber -> #FF4E4E hot red
        let u = (t - 0.75) / 0.25;
        (
            255,
            (162.0 + u * (78.0 - 162.0)) as u8,
            (76.0 + u * (78.0 - 76.0)) as u8,
        )
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::fs;
    use std::process::Command;

    #[test]
    fn compare_detects_upscaled_and_heavily_compressed_video() {
        let dir = std::env::temp_dir().join(format!("tamyiz_compare_{}", std::process::id()));
        let _ = fs::remove_dir_all(&dir);
        fs::create_dir_all(&dir).unwrap();

        let src_hq = dir.join("hq_720p.mp4");
        let src_up = dir.join("upscaled_360_to_720.mp4");

        // Video 2 (HQ): sharp 720p zoneplate/mandelbrot/testsrc2 at high bitrate
        let st1 = Command::new("ffmpeg")
            .arg("-y")
            .args([
                "-f", "lavfi", "-i", "testsrc2=size=1280x720:rate=24:duration=2",
                "-c:v", "mpeg4", "-b:v", "4000k",
                src_hq.to_str().unwrap(),
            ])
            .status()
            .unwrap();
        assert!(st1.success());

        // Video 1 (Upscaled + compressed): downscale to 320x180, heavily compress, upscale back to 1280x720
        let st2 = Command::new("ffmpeg")
            .arg("-y")
            .args([
                "-f", "lavfi", "-i", "testsrc2=size=320x180:rate=24:duration=2",
                "-vf", "scale=1280:720:flags=bilinear",
                "-c:v", "mpeg4", "-b:v", "250k",
                src_up.to_str().unwrap(),
            ])
            .status()
            .unwrap();
        assert!(st2.success());

        let d1 = probe_video_for_compare(src_up.to_string_lossy().into_owned()).unwrap();
        let d2 = probe_video_for_compare(src_hq.to_string_lossy().into_owned()).unwrap();
        assert_eq!(d1.width, 1280);
        assert_eq!(d2.width, 1280);
        assert!(d2.bitrate_kbps > d1.bitrate_kbps);

        let ts = compute_aligned_timestamps(2000, 4);
        let cancel = std::sync::atomic::AtomicI32::new(0);
        let c1 = ffi::to_cstring(src_up.to_str().unwrap()).unwrap();
        let c2 = ffi::to_cstring(src_hq.to_str().unwrap()).unwrap();

        let b1 = unsafe {
            ffi::tamyiz_sample_video_compare(
                c1.as_ptr(), ts.as_ptr(), 4, 640, cancel.as_ptr(), None, std::ptr::null_mut(),
            )
        };
        let b2 = unsafe {
            ffi::tamyiz_sample_video_compare(
                c2.as_ptr(), ts.as_ptr(), 4, 640, cancel.as_ptr(), None, std::ptr::null_mut(),
            )
        };
        assert!(!b1.is_null() && !b2.is_null());

        let (m1_avg, m2_avg) = unsafe {
            let s1 = slice::from_raw_parts((*b1).items, 4);
            let s2 = slice::from_raw_parts((*b2).items, 4);
            let l1 = ffi::copy_bytes(s1[0].luma_data, s1[0].luma_width * s1[0].luma_height);
            let l2 = ffi::copy_bytes(s2[0].luma_data, s2[0].luma_width * s2[0].luma_height);
            let m1 = analyze_luma_metrics(&l1, s1[0].luma_width as usize, s1[0].luma_height as usize);
            let m2 = analyze_luma_metrics(&l2, s2[0].luma_width as usize, s2[0].luma_height as usize);

            let heatmap = build_diff_heatmap_png(
                &l1, s1[0].luma_width as usize, s1[0].luma_height as usize,
                &l2, s2[0].luma_width as usize, s2[0].luma_height as usize,
            ).unwrap();
            assert!(heatmap.starts_with(&[0x89, b'P', b'N', b'G']));
            (m1, m2)
        };

        unsafe {
            ffi::tamyiz_free_compare_batch(b1);
            ffi::tamyiz_free_compare_batch(b2);
        }

        assert!(m2_avg.sharpness > m1_avg.sharpness, "HQ sharp {} vs up {}", m2_avg.sharpness, m1_avg.sharpness);
        assert!(m2_avg.effective_scale > m1_avg.effective_scale, "HQ scale {} vs up {}", m2_avg.effective_scale, m1_avg.effective_scale);

        let (eff1, is_up1) = resolve_effective_height(720, m1_avg.effective_scale);
        let (eff2, is_up2) = resolve_effective_height(720, m2_avg.effective_scale);
        assert!(is_up1, "Video 1 should be flagged as upscaled (eff1={eff1})");
        assert!(!is_up2 && eff2 == 720, "Video 2 should be true 720p (eff2={eff2}, is_up2={is_up2})");

        let _ = fs::remove_dir_all(&dir);
    }
}
