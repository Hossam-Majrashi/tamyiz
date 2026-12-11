use std::env;
use std::path::PathBuf;

fn main() {
    println!("cargo:rerun-if-changed=c_shim/ffmpeg_shim.h");
    println!("cargo:rerun-if-changed=c_shim/ffmpeg_shim.c");

    let target_os = env::var("CARGO_CFG_TARGET_OS").unwrap_or_default();
    let target_arch = env::var("CARGO_CFG_TARGET_ARCH").unwrap_or_default();
    let manifest_dir = PathBuf::from(env::var("CARGO_MANIFEST_DIR").unwrap());

    let mut build = cc::Build::new();
    build.file("c_shim/ffmpeg_shim.c");
    build.include("c_shim");

    if target_os == "android" {
        let abi = match target_arch.as_str() {
            "aarch64" => "arm64-v8a",
            "arm" => "armeabi-v7a",
            "x86" => "x86",
            "x86_64" => "x86_64",
            other => panic!("Unsupported Android arch for FFmpeg: {other}"),
        };

        let ffmpeg_dir = manifest_dir
            .join("third_party")
            .join("ffmpeg")
            .join("android")
            .join(abi);
        let include_dir = ffmpeg_dir.join("include");
        let lib_dir = ffmpeg_dir.join("lib");

        if !lib_dir.join("libavformat.a").exists() {
            panic!(
                "Missing Android FFmpeg libraries in {}. Run scripts/build_ffmpeg_android.sh first.",
                lib_dir.display()
            );
        }

        build.include(&include_dir);
        println!("cargo:rustc-link-search=native={}", lib_dir.display());
        println!("cargo:rustc-link-lib=static=avformat");
        println!("cargo:rustc-link-lib=static=avcodec");
        println!("cargo:rustc-link-lib=static=swscale");
        println!("cargo:rustc-link-lib=static=swresample");
        println!("cargo:rustc-link-lib=static=avutil");
        println!("cargo:rustc-link-lib=dylib=z");
        println!("cargo:rustc-link-lib=dylib=m");
        println!("cargo:rustc-cdylib-link-arg=-Wl,-z,max-page-size=16384");
    } else {
        let libs = ["libavformat", "libavcodec", "libswscale", "libavutil"];
        for lib in libs {
            let found = pkg_config::Config::new()
                .probe(lib)
                .unwrap_or_else(|e| panic!("Failed to locate {lib} via pkg-config: {e}"));
            for inc in found.include_paths {
                build.include(inc);
            }
        }
    }

    build.compile("tamyiz_ffmpeg_shim");
}
