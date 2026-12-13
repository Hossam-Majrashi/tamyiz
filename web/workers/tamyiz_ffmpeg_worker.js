/* Tamyiz Web Worker powered by ffmpeg.wasm (@ffmpeg/core UMD) */

let core = null;
let currentJobId = null;
let cancelledJobs = new Set();
let logBuffer = [];
let activeProgressCb = null;

const CORE_CDN_JS = 'https://cdn.jsdelivr.net/npm/@ffmpeg/core@0.12.6/dist/umd/ffmpeg-core.js';
const CORE_CDN_WASM = 'https://cdn.jsdelivr.net/npm/@ffmpeg/core@0.12.6/dist/umd/ffmpeg-core.wasm';

async function ensureCore() {
  if (core) return core;
  let loadedLocal = false;
  try {
    importScripts('/ffmpeg/ffmpeg-core.js');
    loadedLocal = typeof self.createFFmpegCore === 'function';
  } catch (_) {
    loadedLocal = false;
  }
  if (!loadedLocal) {
    importScripts(CORE_CDN_JS);
  }
  if (typeof self.createFFmpegCore !== 'function') {
    throw new Error('Failed to load ffmpeg-core.js');
  }

  core = await self.createFFmpegCore({
    locateFile: (path) => {
      if (path.endsWith('.wasm')) {
        return loadedLocal ? '/ffmpeg/ffmpeg-core.wasm' : CORE_CDN_WASM;
      }
      return path;
    },
  });

  core.setLogger((msg) => {
    if (msg && typeof msg.message === 'string') {
      logBuffer.push(msg.message);
    }
  });

  core.setProgress((p) => {
    if (activeProgressCb && p && typeof p.progress === 'number') {
      const clamped = Math.max(0, Math.min(0.99, p.progress));
      activeProgressCb(clamped);
    }
  });

  return core;
}

function safeUnlink(fs, path) {
  try {
    fs.unlink(path);
  } catch (_) {}
}

function execFFmpeg(ffmpegCore, args, onProgress) {
  logBuffer = [];
  activeProgressCb = onProgress || null;
  try {
    return ffmpegCore.exec(...args);
  } finally {
    activeProgressCb = null;
  }
}

function parseFFMetadata(text) {
  const result = { title: '', artist: '', album: '' };
  const lines = text.split(/\r?\n/);
  for (const line of lines) {
    const idx = line.indexOf('=');
    if (idx <= 0) continue;
    const key = line.slice(0, idx).trim().toLowerCase();
    const val = line.slice(idx + 1).replace(/\\([=;#\\\n])/g, '$1');
    if (key === 'title') result.title = val;
    if (key === 'artist') result.artist = val;
    if (key === 'album') result.album = val;
  }
  return result;
}

function parseLogInfo(logs, fileName) {
  const joined = logs.join('\n');
  let durationMs = 0;
  let bitrateKbps = 0;
  let isVideo = false;
  let videoWidth = 0;
  let videoHeight = 0;

  const durMatch = joined.match(/Duration:\s*(\d+):(\d+):(\d+(?:\.\d+)?)/);
  if (durMatch) {
    const h = parseInt(durMatch[1], 10);
    const m = parseInt(durMatch[2], 10);
    const s = parseFloat(durMatch[3]);
    durationMs = Math.round(((h * 3600) + (m * 60) + s) * 1000);
  }

  const brMatch = joined.match(/bitrate:\s*(\d+)\s*kb\/s/);
  if (brMatch) {
    bitrateKbps = parseInt(brMatch[1], 10);
  }

  for (const line of logs) {
    if (line.includes('Stream #') && line.includes('Video:') && !line.includes('(attached pic)')) {
      isVideo = true;
      const dimMatch = line.match(/,\s*(\d{2,5})x(\d{2,5})(?:[\s,\[]|$)/);
      if (dimMatch) {
        videoWidth = parseInt(dimMatch[1], 10);
        videoHeight = parseInt(dimMatch[2], 10);
      }
      break;
    }
  }

  const ext = (fileName.split('.').pop() || '').toUpperCase();
  const formatName = ['MP3', 'M4A', 'FLAC', 'MP4', 'MKV'].includes(ext) ? ext : 'MEDIA';

  return { formatName, isVideo, durationMs, bitrateKbps, videoWidth, videoHeight };
}

function guessCoverMime(bytes) {
  if (bytes && bytes.length >= 8) {
    if (bytes[0] === 0x89 && bytes[1] === 0x50 && bytes[2] === 0x4E && bytes[3] === 0x47) {
      return 'image/png';
    }
    if (bytes[0] === 0xFF && bytes[1] === 0xD8 && bytes[2] === 0xFF) {
      return 'image/jpeg';
    }
  }
  return 'image/jpeg';
}

async function handleProbe({ id, fileName, bytes }) {
  const ffmpeg = await ensureCore();
  const inPath = `/in_${id}_${fileName.replace(/[^\w.\-]/g, '_')}`;
  const metaPath = `/meta_${id}.txt`;
  const coverOut = `/cover_${id}`;

  ffmpeg.FS.writeFile(inPath, new Uint8Array(bytes));
  try {
    execFFmpeg(ffmpeg, ['-i', inPath, '-f', 'ffmetadata', '-y', metaPath]);
    const info = parseLogInfo(logBuffer, fileName);

    let meta = { title: '', artist: '', album: '' };
    try {
      const rawMeta = ffmpeg.FS.readFile(metaPath, { encoding: 'utf8' });
      meta = parseFFMetadata(rawMeta);
    } catch (_) {}

    let coverBytes = null;
    let coverMime = '';
    const ext = (fileName.split('.').pop() || '').toLowerCase();

    if (ext === 'mkv') {
      safeUnlink(ffmpeg.FS, coverOut);
      execFFmpeg(ffmpeg, ['-dump_attachment:t:0', coverOut, '-i', inPath]);
      try {
        coverBytes = ffmpeg.FS.readFile(coverOut);
        coverMime = guessCoverMime(coverBytes);
      } catch (_) {}
    } else {
      for (const line of logBuffer) {
        if (line.includes('(attached pic)')) {
          const isPng = line.toLowerCase().includes('png');
          const cPath = `${coverOut}.${isPng ? 'png' : 'jpg'}`;
          safeUnlink(ffmpeg.FS, cPath);
          const rc = execFFmpeg(ffmpeg, ['-i', inPath, '-an', '-vcodec', 'copy', '-y', cPath]);
          if (rc === 0) {
            try {
              coverBytes = ffmpeg.FS.readFile(cPath);
              coverMime = isPng ? 'image/png' : 'image/jpeg';
            } catch (_) {}
          }
          safeUnlink(ffmpeg.FS, cPath);
          break;
        }
      }
    }

    const payload = {
      type: 'result',
      id,
      data: {
        ...info,
        ...meta,
        coverBytes: coverBytes ? coverBytes.buffer : null,
        coverMime,
      },
    };
    const transfer = coverBytes ? [coverBytes.buffer] : [];
    self.postMessage(payload, transfer);
  } finally {
    safeUnlink(ffmpeg.FS, inPath);
    safeUnlink(ffmpeg.FS, metaPath);
    safeUnlink(ffmpeg.FS, coverOut);
  }
}

async function handleCaptureFrame({ id, fileName, bytes, timestampMs, maxWidth }) {
  const ffmpeg = await ensureCore();
  if (cancelledJobs.has(id)) {
    throw new Error('CANCELLED');
  }
  const inPath = `/cap_${id}_${fileName.replace(/[^\w.\-]/g, '_')}`;
  const outPath = `/frame_${id}.jpg`;

  ffmpeg.FS.writeFile(inPath, new Uint8Array(bytes));
  try {
    const sec = Math.max(0, timestampMs / 1000).toFixed(3);
    const args = ['-ss', sec, '-i', inPath, '-frames:v', '1'];
    if (maxWidth > 0) {
      args.push('-vf', `scale='min(${maxWidth},iw)':-2`);
    }
    args.push('-q:v', '3', '-y', outPath);

    const rc = execFFmpeg(ffmpeg, args);
    if (cancelledJobs.has(id)) {
      throw new Error('CANCELLED');
    }
    if (rc !== 0) {
      throw new Error('Failed to capture video frame');
    }
    const frameBytes = ffmpeg.FS.readFile(outPath);
    self.postMessage(
      {
        type: 'result',
        id,
        data: {
          bytes: frameBytes.buffer,
          mime: 'image/jpeg',
        },
      },
      [frameBytes.buffer]
    );
  } finally {
    safeUnlink(ffmpeg.FS, inPath);
    safeUnlink(ffmpeg.FS, outPath);
    cancelledJobs.delete(id);
  }
}

async function handleSave({
  id,
  fileName,
  bytes,
  title,
  artist,
  album,
  coverAction,
  coverBytes,
  coverMime,
}) {
  const ffmpeg = await ensureCore();
  if (cancelledJobs.has(id)) {
    throw new Error('CANCELLED');
  }

  const ext = (fileName.split('.').pop() || 'mp3').toLowerCase();
  const inPath = `/save_in_${id}.${ext}`;
  const outPath = `/save_out_${id}.${ext}`;
  const coverInPath = `/save_cov_${id}.${coverMime === 'image/png' ? 'png' : 'jpg'}`;

  ffmpeg.FS.writeFile(inPath, new Uint8Array(bytes));
  if (coverAction === 'replace' && coverBytes) {
    ffmpeg.FS.writeFile(coverInPath, new Uint8Array(coverBytes));
  }

  try {
    const args = ['-i', inPath];
    if (coverAction === 'replace' && coverBytes && ext !== 'mkv') {
      args.push('-i', coverInPath);
    }

    if (ext === 'mkv') {
      if (coverAction === 'keep') {
        args.push('-map', '0');
      } else {
        args.push('-map', '0:v?', '-map', '0:a?', '-map', '0:s?');
      }
      if (coverAction === 'replace' && coverBytes) {
        const mime = coverMime || 'image/jpeg';
        const fname = mime === 'image/png' ? 'cover.png' : 'cover.jpg';
        args.push('-attach', coverInPath, '-metadata:s:t', `mimetype=${mime}`, '-metadata:s:t', `filename=${fname}`);
      }
    } else if (coverAction === 'keep') {
      args.push('-map', '0');
    } else if (coverAction === 'delete') {
      args.push('-map', '0:a?');
      // Include primary video stream only if it is not attached_pic (checked via probe)
      args.push('-map', '0:v?');
      if (ext === 'mp3' || ext === 'flac' || ext === 'm4a') {
        args.length = 0;
        args.push('-i', inPath, '-map', '0:a');
      }
    } else if (coverAction === 'replace' && coverBytes) {
      if (ext === 'mp3' || ext === 'flac' || ext === 'm4a') {
        args.push('-map', '0:a', '-map', '1:v');
      } else {
        args.push('-map', '0:a?', '-map', '0:v:0?', '-map', '1:v');
      }
      args.push('-disposition:v:0', 'attached_pic');
    }

    args.push('-c', 'copy');
    if (ext === 'mp3') {
      args.push('-id3v2_version', '3');
    }
    args.push('-metadata', `title=${title || ''}`);
    args.push('-metadata', `artist=${artist || ''}`);
    args.push('-metadata', `album=${album || ''}`);
    args.push('-y', outPath);

    currentJobId = id;
    const rc = execFFmpeg(ffmpeg, args, (progress) => {
      self.postMessage({ type: 'progress', id, progress });
    });
    currentJobId = null;

    if (cancelledJobs.has(id)) {
      throw new Error('CANCELLED');
    }
    if (rc !== 0) {
      throw new Error(`ffmpeg exited with code ${rc}`);
    }

    const outBytes = ffmpeg.FS.readFile(outPath);
    self.postMessage(
      {
        type: 'result',
        id,
        data: {
          bytes: outBytes.buffer,
        },
      },
      [outBytes.buffer]
    );
  } finally {
    currentJobId = null;
    safeUnlink(ffmpeg.FS, inPath);
    safeUnlink(ffmpeg.FS, outPath);
    safeUnlink(ffmpeg.FS, coverInPath);
    cancelledJobs.delete(id);
  }
}

function computeLaqtatTimestamps(durationMs, count, seed) {
  const n = Math.max(1, count);
  if (durationMs <= 0) return new Array(n).fill(0);
  const step = durationMs / (n + 1);
  const out = [];
  for (let i = 0; i < n; i++) {
    const base = step * (i + 1);
    let ts = base;
    if (seed > 0) {
      const h = ((seed * 2654435761) ^ ((i + 1) * 2246822519)) >>> 0;
      const offsetFrac = ((h % 65) - 32) / 100;
      ts = base + step * offsetFrac;
    }
    out.push(Math.max(0, Math.min(Math.round(ts), Math.max(0, durationMs - 50))));
  }
  return out;
}

async function handleExtractLaqtat({ id, fileName, bytes, count, highQuality, seed }) {
  const ffmpeg = await ensureCore();
  if (cancelledJobs.has(id)) {
    throw new Error('CANCELLED');
  }
  const inPath = `/laqtat_in_${id}_${fileName.replace(/[^\w.\-]/g, '_')}`;
  ffmpeg.FS.writeFile(inPath, new Uint8Array(bytes));

  try {
    execFFmpeg(ffmpeg, ['-i', inPath]);
    const info = parseLogInfo(logBuffer, fileName);
    if (!info.isVideo) {
      throw new Error('Selected file does not contain a video stream');
    }

    const timestamps = computeLaqtatTimestamps(info.durationMs, count, seed);
    const maxWidth = highQuality ? 960 : 480;
    const frames = [];
    const transfer = [];

    currentJobId = id;
    for (let i = 0; i < timestamps.length; i++) {
      if (cancelledJobs.has(id)) {
        throw new Error('CANCELLED');
      }
      const tsMs = timestamps[i];
      const sec = Math.max(0, tsMs / 1000).toFixed(3);
      const outPath = `/laqtat_tile_${id}_${i}.jpg`;
      safeUnlink(ffmpeg.FS, outPath);

      const rc = execFFmpeg(ffmpeg, [
        '-ss', sec,
        '-i', inPath,
        '-frames:v', '1',
        '-vf', `scale='min(${maxWidth},iw)':-2`,
        '-q:v', highQuality ? '2' : '4',
        '-y', outPath,
      ]);
      if (rc !== 0) {
        safeUnlink(ffmpeg.FS, outPath);
        throw new Error(`Failed to extract frame ${i + 1}`);
      }
      const tileBytes = ffmpeg.FS.readFile(outPath);
      safeUnlink(ffmpeg.FS, outPath);
      frames.push({
        timestampMs: tsMs,
        bytes: tileBytes.buffer,
      });
      transfer.push(tileBytes.buffer);
      self.postMessage({
        type: 'progress',
        id,
        progress: (i + 1) / timestamps.length,
      });
    }

    self.postMessage(
      {
        type: 'result',
        id,
        data: {
          durationMs: info.durationMs,
          videoWidth: info.videoWidth,
          videoHeight: info.videoHeight,
          frames,
        },
      },
      transfer
    );
  } finally {
    currentJobId = null;
    safeUnlink(ffmpeg.FS, inPath);
    cancelledJobs.delete(id);
  }
}

function parseCompareVideoInfo(logs, fileName, fileSizeBytes) {
  const base = parseLogInfo(logs, fileName);
  let codecName = 'VIDEO';
  let fps = 0;

  for (const line of logs) {
    if (line.includes('Stream #') && line.includes('Video:') && !line.includes('(attached pic)')) {
      const codecMatch = line.match(/Video:\s*([a-zA-Z0-9_]+)/);
      if (codecMatch) {
        const raw = codecMatch[1].toLowerCase();
        if (raw === 'h264') codecName = 'H.264';
        else if (raw === 'hevc' || raw === 'h265') codecName = 'H.265';
        else if (raw === 'vp9') codecName = 'VP9';
        else if (raw === 'vp8') codecName = 'VP8';
        else if (raw === 'av1') codecName = 'AV1';
        else if (raw === 'mpeg4') codecName = 'MPEG-4';
        else codecName = raw.toUpperCase();
      }
      const fpsMatch = line.match(/(\d+(?:\.\d+)?)\s*fps/);
      if (fpsMatch) {
        fps = parseFloat(fpsMatch[1]);
      }
      break;
    }
  }

  let bitrateKbps = base.bitrateKbps;
  if (bitrateKbps === 0 && base.durationMs > 0 && fileSizeBytes > 0) {
    bitrateKbps = Math.round((fileSizeBytes * 8) / base.durationMs);
  }

  return {
    codecName,
    width: base.videoWidth,
    height: base.videoHeight,
    fps,
    bitrateKbps,
    durationMs: base.durationMs,
    fileSizeBytes,
  };
}

async function handleProbeCompareVideo({ id, fileName, bytes }) {
  const ffmpeg = await ensureCore();
  const inPath = `/cmp_probe_${id}_${fileName.replace(/[^\w.\-]/g, '_')}`;
  ffmpeg.FS.writeFile(inPath, new Uint8Array(bytes));
  try {
    execFFmpeg(ffmpeg, ['-i', inPath]);
    const info = parseCompareVideoInfo(logBuffer, fileName, bytes.byteLength);
    if (info.width <= 0 || info.height <= 0) {
      throw new Error('No video stream found');
    }
    self.postMessage({ type: 'result', id, data: info });
  } finally {
    safeUnlink(ffmpeg.FS, inPath);
  }
}

async function handleSampleCompare({ id, fileName, bytes, timestampsMs, previewMaxWidth }) {
  const ffmpeg = await ensureCore();
  if (cancelledJobs.has(id)) {
    throw new Error('CANCELLED');
  }
  const inPath = `/cmp_in_${id}_${fileName.replace(/[^\w.\-]/g, '_')}`;
  ffmpeg.FS.writeFile(inPath, new Uint8Array(bytes));

  try {
    const samples = [];
    const transfer = [];
    currentJobId = id;

    for (let i = 0; i < timestampsMs.length; i++) {
      if (cancelledJobs.has(id)) {
        throw new Error('CANCELLED');
      }
      const sec = Math.max(0, timestampsMs[i] / 1000).toFixed(3);
      const previewPath = `/cmp_prev_${id}_${i}.jpg`;
      const grayPath = `/cmp_gray_${id}_${i}.png`;
      safeUnlink(ffmpeg.FS, previewPath);
      safeUnlink(ffmpeg.FS, grayPath);

      const rcPrev = execFFmpeg(ffmpeg, [
        '-ss', sec,
        '-i', inPath,
        '-frames:v', '1',
        '-vf', `scale='min(${previewMaxWidth || 1280},iw)':-2`,
        '-q:v', '2',
        '-y', previewPath,
      ]);
      if (rcPrev !== 0) {
        throw new Error(`Failed sampling frame ${i + 1}`);
      }

      const rcGray = execFFmpeg(ffmpeg, [
        '-ss', sec,
        '-i', inPath,
        '-frames:v', '1',
        '-pix_fmt', 'gray',
        '-y', grayPath,
      ]);
      if (rcGray !== 0) {
        throw new Error(`Failed sampling luma frame ${i + 1}`);
      }

      const prevBytes = ffmpeg.FS.readFile(previewPath);
      const grayBytes = ffmpeg.FS.readFile(grayPath);
      safeUnlink(ffmpeg.FS, previewPath);
      safeUnlink(ffmpeg.FS, grayPath);

      samples.push({
        previewBytes: prevBytes.buffer,
        grayPngBytes: grayBytes.buffer,
      });
      transfer.push(prevBytes.buffer, grayBytes.buffer);

      self.postMessage({
        type: 'progress',
        id,
        progress: (i + 1) / timestampsMs.length,
      });
    }

    self.postMessage({ type: 'result', id, data: { samples } }, transfer);
  } finally {
    currentJobId = null;
    safeUnlink(ffmpeg.FS, inPath);
    cancelledJobs.delete(id);
  }
}

async function handleLosslessTrim(msg) {
  const { id, fileName, fileBytes, startMs, endMs } = msg;
  const ffmpeg = await ensureCore();
  const ext = (fileName.includes('.') ? fileName.split('.').pop() : 'mp4').toLowerCase();
  const inPath = `trim_in_${id}.${ext}`;
  const outPath = `trim_out_${id}.${ext}`;
  currentJobId = id;
  try {
    ffmpeg.FS.writeFile(inPath, new Uint8Array(fileBytes));
    const startSec = (Math.max(0, startMs) / 1000).toFixed(3);
    const durSec = (Math.max(100, endMs - startMs) / 1000).toFixed(3);
    activeProgressCb = (p) => self.postMessage({ type: 'progress', id, progress: p });
    ffmpeg.exec('-y', '-ss', startSec, '-i', inPath, '-t', durSec, '-c', 'copy', outPath);
    const out = ffmpeg.FS.readFile(outPath);
    const buf = out.buffer.slice(out.byteOffset, out.byteOffset + out.byteLength);
    self.postMessage({ type: 'result', id, data: { bytes: buf } }, [buf]);
  } finally {
    activeProgressCb = null;
    currentJobId = null;
    safeUnlink(ffmpeg.FS, inPath);
    safeUnlink(ffmpeg.FS, outPath);
  }
}

async function handleStripMetadata(msg) {
  const { id, fileName, fileBytes } = msg;
  const ffmpeg = await ensureCore();
  const ext = (fileName.includes('.') ? fileName.split('.').pop() : 'mp4').toLowerCase();
  const inPath = `meta_in_${id}.${ext}`;
  const outPath = `meta_out_${id}.${ext}`;
  currentJobId = id;
  try {
    ffmpeg.FS.writeFile(inPath, new Uint8Array(fileBytes));
    ffmpeg.exec('-y', '-i', inPath, '-map_metadata', '-1', '-c', 'copy', outPath);
    const out = ffmpeg.FS.readFile(outPath);
    const buf = out.buffer.slice(out.byteOffset, out.byteOffset + out.byteLength);
    self.postMessage({ type: 'result', id, data: { bytes: buf } }, [buf]);
  } finally {
    currentJobId = null;
    safeUnlink(ffmpeg.FS, inPath);
    safeUnlink(ffmpeg.FS, outPath);
  }
}

self.onmessage = async (event) => {
  const msg = event.data;
  if (!msg || !msg.type) return;

  if (msg.type === 'cancel') {
    cancelledJobs.add(msg.id);
    if (currentJobId === msg.id) {
      self.postMessage({ type: 'error', id: msg.id, error: 'CANCELLED' });
    }
    return;
  }

  try {
    if (msg.type === 'probe') {
      await handleProbe(msg);
    } else if (msg.type === 'captureFrame') {
      await handleCaptureFrame(msg);
    } else if (msg.type === 'save') {
      await handleSave(msg);
    } else if (msg.type === 'extractLaqtat') {
      await handleExtractLaqtat(msg);
    } else if (msg.type === 'probeCompareVideo') {
      await handleProbeCompareVideo(msg);
    } else if (msg.type === 'sampleCompare') {
      await handleSampleCompare(msg);
    } else if (msg.type === 'losslessTrim') {
      await handleLosslessTrim(msg);
    } else if (msg.type === 'stripMetadata') {
      await handleStripMetadata(msg);
    }
  } catch (err) {
    self.postMessage({
      type: 'error',
      id: msg.id,
      error: err && err.message ? err.message : String(err),
    });
  }
};
