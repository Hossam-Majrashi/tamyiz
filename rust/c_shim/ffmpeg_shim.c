#include "ffmpeg_shim.h"

#include <libavcodec/avcodec.h>
#include <libavformat/avformat.h>
#include <libavutil/dict.h>
#include <libavutil/imgutils.h>
#include <libavutil/mem.h>
#include <libswscale/swscale.h>

#include <ctype.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static char* dup_cstr(const char* s) {
    if (!s) return NULL;
    size_t len = strlen(s);
    char* out = (char*)malloc(len + 1);
    if (!out) return NULL;
    memcpy(out, s, len + 1);
    return out;
}

static char* dup_err(int errnum, const char* prefix) {
    char errbuf[256];
    av_strerror(errnum, errbuf, sizeof(errbuf));
    size_t plen = prefix ? strlen(prefix) : 0;
    size_t elen = strlen(errbuf);
    char* out = (char*)malloc(plen + elen + 4);
    if (!out) return NULL;
    if (prefix && plen > 0) {
        snprintf(out, plen + elen + 4, "%s: %s", prefix, errbuf);
    } else {
        memcpy(out, errbuf, elen + 1);
    }
    return out;
}

static int str_ends_with_ci(const char* str, const char* suffix) {
    if (!str || !suffix) return 0;
    size_t slen = strlen(str);
    size_t suflen = strlen(suffix);
    if (suflen > slen) return 0;
    const char* tail = str + (slen - suflen);
    for (size_t i = 0; i < suflen; i++) {
        if (tolower((unsigned char)tail[i]) != tolower((unsigned char)suffix[i])) {
            return 0;
        }
    }
    return 1;
}

static const char* detect_format_label(const char* path, const AVFormatContext* ctx) {
    if (str_ends_with_ci(path, ".mp3")) return "MP3";
    if (str_ends_with_ci(path, ".m4a")) return "M4A";
    if (str_ends_with_ci(path, ".flac")) return "FLAC";
    if (str_ends_with_ci(path, ".mp4")) return "MP4";
    if (str_ends_with_ci(path, ".mkv")) return "MKV";
    if (ctx && ctx->iformat && ctx->iformat->name) {
        if (strstr(ctx->iformat->name, "mp3")) return "MP3";
        if (strstr(ctx->iformat->name, "flac")) return "FLAC";
        if (strstr(ctx->iformat->name, "matroska")) return "MKV";
        if (strstr(ctx->iformat->name, "mp4") || strstr(ctx->iformat->name, "mov")) return "MP4";
    }
    return "MEDIA";
}

static int is_image_attachment_stream(const AVStream* st) {
    if (!st || !st->codecpar) return 0;
    if (st->codecpar->codec_type != AVMEDIA_TYPE_ATTACHMENT) return 0;
    const AVDictionaryEntry* mime = av_dict_get(st->metadata, "mimetype", NULL, 0);
    if (mime && mime->value && strncmp(mime->value, "image/", 6) == 0) {
        return 1;
    }
    const AVDictionaryEntry* fname = av_dict_get(st->metadata, "filename", NULL, 0);
    if (fname && fname->value) {
        if (str_ends_with_ci(fname->value, ".jpg") ||
            str_ends_with_ci(fname->value, ".jpeg") ||
            str_ends_with_ci(fname->value, ".png") ||
            str_ends_with_ci(fname->value, ".webp")) {
            return 1;
        }
    }
    return 0;
}

static const char* guess_image_mime(const uint8_t* data, int32_t size, enum AVCodecID codec_id) {
    if (data && size >= 8) {
        if (data[0] == 0xFF && data[1] == 0xD8 && data[2] == 0xFF) {
            return "image/jpeg";
        }
        if (data[0] == 0x89 && data[1] == 0x50 && data[2] == 0x4E && data[3] == 0x47) {
            return "image/png";
        }
        if (size >= 12 && memcmp(data, "RIFF", 4) == 0 && memcmp(data + 8, "WEBP", 4) == 0) {
            return "image/webp";
        }
    }
    if (codec_id == AV_CODEC_ID_PNG) return "image/png";
    if (codec_id == AV_CODEC_ID_WEBP) return "image/webp";
    return "image/jpeg";
}

static enum AVCodecID guess_image_codec_id(const uint8_t* data, int32_t size) {
    if (data && size >= 8) {
        if (data[0] == 0xFF && data[1] == 0xD8 && data[2] == 0xFF) {
            return AV_CODEC_ID_MJPEG;
        }
        if (data[0] == 0x89 && data[1] == 0x50 && data[2] == 0x4E && data[3] == 0x47) {
            return AV_CODEC_ID_PNG;
        }
        if (size >= 12 && memcmp(data, "RIFF", 4) == 0 && memcmp(data + 8, "WEBP", 4) == 0) {
            return AV_CODEC_ID_WEBP;
        }
        if (data[0] == 'B' && data[1] == 'M') {
            return AV_CODEC_ID_BMP;
        }
        if (memcmp(data, "GIF8", 4) == 0) {
            return AV_CODEC_ID_GIF;
        }
    }
    return AV_CODEC_ID_NONE;
}

static int decode_image_from_memory(
    const uint8_t* data,
    int32_t size,
    enum AVCodecID hint_codec,
    AVFrame** out_frame,
    enum AVCodecID* out_codec_id
) {
    if (!data || size <= 0) return AVERROR_INVALIDDATA;

    enum AVCodecID codec_id = guess_image_codec_id(data, size);
    if (codec_id == AV_CODEC_ID_NONE) codec_id = hint_codec;
    if (codec_id == AV_CODEC_ID_NONE) codec_id = AV_CODEC_ID_MJPEG;

    const AVCodec* dec = avcodec_find_decoder(codec_id);
    if (!dec) return AVERROR_DECODER_NOT_FOUND;

    AVCodecContext* dec_ctx = avcodec_alloc_context3(dec);
    if (!dec_ctx) return AVERROR(ENOMEM);

    int ret = avcodec_open2(dec_ctx, dec, NULL);
    if (ret < 0) {
        avcodec_free_context(&dec_ctx);
        return ret;
    }

    AVPacket* pkt = av_packet_alloc();
    AVFrame* frame = av_frame_alloc();
    if (!pkt || !frame) {
        av_packet_free(&pkt);
        av_frame_free(&frame);
        avcodec_free_context(&dec_ctx);
        return AVERROR(ENOMEM);
    }

    pkt->data = (uint8_t*)data;
    pkt->size = size;

    ret = avcodec_send_packet(dec_ctx, pkt);
    if (ret >= 0) {
        ret = avcodec_receive_frame(dec_ctx, frame);
    }
    if (ret < 0) {
        // Flush decoder for single-frame images if needed
        if (ret == AVERROR(EAGAIN)) {
            avcodec_send_packet(dec_ctx, NULL);
            ret = avcodec_receive_frame(dec_ctx, frame);
        }
    }

    av_packet_free(&pkt);
    avcodec_free_context(&dec_ctx);

    if (ret < 0) {
        av_frame_free(&frame);
        return ret;
    }

    if (out_codec_id) *out_codec_id = codec_id;
    *out_frame = frame;
    return 0;
}

static int encode_frame_to_jpeg(
    AVFrame* src_frame,
    int32_t max_width,
    uint8_t** out_data,
    int32_t* out_size,
    int32_t* out_w,
    int32_t* out_h
) {
    int src_w = src_frame->width;
    int src_h = src_frame->height;
    if (src_w <= 0 || src_h <= 0) return AVERROR_INVALIDDATA;

    int dst_w = src_w;
    int dst_h = src_h;
    if (max_width > 0 && src_w > max_width) {
        dst_w = max_width;
        dst_h = (int)((int64_t)src_h * max_width / src_w);
    }
    // Keep dimensions even for YUVJ420P
    if (dst_w > 2 && (dst_w % 2) != 0) dst_w--;
    if (dst_h > 2 && (dst_h % 2) != 0) dst_h--;
    if (dst_w < 2) dst_w = 2;
    if (dst_h < 2) dst_h = 2;

    const AVCodec* enc = avcodec_find_encoder(AV_CODEC_ID_MJPEG);
    if (!enc) return AVERROR_ENCODER_NOT_FOUND;

    AVCodecContext* enc_ctx = avcodec_alloc_context3(enc);
    if (!enc_ctx) return AVERROR(ENOMEM);

    enc_ctx->width = dst_w;
    enc_ctx->height = dst_h;
    enc_ctx->pix_fmt = AV_PIX_FMT_YUVJ420P;
    enc_ctx->time_base = (AVRational){1, 25};
    enc_ctx->flags |= AV_CODEC_FLAG_QSCALE;
    enc_ctx->global_quality = FF_QP2LAMBDA * 3;

    int ret = avcodec_open2(enc_ctx, enc, NULL);
    if (ret < 0) {
        avcodec_free_context(&enc_ctx);
        return ret;
    }

    AVFrame* yuv_frame = av_frame_alloc();
    if (!yuv_frame) {
        avcodec_free_context(&enc_ctx);
        return AVERROR(ENOMEM);
    }
    yuv_frame->format = AV_PIX_FMT_YUVJ420P;
    yuv_frame->width = dst_w;
    yuv_frame->height = dst_h;
    ret = av_frame_get_buffer(yuv_frame, 32);
    if (ret < 0) {
        av_frame_free(&yuv_frame);
        avcodec_free_context(&enc_ctx);
        return ret;
    }

    struct SwsContext* sws = sws_getContext(
        src_w, src_h, (enum AVPixelFormat)src_frame->format,
        dst_w, dst_h, AV_PIX_FMT_YUVJ420P,
        SWS_BICUBIC, NULL, NULL, NULL
    );
    if (!sws) {
        av_frame_free(&yuv_frame);
        avcodec_free_context(&enc_ctx);
        return AVERROR(EINVAL);
    }

    sws_scale(
        sws,
        (const uint8_t* const*)src_frame->data, src_frame->linesize,
        0, src_h,
        yuv_frame->data, yuv_frame->linesize
    );
    sws_freeContext(sws);

    yuv_frame->pts = 0;
    AVPacket* pkt = av_packet_alloc();
    if (!pkt) {
        av_frame_free(&yuv_frame);
        avcodec_free_context(&enc_ctx);
        return AVERROR(ENOMEM);
    }

    ret = avcodec_send_frame(enc_ctx, yuv_frame);
    if (ret >= 0) {
        ret = avcodec_receive_packet(enc_ctx, pkt);
    }
    if (ret >= 0) {
        *out_data = (uint8_t*)malloc((size_t)pkt->size);
        if (!*out_data) {
            ret = AVERROR(ENOMEM);
        } else {
            memcpy(*out_data, pkt->data, (size_t)pkt->size);
            *out_size = pkt->size;
            *out_w = dst_w;
            *out_h = dst_h;
        }
    }

    av_packet_free(&pkt);
    av_frame_free(&yuv_frame);
    avcodec_free_context(&enc_ctx);
    return ret;
}

static const char* read_tag(AVFormatContext* ctx, const char* key) {
    AVDictionaryEntry* entry = av_dict_get(ctx->metadata, key, NULL, 0);
    if (entry && entry->value && entry->value[0] != '\0') {
        return entry->value;
    }
    for (unsigned i = 0; i < ctx->nb_streams; i++) {
        entry = av_dict_get(ctx->streams[i]->metadata, key, NULL, 0);
        if (entry && entry->value && entry->value[0] != '\0') {
            return entry->value;
        }
    }
    return "";
}

TamyizProbeResult* tamyiz_probe_media(const char* path) {
    TamyizProbeResult* res = (TamyizProbeResult*)calloc(1, sizeof(TamyizProbeResult));
    if (!res) return NULL;

    AVFormatContext* ctx = NULL;
    int ret = avformat_open_input(&ctx, path, NULL, NULL);
    if (ret < 0) {
        res->error_msg = dup_err(ret, "Failed to open media file");
        return res;
    }

    ret = avformat_find_stream_info(ctx, NULL);
    if (ret < 0) {
        res->error_msg = dup_err(ret, "Failed to read stream info");
        avformat_close_input(&ctx);
        return res;
    }

    res->format_name = dup_cstr(detect_format_label(path, ctx));
    if (ctx->duration > 0) {
        res->duration_ms = (ctx->duration * 1000) / AV_TIME_BASE;
    }
    if (ctx->bit_rate > 0) {
        res->bitrate_kbps = ctx->bit_rate / 1000;
    }

    res->title = dup_cstr(read_tag(ctx, "title"));
    res->artist = dup_cstr(read_tag(ctx, "artist"));
    res->album = dup_cstr(read_tag(ctx, "album"));

    const uint8_t* found_cover = NULL;
    int32_t found_cover_size = 0;
    enum AVCodecID found_cover_codec = AV_CODEC_ID_NONE;

    for (unsigned i = 0; i < ctx->nb_streams; i++) {
        AVStream* st = ctx->streams[i];
        if ((st->disposition & AV_DISPOSITION_ATTACHED_PIC) && st->attached_pic.data && st->attached_pic.size > 0) {
            if (!found_cover) {
                found_cover = st->attached_pic.data;
                found_cover_size = st->attached_pic.size;
                found_cover_codec = st->codecpar ? st->codecpar->codec_id : AV_CODEC_ID_NONE;
                if (st->codecpar) {
                    res->cover_width = st->codecpar->width;
                    res->cover_height = st->codecpar->height;
                }
            }
            continue;
        }

        if (is_image_attachment_stream(st) && st->codecpar->extradata && st->codecpar->extradata_size > 0) {
            if (!found_cover) {
                found_cover = st->codecpar->extradata;
                found_cover_size = st->codecpar->extradata_size;
                found_cover_codec = st->codecpar->codec_id;
            }
            continue;
        }

        if (st->codecpar && st->codecpar->codec_type == AVMEDIA_TYPE_VIDEO &&
            !(st->disposition & AV_DISPOSITION_ATTACHED_PIC)) {
            res->is_video = 1;
            if (res->video_width == 0) {
                res->video_width = st->codecpar->width;
                res->video_height = st->codecpar->height;
            }
            if (res->bitrate_kbps == 0 && st->codecpar->bit_rate > 0) {
                res->bitrate_kbps = st->codecpar->bit_rate / 1000;
            }
        } else if (st->codecpar && st->codecpar->codec_type == AVMEDIA_TYPE_AUDIO) {
            if (res->bitrate_kbps == 0 && st->codecpar->bit_rate > 0) {
                res->bitrate_kbps = st->codecpar->bit_rate / 1000;
            }
        }
    }

    if (found_cover && found_cover_size > 0) {
        res->cover_data = (uint8_t*)malloc((size_t)found_cover_size);
        if (res->cover_data) {
            memcpy(res->cover_data, found_cover, (size_t)found_cover_size);
            res->cover_size = found_cover_size;
        }
        enum AVCodecID decoded_codec = found_cover_codec;
        AVFrame* cover_frame = NULL;
        if (decode_image_from_memory(found_cover, found_cover_size, found_cover_codec, &cover_frame, &decoded_codec) == 0 && cover_frame) {
            res->cover_width = cover_frame->width;
            res->cover_height = cover_frame->height;
            av_frame_free(&cover_frame);
        }
        res->cover_mime = dup_cstr(guess_image_mime(found_cover, found_cover_size, decoded_codec));
    }

    avformat_close_input(&ctx);
    return res;
}

void tamyiz_free_probe_result(TamyizProbeResult* res) {
    if (!res) return;
    free(res->format_name);
    free(res->title);
    free(res->artist);
    free(res->album);
    free(res->cover_data);
    free(res->cover_mime);
    free(res->error_msg);
    free(res);
}

TamyizImageResult* tamyiz_capture_video_frame(
    const char* path,
    int64_t timestamp_ms,
    int32_t max_width,
    const volatile int32_t* cancel_flag
) {
    TamyizImageResult* res = (TamyizImageResult*)calloc(1, sizeof(TamyizImageResult));
    if (!res) return NULL;

    AVFormatContext* ctx = NULL;
    int ret = avformat_open_input(&ctx, path, NULL, NULL);
    if (ret < 0) {
        res->error_msg = dup_err(ret, "Failed to open video");
        return res;
    }

    ret = avformat_find_stream_info(ctx, NULL);
    if (ret < 0) {
        res->error_msg = dup_err(ret, "Failed to read video streams");
        avformat_close_input(&ctx);
        return res;
    }

    int video_idx = -1;
    for (unsigned i = 0; i < ctx->nb_streams; i++) {
        AVStream* st = ctx->streams[i];
        if (st->codecpar && st->codecpar->codec_type == AVMEDIA_TYPE_VIDEO &&
            !(st->disposition & AV_DISPOSITION_ATTACHED_PIC)) {
            video_idx = (int)i;
            break;
        }
    }

    if (video_idx < 0) {
        res->error_msg = dup_cstr("No video stream found");
        avformat_close_input(&ctx);
        return res;
    }

    AVStream* vst = ctx->streams[video_idx];
    const AVCodec* dec = avcodec_find_decoder(vst->codecpar->codec_id);
    if (!dec) {
        res->error_msg = dup_cstr("Unsupported video codec");
        avformat_close_input(&ctx);
        return res;
    }

    AVCodecContext* dec_ctx = avcodec_alloc_context3(dec);
    if (!dec_ctx) {
        res->error_msg = dup_cstr("Out of memory");
        avformat_close_input(&ctx);
        return res;
    }

    ret = avcodec_parameters_to_context(dec_ctx, vst->codecpar);
    if (ret >= 0) {
        dec_ctx->thread_count = 0;
        ret = avcodec_open2(dec_ctx, dec, NULL);
    }
    if (ret < 0) {
        res->error_msg = dup_err(ret, "Failed to initialize video decoder");
        avcodec_free_context(&dec_ctx);
        avformat_close_input(&ctx);
        return res;
    }

    if (timestamp_ms > 0) {
        int64_t seek_ts = av_rescale_q(timestamp_ms, (AVRational){1, 1000}, vst->time_base);
        av_seek_frame(ctx, video_idx, seek_ts, AVSEEK_FLAG_BACKWARD);
        avcodec_flush_buffers(dec_ctx);
    }

    AVPacket* pkt = av_packet_alloc();
    AVFrame* frame = av_frame_alloc();
    AVFrame* best_frame = av_frame_alloc();
    if (!pkt || !frame || !best_frame) {
        av_packet_free(&pkt);
        av_frame_free(&frame);
        av_frame_free(&best_frame);
        avcodec_free_context(&dec_ctx);
        avformat_close_input(&ctx);
        res->error_msg = dup_cstr("Out of memory");
        return res;
    }

    int has_best = 0;
    int64_t target_pts = av_rescale_q(timestamp_ms, (AVRational){1, 1000}, vst->time_base);
    int decoded_count = 0;

    while (av_read_frame(ctx, pkt) >= 0) {
        if (cancel_flag && *cancel_flag) {
            av_packet_unref(pkt);
            res->error_msg = dup_cstr("CANCELLED");
            break;
        }

        if (pkt->stream_index != video_idx) {
            av_packet_unref(pkt);
            continue;
        }

        ret = avcodec_send_packet(dec_ctx, pkt);
        av_packet_unref(pkt);
        if (ret < 0) continue;

        while (avcodec_receive_frame(dec_ctx, frame) >= 0) {
            av_frame_unref(best_frame);
            av_frame_ref(best_frame, frame);
            has_best = 1;
            decoded_count++;

            int64_t fpts = frame->best_effort_timestamp;
            if (fpts == AV_NOPTS_VALUE) fpts = frame->pts;
            if (timestamp_ms <= 0 || (fpts != AV_NOPTS_VALUE && fpts >= target_pts) || decoded_count >= 120) {
                goto done_decode;
            }
            av_frame_unref(frame);
        }
    }

    // Flush decoder if needed
    if (!has_best && !(cancel_flag && *cancel_flag)) {
        avcodec_send_packet(dec_ctx, NULL);
        if (avcodec_receive_frame(dec_ctx, frame) >= 0) {
            av_frame_ref(best_frame, frame);
            has_best = 1;
        }
    }

done_decode:
    if (!res->error_msg) {
        if (!has_best) {
            res->error_msg = dup_cstr("Could not decode frame at timestamp");
        } else {
            ret = encode_frame_to_jpeg(
                best_frame,
                max_width,
                &res->data,
                &res->size,
                &res->width,
                &res->height
            );
            if (ret < 0) {
                res->error_msg = dup_err(ret, "Failed to encode frame");
            } else {
                res->mime = dup_cstr("image/jpeg");
            }
        }
    }

    av_packet_free(&pkt);
    av_frame_free(&frame);
    av_frame_free(&best_frame);
    avcodec_free_context(&dec_ctx);
    avformat_close_input(&ctx);
    return res;
}

TamyizImageResult* tamyiz_normalize_image_bytes(
    const uint8_t* input_data,
    int32_t input_size
) {
    TamyizImageResult* res = (TamyizImageResult*)calloc(1, sizeof(TamyizImageResult));
    if (!res) return NULL;

    enum AVCodecID codec_id = AV_CODEC_ID_NONE;
    AVFrame* frame = NULL;
    int ret = decode_image_from_memory(input_data, input_size, AV_CODEC_ID_NONE, &frame, &codec_id);
    if (ret < 0 || !frame) {
        res->error_msg = dup_err(ret < 0 ? ret : AVERROR_INVALIDDATA, "Invalid cover image");
        return res;
    }

    if (codec_id == AV_CODEC_ID_MJPEG || codec_id == AV_CODEC_ID_PNG) {
        res->data = (uint8_t*)malloc((size_t)input_size);
        if (!res->data) {
            res->error_msg = dup_cstr("Out of memory");
        } else {
            memcpy(res->data, input_data, (size_t)input_size);
            res->size = input_size;
            res->width = frame->width;
            res->height = frame->height;
            res->mime = dup_cstr(codec_id == AV_CODEC_ID_PNG ? "image/png" : "image/jpeg");
        }
    } else {
        ret = encode_frame_to_jpeg(frame, 0, &res->data, &res->size, &res->width, &res->height);
        if (ret < 0) {
            res->error_msg = dup_err(ret, "Failed to convert cover image");
        } else {
            res->mime = dup_cstr("image/jpeg");
        }
    }

    av_frame_free(&frame);
    return res;
}

void tamyiz_free_image_result(TamyizImageResult* res) {
    if (!res) return;
    free(res->data);
    free(res->mime);
    free(res->error_msg);
    free(res);
}

static void set_or_clear_tag(AVDictionary** dict, const char* key, const char* val) {
    if (val && val[0] != '\0') {
        av_dict_set(dict, key, val, 0);
    } else {
        av_dict_set(dict, key, NULL, 0);
    }
}

int32_t tamyiz_save_cover_and_metadata(
    const char* input_path,
    const char* output_path,
    const char* title,
    const char* artist,
    const char* album,
    int32_t cover_action,
    const uint8_t* cover_data,
    int32_t cover_size,
    const char* cover_mime,
    const volatile int32_t* cancel_flag,
    TamyizProgressCb progress_cb,
    void* userdata,
    char** error_out
) {
    AVFormatContext* in_ctx = NULL;
    AVFormatContext* out_ctx = NULL;
    int* stream_map = NULL;
    uint8_t* norm_cover_data = NULL;
    int32_t norm_cover_size = 0;
    int32_t norm_cover_w = 0;
    int32_t norm_cover_h = 0;
    enum AVCodecID norm_cover_codec = AV_CODEC_ID_MJPEG;
    int32_t result = -1;

    int ret = avformat_open_input(&in_ctx, input_path, NULL, NULL);
    if (ret < 0) {
        if (error_out) *error_out = dup_err(ret, "Failed to open input file");
        goto cleanup;
    }

    ret = avformat_find_stream_info(in_ctx, NULL);
    if (ret < 0) {
        if (error_out) *error_out = dup_err(ret, "Failed to inspect input streams");
        goto cleanup;
    }

    ret = avformat_alloc_output_context2(&out_ctx, NULL, NULL, output_path);
    if (ret < 0 || !out_ctx) {
        if (error_out) *error_out = dup_err(ret < 0 ? ret : AVERROR_MUXER_NOT_FOUND, "Unsupported output container");
        goto cleanup;
    }

    int is_matroska = (out_ctx->oformat && out_ctx->oformat->name &&
        strstr(out_ctx->oformat->name, "matroska") != NULL);
    int is_mp3 = (out_ctx->oformat && out_ctx->oformat->name &&
        strcmp(out_ctx->oformat->name, "mp3") == 0);

    // Prepare replacement cover if requested
    if (cover_action == 2) {
        if (!cover_data || cover_size <= 0) {
            if (error_out) *error_out = dup_cstr("Missing replacement cover bytes");
            goto cleanup;
        }
        enum AVCodecID decoded_codec = AV_CODEC_ID_NONE;
        AVFrame* frame = NULL;
        ret = decode_image_from_memory(cover_data, cover_size, AV_CODEC_ID_NONE, &frame, &decoded_codec);
        if (ret < 0 || !frame) {
            if (error_out) *error_out = dup_err(ret < 0 ? ret : AVERROR_INVALIDDATA, "Invalid cover image");
            goto cleanup;
        }
        if (decoded_codec == AV_CODEC_ID_PNG) {
            norm_cover_data = (uint8_t*)malloc((size_t)cover_size);
            if (!norm_cover_data) {
                av_frame_free(&frame);
                if (error_out) *error_out = dup_cstr("Out of memory");
                goto cleanup;
            }
            memcpy(norm_cover_data, cover_data, (size_t)cover_size);
            norm_cover_size = cover_size;
            norm_cover_w = frame->width;
            norm_cover_h = frame->height;
            norm_cover_codec = AV_CODEC_ID_PNG;
        } else if (decoded_codec == AV_CODEC_ID_MJPEG) {
            norm_cover_data = (uint8_t*)malloc((size_t)cover_size);
            if (!norm_cover_data) {
                av_frame_free(&frame);
                if (error_out) *error_out = dup_cstr("Out of memory");
                goto cleanup;
            }
            memcpy(norm_cover_data, cover_data, (size_t)cover_size);
            norm_cover_size = cover_size;
            norm_cover_w = frame->width;
            norm_cover_h = frame->height;
            norm_cover_codec = AV_CODEC_ID_MJPEG;
        } else {
            ret = encode_frame_to_jpeg(frame, 0, &norm_cover_data, &norm_cover_size, &norm_cover_w, &norm_cover_h);
            if (ret < 0) {
                av_frame_free(&frame);
                if (error_out) *error_out = dup_err(ret, "Failed to encode cover image");
                goto cleanup;
            }
            norm_cover_codec = AV_CODEC_ID_MJPEG;
        }
        av_frame_free(&frame);
    }

    stream_map = (int*)malloc(sizeof(int) * in_ctx->nb_streams);
    if (!stream_map) {
        if (error_out) *error_out = dup_cstr("Out of memory");
        goto cleanup;
    }

    int kept_attached_pic_in_idx = -1;
    int kept_attached_pic_out_idx = -1;

    for (unsigned i = 0; i < in_ctx->nb_streams; i++) {
        AVStream* in_st = in_ctx->streams[i];
        int is_pic = (in_st->disposition & AV_DISPOSITION_ATTACHED_PIC) != 0;
        int is_att = is_image_attachment_stream(in_st);

        if ((is_pic || is_att) && cover_action != 0) {
            stream_map[i] = -1;
            continue;
        }

        // Convert MKV attachment <-> attached_pic cleanly if needed, or preserve
        if (is_pic && is_matroska) {
            AVStream* out_st = avformat_new_stream(out_ctx, NULL);
            if (!out_st) {
                if (error_out) *error_out = dup_cstr("Failed to allocate attachment stream");
                goto cleanup;
            }
            out_st->codecpar->codec_type = AVMEDIA_TYPE_ATTACHMENT;
            out_st->codecpar->codec_id = in_st->codecpar->codec_id;
            if (in_st->attached_pic.data && in_st->attached_pic.size > 0) {
                out_st->codecpar->extradata = (uint8_t*)av_mallocz(
                    (size_t)in_st->attached_pic.size + AV_INPUT_BUFFER_PADDING_SIZE
                );
                if (!out_st->codecpar->extradata) {
                    if (error_out) *error_out = dup_cstr("Out of memory");
                    goto cleanup;
                }
                memcpy(out_st->codecpar->extradata, in_st->attached_pic.data, (size_t)in_st->attached_pic.size);
                out_st->codecpar->extradata_size = in_st->attached_pic.size;
            }
            const char* mime = in_st->codecpar->codec_id == AV_CODEC_ID_PNG ? "image/png" : "image/jpeg";
            const char* fname = in_st->codecpar->codec_id == AV_CODEC_ID_PNG ? "cover.png" : "cover.jpg";
            av_dict_set(&out_st->metadata, "mimetype", mime, 0);
            av_dict_set(&out_st->metadata, "filename", fname, 0);
            stream_map[i] = -1;
            continue;
        }

        AVStream* out_st = avformat_new_stream(out_ctx, NULL);
        if (!out_st) {
            if (error_out) *error_out = dup_cstr("Failed to allocate output stream");
            goto cleanup;
        }

        ret = avcodec_parameters_copy(out_st->codecpar, in_st->codecpar);
        if (ret < 0) {
            if (error_out) *error_out = dup_err(ret, "Failed to copy stream parameters");
            goto cleanup;
        }

        if (out_ctx->oformat && out_ctx->oformat->codec_tag) {
            if (av_codec_get_id(out_ctx->oformat->codec_tag, out_st->codecpar->codec_tag) != out_st->codecpar->codec_id) {
                out_st->codecpar->codec_tag = 0;
            }
        } else {
            out_st->codecpar->codec_tag = 0;
        }

        out_st->time_base = in_st->time_base;
        out_st->disposition = in_st->disposition;
        av_dict_copy(&out_st->metadata, in_st->metadata, 0);
        // Remove stale title/artist/album overrides on stream metadata
        av_dict_set(&out_st->metadata, "title", NULL, 0);
        av_dict_set(&out_st->metadata, "artist", NULL, 0);
        av_dict_set(&out_st->metadata, "album", NULL, 0);

        if (is_pic) {
            kept_attached_pic_in_idx = (int)i;
            kept_attached_pic_out_idx = out_st->index;
            stream_map[i] = -1; // We will write attached_pic explicitly
        } else if (is_att) {
            stream_map[i] = -1; // Attachment stream carries extradata directly
        } else {
            stream_map[i] = out_st->index;
        }
    }

    int new_cover_out_idx = -1;
    if (cover_action == 2) {
        AVStream* cover_st = avformat_new_stream(out_ctx, NULL);
        if (!cover_st) {
            if (error_out) *error_out = dup_cstr("Failed to allocate cover stream");
            goto cleanup;
        }
        if (is_matroska) {
            cover_st->codecpar->codec_type = AVMEDIA_TYPE_ATTACHMENT;
            cover_st->codecpar->codec_id = norm_cover_codec;
            cover_st->codecpar->extradata = (uint8_t*)av_mallocz(
                (size_t)norm_cover_size + AV_INPUT_BUFFER_PADDING_SIZE
            );
            if (!cover_st->codecpar->extradata) {
                if (error_out) *error_out = dup_cstr("Out of memory");
                goto cleanup;
            }
            memcpy(cover_st->codecpar->extradata, norm_cover_data, (size_t)norm_cover_size);
            cover_st->codecpar->extradata_size = norm_cover_size;
            const char* mime = norm_cover_codec == AV_CODEC_ID_PNG ? "image/png" : "image/jpeg";
            const char* fname = norm_cover_codec == AV_CODEC_ID_PNG ? "cover.png" : "cover.jpg";
            if (cover_mime && cover_mime[0] != '\0' && norm_cover_codec == AV_CODEC_ID_PNG) {
                mime = cover_mime;
            }
            av_dict_set(&cover_st->metadata, "mimetype", mime, 0);
            av_dict_set(&cover_st->metadata, "filename", fname, 0);
        } else {
            cover_st->disposition |= AV_DISPOSITION_ATTACHED_PIC;
            cover_st->time_base = (AVRational){1, 90000};
            cover_st->codecpar->codec_type = AVMEDIA_TYPE_VIDEO;
            cover_st->codecpar->codec_id = norm_cover_codec;
            cover_st->codecpar->width = norm_cover_w;
            cover_st->codecpar->height = norm_cover_h;
            cover_st->codecpar->format = norm_cover_codec == AV_CODEC_ID_PNG
                ? AV_PIX_FMT_RGBA
                : AV_PIX_FMT_YUVJ420P;
            new_cover_out_idx = cover_st->index;
        }
    }

    av_dict_copy(&out_ctx->metadata, in_ctx->metadata, 0);
    set_or_clear_tag(&out_ctx->metadata, "title", title);
    set_or_clear_tag(&out_ctx->metadata, "artist", artist);
    set_or_clear_tag(&out_ctx->metadata, "album", album);

    if (!(out_ctx->oformat->flags & AVFMT_NOFILE)) {
        ret = avio_open(&out_ctx->pb, output_path, AVIO_FLAG_WRITE);
        if (ret < 0) {
            if (error_out) *error_out = dup_err(ret, "Failed to open output file");
            goto cleanup;
        }
    }

    AVDictionary* mux_opts = NULL;
    if (is_mp3) {
        av_dict_set(&mux_opts, "id3v2_version", "3", 0);
    }

    ret = avformat_write_header(out_ctx, &mux_opts);
    av_dict_free(&mux_opts);
    if (ret < 0) {
        if (error_out) *error_out = dup_err(ret, "Failed to write container header");
        goto cleanup;
    }

    // Write attached picture packet right after header
    if (cover_action == 0 && kept_attached_pic_in_idx >= 0 && kept_attached_pic_out_idx >= 0) {
        AVStream* pic_in = in_ctx->streams[kept_attached_pic_in_idx];
        if (pic_in->attached_pic.data && pic_in->attached_pic.size > 0) {
            AVPacket* cpkt = av_packet_alloc();
            if (!cpkt) {
                if (error_out) *error_out = dup_cstr("Out of memory");
                goto cleanup;
            }
            ret = av_new_packet(cpkt, pic_in->attached_pic.size);
            if (ret >= 0) {
                memcpy(cpkt->data, pic_in->attached_pic.data, (size_t)pic_in->attached_pic.size);
                cpkt->stream_index = kept_attached_pic_out_idx;
                cpkt->pts = 0;
                cpkt->dts = 0;
                cpkt->flags |= AV_PKT_FLAG_KEY;
                ret = av_interleaved_write_frame(out_ctx, cpkt);
            }
            av_packet_free(&cpkt);
            if (ret < 0) {
                if (error_out) *error_out = dup_err(ret, "Failed to copy cover packet");
                goto cleanup;
            }
        }
    } else if (cover_action == 2 && new_cover_out_idx >= 0) {
        AVPacket* cpkt = av_packet_alloc();
        if (!cpkt) {
            if (error_out) *error_out = dup_cstr("Out of memory");
            goto cleanup;
        }
        ret = av_new_packet(cpkt, norm_cover_size);
        if (ret >= 0) {
            memcpy(cpkt->data, norm_cover_data, (size_t)norm_cover_size);
            cpkt->stream_index = new_cover_out_idx;
            cpkt->pts = 0;
            cpkt->dts = 0;
            cpkt->flags |= AV_PKT_FLAG_KEY;
            ret = av_interleaved_write_frame(out_ctx, cpkt);
        }
        av_packet_free(&cpkt);
        if (ret < 0) {
            if (error_out) *error_out = dup_err(ret, "Failed to write cover packet");
            goto cleanup;
        }
    }

    AVPacket* pkt = av_packet_alloc();
    if (!pkt) {
        if (error_out) *error_out = dup_cstr("Out of memory");
        goto cleanup;
    }

    int64_t packet_counter = 0;
    double last_reported = -1.0;

    while (av_read_frame(in_ctx, pkt) >= 0) {
        if (cancel_flag && *cancel_flag) {
            av_packet_unref(pkt);
            av_packet_free(&pkt);
            if (error_out) *error_out = dup_cstr("CANCELLED");
            goto cleanup;
        }

        int in_idx = pkt->stream_index;
        if (in_idx < 0 || (unsigned)in_idx >= in_ctx->nb_streams || stream_map[in_idx] < 0) {
            av_packet_unref(pkt);
            continue;
        }

        AVStream* in_st = in_ctx->streams[in_idx];
        AVStream* out_st = out_ctx->streams[stream_map[in_idx]];

        if (progress_cb && in_ctx->duration > 0 && (packet_counter % 64 == 0)) {
            int64_t pts_val = pkt->pts != AV_NOPTS_VALUE ? pkt->pts : pkt->dts;
            if (pts_val != AV_NOPTS_VALUE) {
                int64_t us = av_rescale_q(pts_val, in_st->time_base, AV_TIME_BASE_Q);
                double frac = (double)us / (double)in_ctx->duration;
                if (frac < 0.0) frac = 0.0;
                if (frac > 0.99) frac = 0.99;
                if (frac - last_reported >= 0.02) {
                    last_reported = frac;
                    progress_cb(frac, userdata);
                }
            }
        }
        packet_counter++;

        pkt->stream_index = out_st->index;
        av_packet_rescale_ts(pkt, in_st->time_base, out_st->time_base);
        pkt->pos = -1;

        ret = av_interleaved_write_frame(out_ctx, pkt);
        av_packet_unref(pkt);
        if (ret < 0) {
            av_packet_free(&pkt);
            if (error_out) *error_out = dup_err(ret, "Failed while writing media stream");
            goto cleanup;
        }
    }
    av_packet_free(&pkt);

    ret = av_write_trailer(out_ctx);
    if (ret < 0) {
        if (error_out) *error_out = dup_err(ret, "Failed to finalize output file");
        goto cleanup;
    }

    if (progress_cb) {
        progress_cb(1.0, userdata);
    }
    result = 0;

cleanup:
    free(norm_cover_data);
    free(stream_map);
    if (out_ctx) {
        if (!(out_ctx->oformat->flags & AVFMT_NOFILE) && out_ctx->pb) {
            avio_closep(&out_ctx->pb);
        }
        avformat_free_context(out_ctx);
    }
    if (in_ctx) {
        avformat_close_input(&in_ctx);
    }
    return result;
}

void tamyiz_free_cstr(char* s) {
    free(s);
}

static int encode_frame_to_png(
    AVFrame* src_frame,
    uint8_t** out_data,
    int32_t* out_size
) {
    int src_w = src_frame->width;
    int src_h = src_frame->height;
    if (src_w <= 0 || src_h <= 0) return AVERROR_INVALIDDATA;

    const AVCodec* enc = avcodec_find_encoder(AV_CODEC_ID_PNG);
    if (!enc) return AVERROR_ENCODER_NOT_FOUND;

    AVCodecContext* enc_ctx = avcodec_alloc_context3(enc);
    if (!enc_ctx) return AVERROR(ENOMEM);

    enc_ctx->width = src_w;
    enc_ctx->height = src_h;
    enc_ctx->pix_fmt = AV_PIX_FMT_RGB24;
    enc_ctx->time_base = (AVRational){1, 25};

    int ret = avcodec_open2(enc_ctx, enc, NULL);
    if (ret < 0) {
        avcodec_free_context(&enc_ctx);
        return ret;
    }

    AVFrame* rgb_frame = av_frame_alloc();
    if (!rgb_frame) {
        avcodec_free_context(&enc_ctx);
        return AVERROR(ENOMEM);
    }
    rgb_frame->format = AV_PIX_FMT_RGB24;
    rgb_frame->width = src_w;
    rgb_frame->height = src_h;
    ret = av_frame_get_buffer(rgb_frame, 32);
    if (ret < 0) {
        av_frame_free(&rgb_frame);
        avcodec_free_context(&enc_ctx);
        return ret;
    }

    struct SwsContext* sws = sws_getContext(
        src_w, src_h, (enum AVPixelFormat)src_frame->format,
        src_w, src_h, AV_PIX_FMT_RGB24,
        SWS_BICUBIC, NULL, NULL, NULL
    );
    if (!sws) {
        av_frame_free(&rgb_frame);
        avcodec_free_context(&enc_ctx);
        return AVERROR(EINVAL);
    }
    sws_scale(
        sws,
        (const uint8_t* const*)src_frame->data, src_frame->linesize,
        0, src_h,
        rgb_frame->data, rgb_frame->linesize
    );
    sws_freeContext(sws);

    rgb_frame->pts = 0;
    AVPacket* pkt = av_packet_alloc();
    if (!pkt) {
        av_frame_free(&rgb_frame);
        avcodec_free_context(&enc_ctx);
        return AVERROR(ENOMEM);
    }

    ret = avcodec_send_frame(enc_ctx, rgb_frame);
    if (ret >= 0) {
        ret = avcodec_receive_packet(enc_ctx, pkt);
    }
    if (ret >= 0) {
        *out_data = (uint8_t*)malloc((size_t)pkt->size);
        if (!*out_data) {
            ret = AVERROR(ENOMEM);
        } else {
            memcpy(*out_data, pkt->data, (size_t)pkt->size);
            *out_size = pkt->size;
        }
    }

    av_packet_free(&pkt);
    av_frame_free(&rgb_frame);
    avcodec_free_context(&enc_ctx);
    return ret;
}

TamyizFrameBatchResult* tamyiz_extract_video_frames(
    const char* path,
    const int64_t* timestamps_ms,
    int32_t count,
    int32_t max_width,
    const volatile int32_t* cancel_flag,
    TamyizProgressCb progress_cb,
    void* userdata
) {
    TamyizFrameBatchResult* batch = (TamyizFrameBatchResult*)calloc(1, sizeof(TamyizFrameBatchResult));
    if (!batch) return NULL;
    if (!timestamps_ms || count <= 0) {
        batch->error_msg = dup_cstr("Invalid frame timestamps");
        return batch;
    }

    AVFormatContext* ctx = NULL;
    int ret = avformat_open_input(&ctx, path, NULL, NULL);
    if (ret < 0) {
        batch->error_msg = dup_err(ret, "Failed to open video");
        return batch;
    }

    ret = avformat_find_stream_info(ctx, NULL);
    if (ret < 0) {
        batch->error_msg = dup_err(ret, "Failed to read video streams");
        avformat_close_input(&ctx);
        return batch;
    }

    int video_idx = -1;
    for (unsigned i = 0; i < ctx->nb_streams; i++) {
        AVStream* st = ctx->streams[i];
        if (st->codecpar && st->codecpar->codec_type == AVMEDIA_TYPE_VIDEO &&
            !(st->disposition & AV_DISPOSITION_ATTACHED_PIC)) {
            video_idx = (int)i;
            break;
        }
    }
    if (video_idx < 0) {
        batch->error_msg = dup_cstr("No video stream found");
        avformat_close_input(&ctx);
        return batch;
    }

    AVStream* vst = ctx->streams[video_idx];
    batch->video_width = vst->codecpar->width;
    batch->video_height = vst->codecpar->height;
    if (ctx->duration > 0) {
        batch->duration_ms = (ctx->duration * 1000) / AV_TIME_BASE;
    } else if (vst->duration > 0) {
        batch->duration_ms = av_rescale_q(vst->duration, vst->time_base, (AVRational){1, 1000});
    }

    const AVCodec* dec = avcodec_find_decoder(vst->codecpar->codec_id);
    if (!dec) {
        batch->error_msg = dup_cstr("Unsupported video codec");
        avformat_close_input(&ctx);
        return batch;
    }

    AVCodecContext* dec_ctx = avcodec_alloc_context3(dec);
    if (!dec_ctx) {
        batch->error_msg = dup_cstr("Out of memory");
        avformat_close_input(&ctx);
        return batch;
    }
    ret = avcodec_parameters_to_context(dec_ctx, vst->codecpar);
    if (ret >= 0) {
        dec_ctx->thread_count = 0;
        ret = avcodec_open2(dec_ctx, dec, NULL);
    }
    if (ret < 0) {
        batch->error_msg = dup_err(ret, "Failed to initialize video decoder");
        avcodec_free_context(&dec_ctx);
        avformat_close_input(&ctx);
        return batch;
    }

    batch->items = (TamyizImageResult*)calloc((size_t)count, sizeof(TamyizImageResult));
    if (!batch->items) {
        batch->error_msg = dup_cstr("Out of memory");
        avcodec_free_context(&dec_ctx);
        avformat_close_input(&ctx);
        return batch;
    }
    batch->count = count;

    AVPacket* pkt = av_packet_alloc();
    AVFrame* frame = av_frame_alloc();
    AVFrame* best_frame = av_frame_alloc();
    if (!pkt || !frame || !best_frame) {
        batch->error_msg = dup_cstr("Out of memory");
        av_packet_free(&pkt);
        av_frame_free(&frame);
        av_frame_free(&best_frame);
        avcodec_free_context(&dec_ctx);
        avformat_close_input(&ctx);
        return batch;
    }

    for (int32_t i = 0; i < count; i++) {
        if (cancel_flag && *cancel_flag) {
            batch->error_msg = dup_cstr("CANCELLED");
            break;
        }

        int64_t ts_ms = timestamps_ms[i];
        int64_t target_pts = av_rescale_q(ts_ms, (AVRational){1, 1000}, vst->time_base);
        av_seek_frame(ctx, video_idx, target_pts, AVSEEK_FLAG_BACKWARD);
        avcodec_flush_buffers(dec_ctx);

        int has_best = 0;
        int decoded_count = 0;
        av_frame_unref(best_frame);

        while (av_read_frame(ctx, pkt) >= 0) {
            if (cancel_flag && *cancel_flag) {
                av_packet_unref(pkt);
                batch->error_msg = dup_cstr("CANCELLED");
                break;
            }
            if (pkt->stream_index != video_idx) {
                av_packet_unref(pkt);
                continue;
            }
            ret = avcodec_send_packet(dec_ctx, pkt);
            av_packet_unref(pkt);
            if (ret < 0) continue;

            while (avcodec_receive_frame(dec_ctx, frame) >= 0) {
                av_frame_unref(best_frame);
                av_frame_ref(best_frame, frame);
                has_best = 1;
                decoded_count++;

                int64_t fpts = frame->best_effort_timestamp;
                if (fpts == AV_NOPTS_VALUE) fpts = frame->pts;
                av_frame_unref(frame);

                if (ts_ms <= 0 || (fpts != AV_NOPTS_VALUE && fpts >= target_pts) || decoded_count >= 120) {
                    goto frame_done;
                }
            }
        }

        if (!has_best && !(cancel_flag && *cancel_flag)) {
            avcodec_send_packet(dec_ctx, NULL);
            if (avcodec_receive_frame(dec_ctx, frame) >= 0) {
                av_frame_ref(best_frame, frame);
                has_best = 1;
                av_frame_unref(frame);
            }
        }

    frame_done:
        if (batch->error_msg) break;
        if (!has_best) {
            batch->error_msg = dup_cstr("Could not decode video frame");
            break;
        }

        TamyizImageResult* item = &batch->items[i];
        ret = encode_frame_to_jpeg(
            best_frame,
            max_width,
            &item->data,
            &item->size,
            &item->width,
            &item->height
        );
        if (ret < 0) {
            batch->error_msg = dup_err(ret, "Failed to encode frame");
            break;
        }
        item->mime = dup_cstr("image/jpeg");

        if (progress_cb) {
            progress_cb((double)(i + 1) / (double)count, userdata);
        }
    }

    av_packet_free(&pkt);
    av_frame_free(&frame);
    av_frame_free(&best_frame);
    avcodec_free_context(&dec_ctx);
    avformat_close_input(&ctx);
    return batch;
}

void tamyiz_free_frame_batch(TamyizFrameBatchResult* batch) {
    if (!batch) return;
    if (batch->items) {
        for (int32_t i = 0; i < batch->count; i++) {
            free(batch->items[i].data);
            free(batch->items[i].mime);
            free(batch->items[i].error_msg);
        }
        free(batch->items);
    }
    free(batch->error_msg);
    free(batch);
}

TamyizImageResult* tamyiz_decode_image_to_rgb24(
    const uint8_t* input_data,
    int32_t input_size
) {
    TamyizImageResult* res = (TamyizImageResult*)calloc(1, sizeof(TamyizImageResult));
    if (!res) return NULL;

    enum AVCodecID codec_id = AV_CODEC_ID_NONE;
    AVFrame* frame = NULL;
    int ret = decode_image_from_memory(input_data, input_size, AV_CODEC_ID_NONE, &frame, &codec_id);
    if (ret < 0 || !frame) {
        res->error_msg = dup_err(ret < 0 ? ret : AVERROR_INVALIDDATA, "Failed to decode image");
        return res;
    }

    int w = frame->width;
    int h = frame->height;
    int32_t total_bytes = w * h * 3;
    uint8_t* rgb = (uint8_t*)malloc((size_t)total_bytes);
    if (!rgb) {
        av_frame_free(&frame);
        res->error_msg = dup_cstr("Out of memory");
        return res;
    }

    struct SwsContext* sws = sws_getContext(
        w, h, (enum AVPixelFormat)frame->format,
        w, h, AV_PIX_FMT_RGB24,
        SWS_BICUBIC, NULL, NULL, NULL
    );
    if (!sws) {
        free(rgb);
        av_frame_free(&frame);
        res->error_msg = dup_cstr("Failed to convert pixel format");
        return res;
    }

    uint8_t* dst_data[4] = { rgb, NULL, NULL, NULL };
    int dst_linesize[4] = { w * 3, 0, 0, 0 };
    sws_scale(
        sws,
        (const uint8_t* const*)frame->data, frame->linesize,
        0, h,
        dst_data, dst_linesize
    );
    sws_freeContext(sws);
    av_frame_free(&frame);

    res->data = rgb;
    res->size = total_bytes;
    res->width = w;
    res->height = h;
    res->mime = dup_cstr("image/rgb24");
    return res;
}

TamyizImageResult* tamyiz_encode_rgb24_image(
    const uint8_t* rgb_data,
    int32_t width,
    int32_t height,
    int32_t is_png
) {
    TamyizImageResult* res = (TamyizImageResult*)calloc(1, sizeof(TamyizImageResult));
    if (!res) return NULL;
    if (!rgb_data || width <= 0 || height <= 0) {
        res->error_msg = dup_cstr("Invalid RGB24 buffer");
        return res;
    }

    AVFrame* frame = av_frame_alloc();
    if (!frame) {
        res->error_msg = dup_cstr("Out of memory");
        return res;
    }
    frame->format = AV_PIX_FMT_RGB24;
    frame->width = width;
    frame->height = height;
    int ret = av_frame_get_buffer(frame, 32);
    if (ret < 0) {
        av_frame_free(&frame);
        res->error_msg = dup_err(ret, "Failed to allocate frame");
        return res;
    }

    for (int y = 0; y < height; y++) {
        memcpy(
            frame->data[0] + (size_t)y * (size_t)frame->linesize[0],
            rgb_data + (size_t)y * (size_t)width * 3,
            (size_t)width * 3
        );
    }

    if (is_png) {
        ret = encode_frame_to_png(frame, &res->data, &res->size);
        if (ret < 0) {
            res->error_msg = dup_err(ret, "Failed to encode PNG");
        } else {
            res->width = width;
            res->height = height;
            res->mime = dup_cstr("image/png");
        }
    } else {
        ret = encode_frame_to_jpeg(
            frame,
            0,
            &res->data,
            &res->size,
            &res->width,
            &res->height
        );
        if (ret < 0) {
            res->error_msg = dup_err(ret, "Failed to encode JPEG");
        } else {
            res->mime = dup_cstr("image/jpeg");
        }
    }

    av_frame_free(&frame);
    return res;
}

static const char* friendly_codec_name(enum AVCodecID id) {
    switch (id) {
        case AV_CODEC_ID_H264: return "H.264";
        case AV_CODEC_ID_HEVC: return "H.265";
        case AV_CODEC_ID_VP9: return "VP9";
        case AV_CODEC_ID_VP8: return "VP8";
        case AV_CODEC_ID_AV1: return "AV1";
        case AV_CODEC_ID_MPEG4: return "MPEG-4";
        case AV_CODEC_ID_MPEG2VIDEO: return "MPEG-2";
        default: {
            const char* n = avcodec_get_name(id);
            return n ? n : "VIDEO";
        }
    }
}

TamyizVideoDetails* tamyiz_probe_video_details(const char* path) {
    TamyizVideoDetails* res = (TamyizVideoDetails*)calloc(1, sizeof(TamyizVideoDetails));
    if (!res) return NULL;

    FILE* fp = fopen(path, "rb");
    if (fp) {
        if (fseeko(fp, 0, SEEK_END) == 0) {
            off_t sz = ftello(fp);
            if (sz > 0) res->file_size_bytes = (int64_t)sz;
        }
        fclose(fp);
    }

    AVFormatContext* ctx = NULL;
    int ret = avformat_open_input(&ctx, path, NULL, NULL);
    if (ret < 0) {
        res->error_msg = dup_err(ret, "Failed to open video");
        return res;
    }

    ret = avformat_find_stream_info(ctx, NULL);
    if (ret < 0) {
        res->error_msg = dup_err(ret, "Failed to read stream info");
        avformat_close_input(&ctx);
        return res;
    }

    int video_idx = -1;
    for (unsigned i = 0; i < ctx->nb_streams; i++) {
        AVStream* st = ctx->streams[i];
        if (st->codecpar && st->codecpar->codec_type == AVMEDIA_TYPE_VIDEO &&
            !(st->disposition & AV_DISPOSITION_ATTACHED_PIC)) {
            video_idx = (int)i;
            break;
        }
    }
    if (video_idx < 0) {
        res->error_msg = dup_cstr("No video stream found");
        avformat_close_input(&ctx);
        return res;
    }

    AVStream* vst = ctx->streams[video_idx];
    res->codec_name = dup_cstr(friendly_codec_name(vst->codecpar->codec_id));
    res->width = vst->codecpar->width;
    res->height = vst->codecpar->height;

    AVRational fr = vst->avg_frame_rate;
    if (fr.num <= 0 || fr.den <= 0) {
        fr = vst->r_frame_rate;
    }
    if (fr.num > 0 && fr.den > 0) {
        res->fps = av_q2d(fr);
    }

    if (ctx->duration > 0) {
        res->duration_ms = (ctx->duration * 1000) / AV_TIME_BASE;
    } else if (vst->duration > 0) {
        res->duration_ms = av_rescale_q(vst->duration, vst->time_base, (AVRational){1, 1000});
    }

    if (vst->codecpar->bit_rate > 0) {
        res->bitrate_kbps = vst->codecpar->bit_rate / 1000;
    } else if (ctx->bit_rate > 0) {
        res->bitrate_kbps = ctx->bit_rate / 1000;
    } else if (res->duration_ms > 0 && res->file_size_bytes > 0) {
        res->bitrate_kbps = (res->file_size_bytes * 8) / res->duration_ms;
    }

    avformat_close_input(&ctx);
    return res;
}

void tamyiz_free_video_details(TamyizVideoDetails* res) {
    if (!res) return;
    free(res->codec_name);
    free(res->error_msg);
    free(res);
}

static int extract_frame_luma_y8(
    AVFrame* src_frame,
    uint8_t** out_luma,
    int32_t* out_w,
    int32_t* out_h
) {
    int w = src_frame->width;
    int h = src_frame->height;
    if (w <= 0 || h <= 0) return AVERROR_INVALIDDATA;

    uint8_t* luma = (uint8_t*)malloc((size_t)w * (size_t)h);
    if (!luma) return AVERROR(ENOMEM);

    struct SwsContext* sws = sws_getContext(
        w, h, (enum AVPixelFormat)src_frame->format,
        w, h, AV_PIX_FMT_GRAY8,
        SWS_BICUBIC, NULL, NULL, NULL
    );
    if (!sws) {
        free(luma);
        return AVERROR(EINVAL);
    }

    uint8_t* dst_data[4] = { luma, NULL, NULL, NULL };
    int dst_linesize[4] = { w, 0, 0, 0 };
    sws_scale(
        sws,
        (const uint8_t* const*)src_frame->data, src_frame->linesize,
        0, h,
        dst_data, dst_linesize
    );
    sws_freeContext(sws);

    *out_luma = luma;
    *out_w = w;
    *out_h = h;
    return 0;
}

TamyizCompareSampleBatch* tamyiz_sample_video_compare(
    const char* path,
    const int64_t* timestamps_ms,
    int32_t count,
    int32_t preview_max_width,
    const volatile int32_t* cancel_flag,
    TamyizProgressCb progress_cb,
    void* userdata
) {
    TamyizCompareSampleBatch* batch = (TamyizCompareSampleBatch*)calloc(1, sizeof(TamyizCompareSampleBatch));
    if (!batch) return NULL;
    if (!timestamps_ms || count <= 0) {
        batch->error_msg = dup_cstr("Invalid compare timestamps");
        return batch;
    }

    AVFormatContext* ctx = NULL;
    int ret = avformat_open_input(&ctx, path, NULL, NULL);
    if (ret < 0) {
        batch->error_msg = dup_err(ret, "Failed to open video");
        return batch;
    }

    ret = avformat_find_stream_info(ctx, NULL);
    if (ret < 0) {
        batch->error_msg = dup_err(ret, "Failed to inspect streams");
        avformat_close_input(&ctx);
        return batch;
    }

    int video_idx = -1;
    for (unsigned i = 0; i < ctx->nb_streams; i++) {
        AVStream* st = ctx->streams[i];
        if (st->codecpar && st->codecpar->codec_type == AVMEDIA_TYPE_VIDEO &&
            !(st->disposition & AV_DISPOSITION_ATTACHED_PIC)) {
            video_idx = (int)i;
            break;
        }
    }
    if (video_idx < 0) {
        batch->error_msg = dup_cstr("No video stream found");
        avformat_close_input(&ctx);
        return batch;
    }

    AVStream* vst = ctx->streams[video_idx];
    const AVCodec* dec = avcodec_find_decoder(vst->codecpar->codec_id);
    if (!dec) {
        batch->error_msg = dup_cstr("Unsupported video codec");
        avformat_close_input(&ctx);
        return batch;
    }

    AVCodecContext* dec_ctx = avcodec_alloc_context3(dec);
    if (!dec_ctx) {
        batch->error_msg = dup_cstr("Out of memory");
        avformat_close_input(&ctx);
        return batch;
    }

    ret = avcodec_parameters_to_context(dec_ctx, vst->codecpar);
    if (ret >= 0) {
        dec_ctx->thread_count = 0;
        ret = avcodec_open2(dec_ctx, dec, NULL);
    }
    if (ret < 0) {
        batch->error_msg = dup_err(ret, "Failed to open video decoder");
        avcodec_free_context(&dec_ctx);
        avformat_close_input(&ctx);
        return batch;
    }

    batch->items = (TamyizCompareSample*)calloc((size_t)count, sizeof(TamyizCompareSample));
    if (!batch->items) {
        batch->error_msg = dup_cstr("Out of memory");
        avcodec_free_context(&dec_ctx);
        avformat_close_input(&ctx);
        return batch;
    }
    batch->count = count;

    AVPacket* pkt = av_packet_alloc();
    AVFrame* frame = av_frame_alloc();
    AVFrame* best_frame = av_frame_alloc();
    if (!pkt || !frame || !best_frame) {
        batch->error_msg = dup_cstr("Out of memory");
        av_packet_free(&pkt);
        av_frame_free(&frame);
        av_frame_free(&best_frame);
        avcodec_free_context(&dec_ctx);
        avformat_close_input(&ctx);
        return batch;
    }

    for (int32_t i = 0; i < count; i++) {
        if (cancel_flag && *cancel_flag) {
            batch->error_msg = dup_cstr("CANCELLED");
            break;
        }

        int64_t ts_ms = timestamps_ms[i];
        int64_t target_pts = av_rescale_q(ts_ms, (AVRational){1, 1000}, vst->time_base);
        av_seek_frame(ctx, video_idx, target_pts, AVSEEK_FLAG_BACKWARD);
        avcodec_flush_buffers(dec_ctx);

        int has_best = 0;
        int decoded_count = 0;
        av_frame_unref(best_frame);

        while (av_read_frame(ctx, pkt) >= 0) {
            if (cancel_flag && *cancel_flag) {
                av_packet_unref(pkt);
                batch->error_msg = dup_cstr("CANCELLED");
                break;
            }
            if (pkt->stream_index != video_idx) {
                av_packet_unref(pkt);
                continue;
            }
            ret = avcodec_send_packet(dec_ctx, pkt);
            av_packet_unref(pkt);
            if (ret < 0) continue;

            while (avcodec_receive_frame(dec_ctx, frame) >= 0) {
                av_frame_unref(best_frame);
                av_frame_ref(best_frame, frame);
                has_best = 1;
                decoded_count++;

                int64_t fpts = frame->best_effort_timestamp;
                if (fpts == AV_NOPTS_VALUE) fpts = frame->pts;
                av_frame_unref(frame);

                if (ts_ms <= 0 || (fpts != AV_NOPTS_VALUE && fpts >= target_pts) || decoded_count >= 120) {
                    goto sample_frame_done;
                }
            }
        }

        if (!has_best && !(cancel_flag && *cancel_flag)) {
            avcodec_send_packet(dec_ctx, NULL);
            if (avcodec_receive_frame(dec_ctx, frame) >= 0) {
                av_frame_ref(best_frame, frame);
                has_best = 1;
                av_frame_unref(frame);
            }
        }

    sample_frame_done:
        if (batch->error_msg) break;
        if (!has_best) {
            batch->error_msg = dup_cstr("Could not decode comparison frame");
            break;
        }

        TamyizCompareSample* item = &batch->items[i];
        ret = extract_frame_luma_y8(
            best_frame,
            &item->luma_data,
            &item->luma_width,
            &item->luma_height
        );
        if (ret < 0) {
            batch->error_msg = dup_err(ret, "Failed to extract luma");
            break;
        }

        ret = encode_frame_to_jpeg(
            best_frame,
            preview_max_width,
            &item->preview_bytes,
            &item->preview_size,
            &item->preview_width,
            &item->preview_height
        );
        if (ret < 0) {
            batch->error_msg = dup_err(ret, "Failed to encode preview frame");
            break;
        }

        if (progress_cb) {
            progress_cb((double)(i + 1) / (double)count, userdata);
        }
    }

    av_packet_free(&pkt);
    av_frame_free(&frame);
    av_frame_free(&best_frame);
    avcodec_free_context(&dec_ctx);
    avformat_close_input(&ctx);
    return batch;
}

void tamyiz_free_compare_batch(TamyizCompareSampleBatch* batch) {
    if (!batch) return;
    if (batch->items) {
        for (int32_t i = 0; i < batch->count; i++) {
            free(batch->items[i].luma_data);
            free(batch->items[i].preview_bytes);
        }
        free(batch->items);
    }
    free(batch->error_msg);
    free(batch);
}

struct TamyizVideoDeck {
    AVFormatContext* fmt;
    AVCodecContext* dec;
    AVFrame* frame;
    AVFrame* rgba_frame;
    AVPacket* pkt;
    struct SwsContext* sws;
    uint8_t* rgba_buf;
    int32_t rgba_buf_len;
    int32_t video_idx;
    int32_t out_w;
    int32_t out_h;
    int64_t duration_ms;
    int64_t last_pts_ms;
    int32_t has_frame;
    int32_t eof_reached;
};

static void deck_convert_frame_rgba(TamyizVideoDeck* d, AVFrame* src) {
    if (!d || !src || !d->sws || !d->rgba_frame || !d->rgba_buf) return;
    sws_scale(
        d->sws,
        (const uint8_t* const*)src->data,
        src->linesize,
        0,
        d->dec->height,
        d->rgba_frame->data,
        d->rgba_frame->linesize
    );
    int32_t stride = d->out_w * 4;
    for (int32_t y = 0; y < d->out_h; y++) {
        memcpy(
            d->rgba_buf + (size_t)y * (size_t)stride,
            d->rgba_frame->data[0] + (size_t)y * (size_t)d->rgba_frame->linesize[0],
            (size_t)stride
        );
    }
    d->has_frame = 1;
}

TamyizVideoDeck* tamyiz_deck_open(
    const char* path,
    int32_t max_width,
    int64_t* out_duration_ms,
    int32_t* out_src_width,
    int32_t* out_src_height,
    double* out_fps,
    char** error_out
) {
    if (!path) {
        if (error_out) *error_out = dup_cstr("Missing video path");
        return NULL;
    }

    TamyizVideoDeck* d = (TamyizVideoDeck*)calloc(1, sizeof(TamyizVideoDeck));
    if (!d) {
        if (error_out) *error_out = dup_cstr("Out of memory");
        return NULL;
    }

    int ret = avformat_open_input(&d->fmt, path, NULL, NULL);
    if (ret < 0) {
        if (error_out) *error_out = dup_err(ret, "Failed to open video");
        tamyiz_deck_close(d);
        return NULL;
    }
    ret = avformat_find_stream_info(d->fmt, NULL);
    if (ret < 0) {
        if (error_out) *error_out = dup_err(ret, "Failed to probe video streams");
        tamyiz_deck_close(d);
        return NULL;
    }

    int vidx = av_find_best_stream(d->fmt, AVMEDIA_TYPE_VIDEO, -1, -1, NULL, 0);
    if (vidx < 0) {
        if (error_out) *error_out = dup_cstr("No video stream found");
        tamyiz_deck_close(d);
        return NULL;
    }
    d->video_idx = vidx;

    AVStream* st = d->fmt->streams[vidx];
    const AVCodec* codec = avcodec_find_decoder(st->codecpar->codec_id);
    if (!codec) {
        if (error_out) *error_out = dup_cstr("Unsupported video codec");
        tamyiz_deck_close(d);
        return NULL;
    }

    d->dec = avcodec_alloc_context3(codec);
    if (!d->dec) {
        if (error_out) *error_out = dup_cstr("Out of memory");
        tamyiz_deck_close(d);
        return NULL;
    }
    ret = avcodec_parameters_to_context(d->dec, st->codecpar);
    if (ret < 0) {
        if (error_out) *error_out = dup_err(ret, "Failed to configure video decoder");
        tamyiz_deck_close(d);
        return NULL;
    }
    d->dec->thread_count = 0;

    ret = avcodec_open2(d->dec, codec, NULL);
    if (ret < 0) {
        if (error_out) *error_out = dup_err(ret, "Failed to open video decoder");
        tamyiz_deck_close(d);
        return NULL;
    }

    int32_t src_w = d->dec->width > 0 ? d->dec->width : 640;
    int32_t src_h = d->dec->height > 0 ? d->dec->height : 360;
    int32_t cap_w = max_width > 64 ? max_width : 1280;
    int32_t out_w = src_w;
    int32_t out_h = src_h;
    if (out_w > cap_w) {
        out_h = (int32_t)llround((double)src_h * ((double)cap_w / (double)src_w));
        out_w = cap_w;
    }
    out_w = (out_w / 2) * 2;
    out_h = (out_h / 2) * 2;
    if (out_w < 2) out_w = 2;
    if (out_h < 2) out_h = 2;
    d->out_w = out_w;
    d->out_h = out_h;

    d->frame = av_frame_alloc();
    d->rgba_frame = av_frame_alloc();
    d->pkt = av_packet_alloc();
    if (!d->frame || !d->rgba_frame || !d->pkt) {
        if (error_out) *error_out = dup_cstr("Out of memory");
        tamyiz_deck_close(d);
        return NULL;
    }

    d->rgba_frame->format = AV_PIX_FMT_RGBA;
    d->rgba_frame->width = out_w;
    d->rgba_frame->height = out_h;
    ret = av_frame_get_buffer(d->rgba_frame, 32);
    if (ret < 0) {
        if (error_out) *error_out = dup_err(ret, "Failed to allocate RGBA frame");
        tamyiz_deck_close(d);
        return NULL;
    }

    d->rgba_buf_len = out_w * out_h * 4;
    d->rgba_buf = (uint8_t*)malloc((size_t)d->rgba_buf_len);
    if (!d->rgba_buf) {
        if (error_out) *error_out = dup_cstr("Out of memory");
        tamyiz_deck_close(d);
        return NULL;
    }

    d->sws = sws_getContext(
        src_w, src_h, d->dec->pix_fmt,
        out_w, out_h, AV_PIX_FMT_RGBA,
        SWS_BILINEAR, NULL, NULL, NULL
    );
    if (!d->sws) {
        if (error_out) *error_out = dup_cstr("Failed to create scaler");
        tamyiz_deck_close(d);
        return NULL;
    }

    int64_t dur_ms = 0;
    if (st->duration != AV_NOPTS_VALUE && st->duration > 0) {
        dur_ms = av_rescale_q(st->duration, st->time_base, (AVRational){1, 1000});
    } else if (d->fmt->duration != AV_NOPTS_VALUE && d->fmt->duration > 0) {
        dur_ms = d->fmt->duration / 1000;
    }
    d->duration_ms = dur_ms;

    double fps = 0.0;
    if (st->avg_frame_rate.num > 0 && st->avg_frame_rate.den > 0) {
        fps = av_q2d(st->avg_frame_rate);
    } else if (st->r_frame_rate.num > 0 && st->r_frame_rate.den > 0) {
        fps = av_q2d(st->r_frame_rate);
    }

    if (out_duration_ms) *out_duration_ms = dur_ms;
    if (out_src_width) *out_src_width = src_w;
    if (out_src_height) *out_src_height = src_h;
    if (out_fps) *out_fps = fps;
    d->last_pts_ms = -1;
    return d;
}

const uint8_t* tamyiz_deck_step(
    TamyizVideoDeck* d,
    int64_t target_ms,
    int32_t seek_first,
    int32_t* out_len,
    int32_t* out_w,
    int32_t* out_h,
    int64_t* out_pts_ms,
    int32_t* out_eof,
    char** error_out
) {
    if (!d || !d->fmt || !d->dec) {
        if (error_out) *error_out = dup_cstr("Deck not initialized");
        return NULL;
    }

    if (target_ms < 0) target_ms = 0;
    AVStream* st = d->fmt->streams[d->video_idx];

    if (seek_first) {
        int64_t seek_us = target_ms * 1000;
        av_seek_frame(d->fmt, -1, seek_us, AVSEEK_FLAG_BACKWARD);
        avcodec_flush_buffers(d->dec);
        d->eof_reached = 0;
        d->last_pts_ms = -1;
    } else if (d->has_frame && (d->eof_reached || d->last_pts_ms >= target_ms)) {
        if (out_len) *out_len = d->rgba_buf_len;
        if (out_w) *out_w = d->out_w;
        if (out_h) *out_h = d->out_h;
        if (out_pts_ms) *out_pts_ms = d->last_pts_ms;
        if (out_eof) *out_eof = d->eof_reached;
        return d->rgba_buf;
    }

    int decoded_any = 0;
    while (!d->eof_reached) {
        int read_ret = av_read_frame(d->fmt, d->pkt);
        if (read_ret < 0) {
            avcodec_send_packet(d->dec, NULL);
            while (avcodec_receive_frame(d->dec, d->frame) >= 0) {
                int64_t raw_pts = d->frame->best_effort_timestamp != AV_NOPTS_VALUE
                    ? d->frame->best_effort_timestamp
                    : d->frame->pts;
                int64_t pts_ms = raw_pts != AV_NOPTS_VALUE
                    ? av_rescale_q(raw_pts, st->time_base, (AVRational){1, 1000})
                    : d->last_pts_ms + 33;
                d->last_pts_ms = pts_ms;
                deck_convert_frame_rgba(d, d->frame);
                av_frame_unref(d->frame);
                decoded_any = 1;
                if (pts_ms >= target_ms) {
                    if (out_len) *out_len = d->rgba_buf_len;
                    if (out_w) *out_w = d->out_w;
                    if (out_h) *out_h = d->out_h;
                    if (out_pts_ms) *out_pts_ms = d->last_pts_ms;
                    if (out_eof) *out_eof = 0;
                    return d->rgba_buf;
                }
            }
            d->eof_reached = 1;
            break;
        }

        if (d->pkt->stream_index != d->video_idx) {
            av_packet_unref(d->pkt);
            continue;
        }

        int send_ret = avcodec_send_packet(d->dec, d->pkt);
        av_packet_unref(d->pkt);
        if (send_ret < 0) {
            continue;
        }

        while (avcodec_receive_frame(d->dec, d->frame) >= 0) {
            int64_t raw_pts = d->frame->best_effort_timestamp != AV_NOPTS_VALUE
                ? d->frame->best_effort_timestamp
                : d->frame->pts;
            int64_t pts_ms = raw_pts != AV_NOPTS_VALUE
                ? av_rescale_q(raw_pts, st->time_base, (AVRational){1, 1000})
                : (d->last_pts_ms >= 0 ? d->last_pts_ms + 33 : 0);
            d->last_pts_ms = pts_ms;
            deck_convert_frame_rgba(d, d->frame);
            av_frame_unref(d->frame);
            decoded_any = 1;
            if (pts_ms >= target_ms) {
                if (out_len) *out_len = d->rgba_buf_len;
                if (out_w) *out_w = d->out_w;
                if (out_h) *out_h = d->out_h;
                if (out_pts_ms) *out_pts_ms = d->last_pts_ms;
                if (out_eof) *out_eof = 0;
                return d->rgba_buf;
            }
        }
    }

    if (d->has_frame || decoded_any) {
        if (out_len) *out_len = d->rgba_buf_len;
        if (out_w) *out_w = d->out_w;
        if (out_h) *out_h = d->out_h;
        if (out_pts_ms) *out_pts_ms = d->last_pts_ms;
        if (out_eof) *out_eof = d->eof_reached;
        return d->rgba_buf;
    }

    if (error_out) *error_out = dup_cstr("Could not decode frame");
    return NULL;
}

void tamyiz_deck_close(TamyizVideoDeck* d) {
    if (!d) return;
    if (d->sws) sws_freeContext(d->sws);
    if (d->rgba_buf) free(d->rgba_buf);
    if (d->pkt) av_packet_free(&d->pkt);
    if (d->rgba_frame) av_frame_free(&d->rgba_frame);
    if (d->frame) av_frame_free(&d->frame);
    if (d->dec) avcodec_free_context(&d->dec);
    if (d->fmt) avformat_close_input(&d->fmt);
    free(d);
}

static void append_str_buf(char** buf, size_t* len, size_t* cap, const char* txt) {
    if (!txt) return;
    size_t tlen = strlen(txt);
    if (*len + tlen + 1 > *cap) {
        size_t ncap = (*cap == 0) ? 1024 : *cap * 2;
        while (ncap < *len + tlen + 1) ncap *= 2;
        char* nb = (char*)realloc(*buf, ncap);
        if (!nb) return;
        *buf = nb;
        *cap = ncap;
    }
    memcpy(*buf + *len, txt, tlen);
    *len += tlen;
    (*buf)[*len] = '\0';
}

int32_t tamyiz_lossless_trim(
    const char* input_path,
    const char* output_path,
    int64_t start_ms,
    int64_t end_ms,
    const volatile int32_t* cancel_flag,
    TamyizProgressCb progress_cb,
    void* userdata,
    char** error_out
) {
    if (!input_path || !output_path) {
        if (error_out) *error_out = dup_cstr("Missing input or output path");
        return -1;
    }
    if (end_ms <= start_ms) {
        if (error_out) *error_out = dup_cstr("End time must exceed start time");
        return -1;
    }

    AVFormatContext* in_fmt = NULL;
    AVFormatContext* out_fmt = NULL;
    AVPacket* pkt = NULL;
    int* stream_map = NULL;
    int64_t* base_dts = NULL;
    int64_t* base_pts = NULL;
    int32_t rc = -1;
    int trailer_needed = 0;

    int ret = avformat_open_input(&in_fmt, input_path, NULL, NULL);
    if (ret < 0) {
        if (error_out) *error_out = dup_err(ret, "Open input failed");
        goto cleanup;
    }
    if ((ret = avformat_find_stream_info(in_fmt, NULL)) < 0) {
        if (error_out) *error_out = dup_err(ret, "Stream info failed");
        goto cleanup;
    }

    ret = avformat_alloc_output_context2(&out_fmt, NULL, NULL, output_path);
    if (ret < 0 || !out_fmt) {
        if (error_out) *error_out = dup_err(ret < 0 ? ret : AVERROR(ENOMEM), "Alloc output failed");
        goto cleanup;
    }

    unsigned int nb = in_fmt->nb_streams;
    stream_map = (int*)malloc(sizeof(int) * nb);
    base_dts = (int64_t*)malloc(sizeof(int64_t) * nb);
    base_pts = (int64_t*)malloc(sizeof(int64_t) * nb);
    if (!stream_map || !base_dts || !base_pts) {
        if (error_out) *error_out = dup_cstr("Out of memory");
        goto cleanup;
    }

    for (unsigned int i = 0; i < nb; i++) {
        stream_map[i] = -1;
        base_dts[i] = AV_NOPTS_VALUE;
        base_pts[i] = AV_NOPTS_VALUE;
        AVStream* in_st = in_fmt->streams[i];
        enum AVMediaType mt = in_st->codecpar->codec_type;
        if (mt != AVMEDIA_TYPE_VIDEO && mt != AVMEDIA_TYPE_AUDIO && mt != AVMEDIA_TYPE_SUBTITLE) {
            continue;
        }
        AVStream* out_st = avformat_new_stream(out_fmt, NULL);
        if (!out_st) continue;
        if (avcodec_parameters_copy(out_st->codecpar, in_st->codecpar) < 0) continue;
        out_st->codecpar->codec_tag = 0;
        out_st->time_base = in_st->time_base;
        stream_map[i] = out_st->index;
    }

    av_dict_copy(&out_fmt->metadata, in_fmt->metadata, 0);

    if (!(out_fmt->oformat->flags & AVFMT_NOFILE)) {
        ret = avio_open(&out_fmt->pb, output_path, AVIO_FLAG_WRITE);
        if (ret < 0) {
            if (error_out) *error_out = dup_err(ret, "Open output failed");
            goto cleanup;
        }
    }

    ret = avformat_write_header(out_fmt, NULL);
    if (ret < 0) {
        if (error_out) *error_out = dup_err(ret, "Write header failed");
        goto cleanup;
    }
    trailer_needed = 1;

    if (start_ms > 0) {
        av_seek_frame(in_fmt, -1, start_ms * 1000, AVSEEK_FLAG_BACKWARD);
    }

    pkt = av_packet_alloc();
    if (!pkt) {
        if (error_out) *error_out = dup_cstr("Out of memory");
        goto cleanup;
    }

    int64_t span_ms = end_ms - start_ms;
    while (av_read_frame(in_fmt, pkt) >= 0) {
        if (cancel_flag && *cancel_flag) {
            if (error_out) *error_out = dup_cstr("Cancelled");
            av_packet_unref(pkt);
            goto cleanup;
        }
        int s_idx = pkt->stream_index;
        if (s_idx < 0 || (unsigned int)s_idx >= nb || stream_map[s_idx] < 0) {
            av_packet_unref(pkt);
            continue;
        }
        AVStream* in_st = in_fmt->streams[s_idx];
        AVStream* out_st = out_fmt->streams[stream_map[s_idx]];
        int64_t raw_ts = (pkt->pts != AV_NOPTS_VALUE) ? pkt->pts : pkt->dts;
        int64_t pts_ms = (raw_ts != AV_NOPTS_VALUE)
            ? av_rescale_q(raw_ts, in_st->time_base, (AVRational){1, 1000})
            : start_ms;

        if (pts_ms > end_ms + 250) {
            av_packet_unref(pkt);
            break;
        }

        if (progress_cb && span_ms > 0 && pts_ms >= start_ms) {
            double p = (double)(pts_ms - start_ms) / (double)span_ms;
            if (p < 0.0) p = 0.0;
            if (p > 0.99) p = 0.99;
            progress_cb(p, userdata);
        }

        if (base_dts[s_idx] == AV_NOPTS_VALUE) {
            int64_t start_tb = av_rescale_q(start_ms, (AVRational){1, 1000}, in_st->time_base);
            base_dts[s_idx] = (pkt->dts != AV_NOPTS_VALUE && pkt->dts < start_tb) ? pkt->dts : start_tb;
            base_pts[s_idx] = base_dts[s_idx];
        }

        if (pkt->pts != AV_NOPTS_VALUE) {
            pkt->pts = pkt->pts - base_pts[s_idx];
            if (pkt->pts < 0) pkt->pts = 0;
        }
        if (pkt->dts != AV_NOPTS_VALUE) {
            pkt->dts = pkt->dts - base_dts[s_idx];
            if (pkt->dts < 0) pkt->dts = 0;
            if (pkt->pts != AV_NOPTS_VALUE && pkt->pts < pkt->dts) {
                pkt->pts = pkt->dts;
            }
        }

        av_packet_rescale_ts(pkt, in_st->time_base, out_st->time_base);
        pkt->stream_index = stream_map[s_idx];
        pkt->pos = -1;

        ret = av_interleaved_write_frame(out_fmt, pkt);
        av_packet_unref(pkt);
        if (ret < 0) {
            if (error_out) *error_out = dup_err(ret, "Write packet failed");
            goto cleanup;
        }
    }

    av_write_trailer(out_fmt);
    trailer_needed = 0;
    if (progress_cb) progress_cb(1.0, userdata);
    rc = 0;

cleanup:
    if (pkt) av_packet_free(&pkt);
    free(stream_map);
    free(base_dts);
    free(base_pts);
    if (out_fmt) {
        if (trailer_needed) {
            av_write_trailer(out_fmt);
        }
        if (!(out_fmt->oformat->flags & AVFMT_NOFILE) && out_fmt->pb) {
            avio_closep(&out_fmt->pb);
        }
        avformat_free_context(out_fmt);
    }
    if (in_fmt) avformat_close_input(&in_fmt);
    return rc;
}

static void append_dict_entries(const char* scope, AVDictionary* dict, char** buf, size_t* len, size_t* cap) {
    const AVDictionaryEntry* tag = NULL;
    while ((tag = av_dict_get(dict, "", tag, AV_DICT_IGNORE_SUFFIX))) {
        append_str_buf(buf, len, cap, scope);
        append_str_buf(buf, len, cap, "\t");
        for (const char* p = tag->key; p && *p; p++) {
            char c[2] = { (*p == '\t' || *p == '\n' || *p == '\r') ? ' ' : *p, 0 };
            append_str_buf(buf, len, cap, c);
        }
        append_str_buf(buf, len, cap, "\t");
        for (const char* p = tag->value; p && *p; p++) {
            char c[2] = { (*p == '\t' || *p == '\n' || *p == '\r') ? ' ' : *p, 0 };
            append_str_buf(buf, len, cap, c);
        }
        append_str_buf(buf, len, cap, "\n");
    }
}

int32_t tamyiz_inspect_ff_metadata(
    const char* input_path,
    char** out_format_name,
    char** out_entries_tsv,
    char** error_out
) {
    AVFormatContext* fmt = NULL;
    char* tsv = NULL;
    size_t len = 0, cap = 0;
    int ret = avformat_open_input(&fmt, input_path, NULL, NULL);
    if (ret < 0) {
        if (error_out) *error_out = dup_err(ret, "Open failed");
        return -1;
    }
    avformat_find_stream_info(fmt, NULL);
    if (out_format_name) {
        *out_format_name = dup_cstr(fmt->iformat ? fmt->iformat->name : "unknown");
    }
    append_dict_entries("Container", fmt->metadata, &tsv, &len, &cap);
    for (unsigned int i = 0; i < fmt->nb_streams; i++) {
        char sname[32];
        snprintf(sname, sizeof(sname), "Stream#%u", i);
        append_dict_entries(sname, fmt->streams[i]->metadata, &tsv, &len, &cap);
    }
    if (out_entries_tsv) {
        *out_entries_tsv = tsv ? tsv : dup_cstr("");
    } else {
        free(tsv);
    }
    avformat_close_input(&fmt);
    return 0;
}

int32_t tamyiz_strip_ff_metadata(
    const char* input_path,
    const char* output_path,
    char** error_out
) {
    AVFormatContext* in_fmt = NULL;
    AVFormatContext* out_fmt = NULL;
    AVPacket* pkt = NULL;
    int* stream_map = NULL;
    int32_t rc = -1;
    int trailer_needed = 0;

    int ret = avformat_open_input(&in_fmt, input_path, NULL, NULL);
    if (ret < 0) {
        if (error_out) *error_out = dup_err(ret, "Open input failed");
        goto cleanup;
    }
    if ((ret = avformat_find_stream_info(in_fmt, NULL)) < 0) {
        if (error_out) *error_out = dup_err(ret, "Stream info failed");
        goto cleanup;
    }

    ret = avformat_alloc_output_context2(&out_fmt, NULL, NULL, output_path);
    if (ret < 0 || !out_fmt) {
        if (error_out) *error_out = dup_err(ret < 0 ? ret : AVERROR(ENOMEM), "Alloc output failed");
        goto cleanup;
    }

    unsigned int nb = in_fmt->nb_streams;
    stream_map = (int*)malloc(sizeof(int) * nb);
    if (!stream_map) goto cleanup;

    for (unsigned int i = 0; i < nb; i++) {
        stream_map[i] = -1;
        AVStream* in_st = in_fmt->streams[i];
        enum AVMediaType mt = in_st->codecpar->codec_type;
        if (mt != AVMEDIA_TYPE_VIDEO && mt != AVMEDIA_TYPE_AUDIO && mt != AVMEDIA_TYPE_SUBTITLE) {
            continue;
        }
        AVStream* out_st = avformat_new_stream(out_fmt, NULL);
        if (!out_st) continue;
        if (avcodec_parameters_copy(out_st->codecpar, in_st->codecpar) < 0) continue;
        out_st->codecpar->codec_tag = 0;
        out_st->metadata = NULL;
        stream_map[i] = out_st->index;
    }
    out_fmt->metadata = NULL;

    if (!(out_fmt->oformat->flags & AVFMT_NOFILE)) {
        ret = avio_open(&out_fmt->pb, output_path, AVIO_FLAG_WRITE);
        if (ret < 0) {
            if (error_out) *error_out = dup_err(ret, "Open output failed");
            goto cleanup;
        }
    }

    AVDictionary* opt = NULL;
    av_dict_set(&opt, "fflags", "+bitexact", 0);
    ret = avformat_write_header(out_fmt, &opt);
    av_dict_free(&opt);
    if (ret < 0) {
        if (error_out) *error_out = dup_err(ret, "Write header failed");
        goto cleanup;
    }
    trailer_needed = 1;

    pkt = av_packet_alloc();
    if (!pkt) goto cleanup;

    while (av_read_frame(in_fmt, pkt) >= 0) {
        int s_idx = pkt->stream_index;
        if (s_idx < 0 || (unsigned int)s_idx >= nb || stream_map[s_idx] < 0) {
            av_packet_unref(pkt);
            continue;
        }
        AVStream* in_st = in_fmt->streams[s_idx];
        AVStream* out_st = out_fmt->streams[stream_map[s_idx]];
        av_packet_rescale_ts(pkt, in_st->time_base, out_st->time_base);
        pkt->stream_index = stream_map[s_idx];
        pkt->pos = -1;
        ret = av_interleaved_write_frame(out_fmt, pkt);
        av_packet_unref(pkt);
        if (ret < 0) {
            if (error_out) *error_out = dup_err(ret, "Write packet failed");
            goto cleanup;
        }
    }
    av_write_trailer(out_fmt);
    trailer_needed = 0;
    rc = 0;

cleanup:
    if (pkt) av_packet_free(&pkt);
    free(stream_map);
    if (out_fmt) {
        if (trailer_needed) av_write_trailer(out_fmt);
        if (!(out_fmt->oformat->flags & AVFMT_NOFILE) && out_fmt->pb) {
            avio_closep(&out_fmt->pb);
        }
        avformat_free_context(out_fmt);
    }
    if (in_fmt) avformat_close_input(&in_fmt);
    return rc;
}

int32_t tamyiz_check_media_health(
    const char* input_path,
    char** out_detected_format,
    int32_t* out_width,
    int32_t* out_height,
    int64_t* out_duration_ms,
    char** out_detail
) {
    if (out_width) *out_width = 0;
    if (out_height) *out_height = 0;
    if (out_duration_ms) *out_duration_ms = 0;

    AVFormatContext* fmt = NULL;
    AVCodecContext* dec = NULL;
    AVFrame* frame = NULL;
    AVPacket* pkt = NULL;
    int32_t status = 2;

    int ret = avformat_open_input(&fmt, input_path, NULL, NULL);
    if (ret < 0) {
        if (out_detected_format) *out_detected_format = dup_cstr("unknown");
        if (out_detail) *out_detail = dup_err(ret, "Cannot open media container");
        return 2;
    }

    if (out_detected_format) {
        *out_detected_format = dup_cstr(fmt->iformat ? fmt->iformat->name : "unknown");
    }

    ret = avformat_find_stream_info(fmt, NULL);
    if (ret < 0 || fmt->nb_streams == 0) {
        if (out_detail) *out_detail = dup_cstr("No valid media streams found");
        goto cleanup;
    }

    if (fmt->duration != AV_NOPTS_VALUE && out_duration_ms) {
        *out_duration_ms = fmt->duration / 1000;
    }

    int target_idx = -1;
    for (unsigned int i = 0; i < fmt->nb_streams; i++) {
        enum AVMediaType mt = fmt->streams[i]->codecpar->codec_type;
        if (mt == AVMEDIA_TYPE_VIDEO && !(fmt->streams[i]->disposition & AV_DISPOSITION_ATTACHED_PIC)) {
            target_idx = (int)i;
            break;
        }
    }
    if (target_idx < 0) {
        for (unsigned int i = 0; i < fmt->nb_streams; i++) {
            if (fmt->streams[i]->codecpar->codec_type == AVMEDIA_TYPE_AUDIO) {
                target_idx = (int)i;
                break;
            }
        }
    }
    if (target_idx < 0) {
        target_idx = 0;
    }

    AVStream* st = fmt->streams[target_idx];
    if (st->codecpar->codec_type == AVMEDIA_TYPE_VIDEO) {
        if (out_width) *out_width = st->codecpar->width;
        if (out_height) *out_height = st->codecpar->height;
    }

    const AVCodec* codec = avcodec_find_decoder(st->codecpar->codec_id);
    if (!codec) {
        if (out_detail) *out_detail = dup_cstr("Unsupported or missing decoder");
        status = 1;
        goto cleanup;
    }

    dec = avcodec_alloc_context3(codec);
    if (!dec || avcodec_parameters_to_context(dec, st->codecpar) < 0 || avcodec_open2(dec, codec, NULL) < 0) {
        if (out_detail) *out_detail = dup_cstr("Decoder initialization failed");
        status = 2;
        goto cleanup;
    }

    frame = av_frame_alloc();
    pkt = av_packet_alloc();
    if (!frame || !pkt) goto cleanup;

    int decoded = 0;
    int read_errs = 0;
    int reads = 0;
    while (reads < 48 && !decoded) {
        int r = av_read_frame(fmt, pkt);
        if (r < 0) break;
        reads++;
        if (pkt->stream_index == target_idx) {
            if (avcodec_send_packet(dec, pkt) >= 0) {
                if (avcodec_receive_frame(dec, frame) >= 0) {
                    decoded = 1;
                    av_frame_unref(frame);
                }
            } else {
                read_errs++;
            }
        }
        av_packet_unref(pkt);
    }

    if (!decoded) {
        avcodec_send_packet(dec, NULL);
        if (avcodec_receive_frame(dec, frame) >= 0) {
            decoded = 1;
            av_frame_unref(frame);
        }
    }

    if (!decoded) {
        if (out_detail) *out_detail = dup_cstr("Failed to decode any valid media frame");
        status = 2;
        goto cleanup;
    }

    if (fmt->duration != AV_NOPTS_VALUE && fmt->duration > 2000000LL) {
        int64_t tail_us = (fmt->duration * 85) / 100;
        if (av_seek_frame(fmt, -1, tail_us, AVSEEK_FLAG_BACKWARD) < 0) {
            if (out_detail) *out_detail = dup_cstr("Seek near end failed — possible truncated file");
            status = 1;
            goto cleanup;
        }
        avcodec_flush_buffers(dec);
        int tail_ok = 0;
        for (int i = 0; i < 24 && !tail_ok; i++) {
            int r = av_read_frame(fmt, pkt);
            if (r < 0) break;
            if (pkt->stream_index == target_idx) {
                tail_ok = 1;
            }
            av_packet_unref(pkt);
        }
        if (!tail_ok) {
            if (out_detail) *out_detail = dup_cstr("Truncated tail packets near end of file");
            status = 1;
            goto cleanup;
        }
    }

    if (read_errs > 3) {
        if (out_detail) *out_detail = dup_cstr("Packet decode errors detected");
        status = 1;
        goto cleanup;
    }

    if (out_detail) *out_detail = dup_cstr("OK");
    status = 0;

cleanup:
    if (pkt) av_packet_free(&pkt);
    if (frame) av_frame_free(&frame);
    if (dec) avcodec_free_context(&dec);
    if (fmt) avformat_close_input(&fmt);
    return status;
}

int32_t tamyiz_compute_visual_dhash(
    const char* input_path,
    int32_t is_video,
    int64_t seek_ms,
    uint64_t* out_hash,
    int32_t* out_src_width,
    int32_t* out_src_height,
    int64_t* out_duration_ms,
    char** error_out
) {
    if (out_hash) *out_hash = 0;
    if (out_src_width) *out_src_width = 0;
    if (out_src_height) *out_src_height = 0;
    if (out_duration_ms) *out_duration_ms = 0;

    AVFormatContext* fmt = NULL;
    AVCodecContext* dec = NULL;
    AVFrame* frame = NULL;
    AVPacket* pkt = NULL;
    struct SwsContext* sws = NULL;
    int32_t rc = -1;

    int ret = avformat_open_input(&fmt, input_path, NULL, NULL);
    if (ret < 0) {
        if (error_out) *error_out = dup_err(ret, "Open failed");
        goto cleanup;
    }
    if ((ret = avformat_find_stream_info(fmt, NULL)) < 0) {
        if (error_out) *error_out = dup_err(ret, "Stream info failed");
        goto cleanup;
    }
    if (fmt->duration != AV_NOPTS_VALUE && out_duration_ms) {
        *out_duration_ms = fmt->duration / 1000;
    }

    int vidx = -1;
    for (unsigned int i = 0; i < fmt->nb_streams; i++) {
        if (fmt->streams[i]->codecpar->codec_type == AVMEDIA_TYPE_VIDEO) {
            vidx = (int)i;
            break;
        }
    }
    if (vidx < 0) {
        if (error_out) *error_out = dup_cstr("No video/image stream");
        goto cleanup;
    }

    AVStream* st = fmt->streams[vidx];
    const AVCodec* codec = avcodec_find_decoder(st->codecpar->codec_id);
    if (!codec) {
        if (error_out) *error_out = dup_cstr("No decoder");
        goto cleanup;
    }
    dec = avcodec_alloc_context3(codec);
    if (!dec || avcodec_parameters_to_context(dec, st->codecpar) < 0 || avcodec_open2(dec, codec, NULL) < 0) {
        if (error_out) *error_out = dup_cstr("Decoder init failed");
        goto cleanup;
    }

    if (is_video && fmt->duration != AV_NOPTS_VALUE && fmt->duration > 1000000LL) {
        int64_t target_us = seek_ms > 0 ? seek_ms * 1000 : fmt->duration / 4;
        if (target_us < fmt->duration) {
            av_seek_frame(fmt, -1, target_us, AVSEEK_FLAG_BACKWARD);
            avcodec_flush_buffers(dec);
        }
    }

    frame = av_frame_alloc();
    pkt = av_packet_alloc();
    if (!frame || !pkt) goto cleanup;

    int got = 0;
    while (!got && av_read_frame(fmt, pkt) >= 0) {
        if (pkt->stream_index == vidx) {
            if (avcodec_send_packet(dec, pkt) >= 0) {
                if (avcodec_receive_frame(dec, frame) >= 0) {
                    got = 1;
                }
            }
        }
        av_packet_unref(pkt);
    }
    if (!got) {
        avcodec_send_packet(dec, NULL);
        if (avcodec_receive_frame(dec, frame) >= 0) got = 1;
    }
    if (!got) {
        if (error_out) *error_out = dup_cstr("No frame decoded");
        goto cleanup;
    }

    if (out_src_width) *out_src_width = frame->width;
    if (out_src_height) *out_src_height = frame->height;

    sws = sws_getContext(
        frame->width, frame->height, (enum AVPixelFormat)frame->format,
        9, 8, AV_PIX_FMT_GRAY8,
        SWS_BILINEAR, NULL, NULL, NULL
    );
    if (!sws) {
        if (error_out) *error_out = dup_cstr("sws_getContext failed");
        goto cleanup;
    }

    uint8_t gray[8 * 16];
    uint8_t* dst_data[4] = { gray, NULL, NULL, NULL };
    int dst_linesize[4] = { 16, 0, 0, 0 };
    sws_scale(sws, (const uint8_t* const*)frame->data, frame->linesize, 0, frame->height, dst_data, dst_linesize);

    uint64_t hash = 0;
    for (int y = 0; y < 8; y++) {
        for (int x = 0; x < 8; x++) {
            uint8_t left = gray[y * 16 + x];
            uint8_t right = gray[y * 16 + x + 1];
            if (left > right) {
                hash |= (1ULL << (y * 8 + x));
            }
        }
    }
    if (out_hash) *out_hash = hash;
    rc = 0;

cleanup:
    if (sws) sws_freeContext(sws);
    if (pkt) av_packet_free(&pkt);
    if (frame) av_frame_free(&frame);
    if (dec) avcodec_free_context(&dec);
    if (fmt) avformat_close_input(&fmt);
    return rc;
}
