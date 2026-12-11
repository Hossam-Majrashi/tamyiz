#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
FFMPEG_SRC="${FFMPEG_SRC:-/tmp/ffmpeg-7.1.1}"
OUT_BASE="$ROOT_DIR/rust/third_party/ffmpeg/android"
NDK_DIR="${ANDROID_NDK_HOME:-/home/hossam/Android/Sdk/ndk/28.2.13676358}"
TOOLCHAIN="$NDK_DIR/toolchains/llvm/prebuilt/linux-x86_64"
API=24
JOBS="$(nproc)"

if [[ ! -d "$FFMPEG_SRC" ]]; then
  echo "Downloading FFmpeg 7.1.1..."
  curl -fSL -o /tmp/ffmpeg-7.1.1.tar.xz https://ffmpeg.org/releases/ffmpeg-7.1.1.tar.xz
  tar -xf /tmp/ffmpeg-7.1.1.tar.xz -C /tmp
fi

build_abi() {
  local abi="$1"
  local arch="$2"
  local cpu="$3"
  local target="$4"
  local extra_flags="$5"

  local prefix="$OUT_BASE/$abi"
  if [[ -f "$prefix/lib/libavformat.a" && -f "$prefix/lib/libavcodec.a" && -f "$prefix/lib/libavutil.a" && -f "$prefix/lib/libswscale.a" ]]; then
    echo "[$abi] already built at $prefix, skipping."
    return 0
  fi

  local build_dir="/tmp/ffmpeg-build-$abi"
  rm -rf "$build_dir"
  mkdir -p "$build_dir" "$prefix"

  local cc="$TOOLCHAIN/bin/${target}${API}-clang"
  local cxx="$TOOLCHAIN/bin/${target}${API}-clang++"
  local ar="$TOOLCHAIN/bin/llvm-ar"
  local ranlib="$TOOLCHAIN/bin/llvm-ranlib"
  local strip="$TOOLCHAIN/bin/llvm-strip"

  echo "[$abi] Configuring LGPL FFmpeg..."
  pushd "$build_dir" >/dev/null
  "$FFMPEG_SRC/configure" \
    --prefix="$prefix" \
    --target-os=android \
    --arch="$arch" \
    --cpu="$cpu" \
    --enable-cross-compile \
    --cc="$cc" \
    --cxx="$cxx" \
    --ar="$ar" \
    --ranlib="$ranlib" \
    --strip="$strip" \
    --sysroot="$TOOLCHAIN/sysroot" \
    --extra-cflags="-O2 -fPIC -DANDROID" \
    --extra-ldflags="-Wl,-z,max-page-size=16384" \
    --disable-gpl \
    --disable-nonfree \
    --enable-static \
    --disable-shared \
    --enable-pic \
    --disable-programs \
    --disable-doc \
    --disable-debug \
    --disable-network \
    --disable-avdevice \
    --disable-postproc \
    --disable-avfilter \
    --enable-avutil \
    --enable-avcodec \
    --enable-avformat \
    --enable-swscale \
    --enable-swresample \
    --enable-zlib \
    --enable-pthreads \
    --disable-everything \
    --enable-protocol=file \
    --enable-demuxer=mp3,mov,matroska,flac,ogg,image2,mjpeg,image_png_pipe,image_jpeg_pipe,image_webp_pipe,image_bmp_pipe \
    --enable-muxer=mp3,mp4,mov,ipod,matroska,flac,image2 \
    --enable-parser=h264,hevc,vp8,vp9,av1,mpeg4video,mpegaudio,aac,flac,opus,vorbis,mjpeg,png \
    --enable-bsf=h264_mp4toannexb,hevc_mp4toannexb,aac_adtstoasc,extract_extradata \
    --enable-decoder=h264,hevc,vp8,vp9,av1,mpeg4,mpeg2video,mjpeg,png,bmp,webp,gif,mp3,aac,flac,opus,vorbis,pcm_s16le \
    --enable-encoder=mjpeg,png \
    $extra_flags

  echo "[$abi] Building with -j$JOBS..."
  make -j"$JOBS"
  make install
  popd >/dev/null
  rm -rf "$build_dir"
  echo "[$abi] Done."
}

build_abi "arm64-v8a" "aarch64" "armv8-a" "aarch64-linux-android" ""
build_abi "armeabi-v7a" "arm" "armv7-a" "armv7a-linux-androideabi" "--disable-asm"
build_abi "x86" "x86" "i686" "i686-linux-android" "--disable-asm"
build_abi "x86_64" "x86_64" "x86-64" "x86_64-linux-android" "--disable-x86asm"
