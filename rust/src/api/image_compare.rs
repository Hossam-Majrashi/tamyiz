use std::ffi::{CStr, CString};
use std::fs;
use std::path::Path;

use crate::ffi;

#[derive(Debug, Clone)]
pub struct ImageCompareResult {
    pub width_a: i32,
    pub height_a: i32,
    pub width_b: i32,
    pub height_b: i32,
    pub size_a_bytes: i64,
    pub size_b_bytes: i64,
    pub psnr_db: f64,
    pub ssim_approx: f64,
    pub sharpness_a: f64,
    pub sharpness_b: f64,
    pub mean_pixel_diff: f64,
    pub png_a: Vec<u8>,
    pub png_b: Vec<u8>,
    pub heatmap_png: Vec<u8>,
    pub summary: String,
}

fn decode_rgb24_from_file(path: &str) -> Result<(Vec<u8>, i32, i32, i64), String> {
    let bytes = fs::read(path).map_err(|e| format!("تعذر قراءة الصورة {path}: {e}"))?;
    let file_size = bytes.len() as i64;
    let res = unsafe { ffi::tamyiz_decode_image_to_rgb24(bytes.as_ptr(), bytes.len() as i32) };
    if res.is_null() {
        return Err("فشل فك تشفير الصورة".to_string());
    }
    unsafe {
        if !(*res).error_msg.is_null() {
            let err = CStr::from_ptr((*res).error_msg).to_string_lossy().into_owned();
            ffi::tamyiz_free_image_result(res);
            return Err(err);
        }
        let w = (*res).width;
        let h = (*res).height;
        let data = ffi::copy_bytes((*res).data, (*res).size);
        ffi::tamyiz_free_image_result(res);
        if w <= 0 || h <= 0 || data.len() < (w * h * 3) as usize {
            return Err("بيانات الصورة غير مكتملة".to_string());
        }
        Ok((data, w, h, file_size))
    }
}

fn encode_rgb24_to_png(rgb: &[u8], w: i32, h: i32) -> Result<Vec<u8>, String> {
    let res = unsafe { ffi::tamyiz_encode_rgb24_image(rgb.as_ptr(), w, h, 1) };
    if res.is_null() {
        return Err("فشل ترميز صورة PNG".to_string());
    }
    unsafe {
        if !(*res).error_msg.is_null() {
            let err = CStr::from_ptr((*res).error_msg).to_string_lossy().into_owned();
            ffi::tamyiz_free_image_result(res);
            return Err(err);
        }
        let out = ffi::copy_bytes((*res).data, (*res).size);
        ffi::tamyiz_free_image_result(res);
        Ok(out)
    }
}

fn compute_sharpness_laplacian(rgb: &[u8], w: usize, h: usize) -> f64 {
    if w < 3 || h < 3 {
        return 0.0;
    }
    let luma = |x: usize, y: usize| -> f64 {
        let idx = (y * w + x) * 3;
        0.299 * (rgb[idx] as f64) + 0.587 * (rgb[idx + 1] as f64) + 0.114 * (rgb[idx + 2] as f64)
    };
    let mut sum = 0.0f64;
    let mut sum_sq = 0.0f64;
    let mut count = 0usize;
    let step = ((w * h) / 60000).clamp(1, 4);
    for y in (1..h - 1).step_by(step) {
        for x in (1..w - 1).step_by(step) {
            let lap = luma(x - 1, y) + luma(x + 1, y) + luma(x, y - 1) + luma(x, y + 1) - 4.0 * luma(x, y);
            sum += lap;
            sum_sq += lap * lap;
            count += 1;
        }
    }
    if count == 0 {
        return 0.0;
    }
    let mean = sum / (count as f64);
    ((sum_sq / (count as f64)) - mean * mean).max(0.0).sqrt()
}

pub fn compare_two_images(path_a: String, path_b: String) -> Result<ImageCompareResult, String> {
    if !Path::new(&path_a).is_file() || !Path::new(&path_b).is_file() {
        return Err("يرجى التأكد من وجود الصورتين المختارتين".to_string());
    }
    let (rgb_a, wa, ha, size_a) = decode_rgb24_from_file(&path_a)?;
    let (rgb_b, wb, hb, size_b) = decode_rgb24_from_file(&path_b)?;

    let png_a = encode_rgb24_to_png(&rgb_a, wa, ha)?;
    let png_b = encode_rgb24_to_png(&rgb_b, wb, hb)?;

    let sharpness_a = compute_sharpness_laplacian(&rgb_a, wa as usize, ha as usize);
    let sharpness_b = compute_sharpness_laplacian(&rgb_b, wb as usize, hb as usize);

    let cmp_w = wa.min(wb).max(1) as usize;
    let cmp_h = ha.min(hb).max(1) as usize;
    let mut heat = vec![0u8; cmp_w * cmp_h * 3];

    let mut mse_sum = 0.0f64;
    let mut abs_sum = 0.0f64;
    let mut sum_x = 0.0f64;
    let mut sum_y = 0.0f64;
    let mut sum_xx = 0.0f64;
    let mut sum_yy = 0.0f64;
    let mut sum_xy = 0.0f64;

    let wa_u = wa as usize;
    let ha_u = ha as usize;
    let wb_u = wb as usize;
    let hb_u = hb as usize;

    for y in 0..cmp_h {
        let ya = (y * ha_u) / cmp_h;
        let yb = (y * hb_u) / cmp_h;
        for x in 0..cmp_w {
            let xa = (x * wa_u) / cmp_w;
            let xb = (x * wb_u) / cmp_w;
            let ia = (ya * wa_u + xa) * 3;
            let ib = (yb * wb_u + xb) * 3;
            let dr = (rgb_a[ia] as f64 - rgb_b[ib] as f64).abs();
            let dg = (rgb_a[ia + 1] as f64 - rgb_b[ib + 1] as f64).abs();
            let db = (rgb_a[ia + 2] as f64 - rgb_b[ib + 2] as f64).abs();
            mse_sum += (dr * dr + dg * dg + db * db) / 3.0;
            let mean_d = (dr + dg + db) / 3.0;
            abs_sum += mean_d;

            let la = 0.299 * (rgb_a[ia] as f64) + 0.587 * (rgb_a[ia + 1] as f64) + 0.114 * (rgb_a[ia + 2] as f64);
            let lb = 0.299 * (rgb_b[ib] as f64) + 0.587 * (rgb_b[ib + 1] as f64) + 0.114 * (rgb_b[ib + 2] as f64);
            sum_x += la;
            sum_y += lb;
            sum_xx += la * la;
            sum_yy += lb * lb;
            sum_xy += la * lb;

            // Boost contrast in heatmap for small compression artifacts
            let amp = (mean_d * 4.5).clamp(0.0, 255.0) as u8;
            let oh = (y * cmp_w + x) * 3;
            heat[oh] = amp;
            heat[oh + 1] = if amp > 128 { 255 - amp } else { amp / 2 };
            heat[oh + 2] = 255u8.saturating_sub(amp) / 4;
        }
    }

    let n = (cmp_w * cmp_h) as f64;
    let mse = mse_sum / n;
    let psnr_db = if mse <= 0.0001 {
        99.0
    } else {
        10.0 * ((255.0 * 255.0) / mse).log10()
    };
    let mean_pixel_diff = abs_sum / n;

    let mx = sum_x / n;
    let my = sum_y / n;
    let vx = (sum_xx / n - mx * mx).max(0.0);
    let vy = (sum_yy / n - my * my).max(0.0);
    let cov = sum_xy / n - mx * my;
    let c1 = (0.01f64 * 255.0).powi(2);
    let c2 = (0.03f64 * 255.0).powi(2);
    let ssim_approx = (((2.0 * mx * my + c1) * (2.0 * cov + c2))
        / ((mx * mx + my * my + c1) * (vx + vy + c2)))
        .clamp(0.0, 1.0);

    let heatmap_png = encode_rgb24_to_png(&heat, cmp_w as i32, cmp_h as i32)?;
    let _ = CString::new(""); // keep lint clean

    let summary = if psnr_db >= 90.0 && wa == wb && ha == hb {
        "الصورتان متطابقتان بصرياً تقريباً بدون فروقات ملموسة".to_string()
    } else if sharpness_a >= sharpness_b * 1.08 {
        "الصورة الأولى أعلى حدةً وتفصيلاً من الصورة الثانية".to_string()
    } else if sharpness_b >= sharpness_a * 1.08 {
        "الصورة الثانية أعلى حدةً وتفصيلاً من الصورة الأولى".to_string()
    } else {
        format!("فارق متوسط {:.2} بمقياس PSNR {:.1} dB", mean_pixel_diff, psnr_db)
    };

    Ok(ImageCompareResult {
        width_a: wa,
        height_a: ha,
        width_b: wb,
        height_b: hb,
        size_a_bytes: size_a,
        size_b_bytes: size_b,
        psnr_db,
        ssim_approx,
        sharpness_a,
        sharpness_b,
        mean_pixel_diff,
        png_a,
        png_b,
        heatmap_png,
        summary,
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn image_compare_computes_metrics_for_identical_and_altered_pngs() {
        let dir = std::env::temp_dir().join(format!("tamyiz_img_cmp_{}", std::process::id()));
        fs::create_dir_all(&dir).unwrap();
        let w = 32;
        let h = 24;
        let mut rgb_a = vec![0u8; w * h * 3];
        let mut rgb_b = vec![0u8; w * h * 3];
        for y in 0..h {
            for x in 0..w {
                let i = (y * w + x) * 3;
                rgb_a[i] = ((x * 7) % 255) as u8;
                rgb_a[i + 1] = ((y * 10) % 255) as u8;
                rgb_a[i + 2] = 120;
                rgb_b[i] = rgb_a[i].saturating_add(12);
                rgb_b[i + 1] = rgb_a[i + 1];
                rgb_b[i + 2] = 120;
            }
        }
        let pa = dir.join("a.png");
        let pb = dir.join("b.png");
        fs::write(&pa, encode_rgb24_to_png(&rgb_a, w as i32, h as i32).unwrap()).unwrap();
        fs::write(&pb, encode_rgb24_to_png(&rgb_b, w as i32, h as i32).unwrap()).unwrap();

        let res = compare_two_images(pa.to_string_lossy().into(), pb.to_string_lossy().into()).unwrap();
        assert_eq!(res.width_a, 32);
        assert_eq!(res.height_b, 24);
        assert!(res.psnr_db > 15.0 && res.psnr_db < 60.0);
        assert!(!res.heatmap_png.is_empty());

        let _ = fs::remove_dir_all(&dir);
    }
}
