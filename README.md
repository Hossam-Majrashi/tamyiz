<div align="center">
  <img src="assets/icon.svg" alt="tamyiz Icon" width="84" height="84" />
  <h1>تمييز — tamyiz</h1>
  <p dir="rtl">
    <strong>استوديو وسائط وملفات محلي متكامل يضم 14 أداة (مقارنة الجودة، تشغيل فيديوهين، مقارنة صورتين، لقطات، قص سريع، محرر الأغلفة، بيانات الخصوصية، سلامة الوسائط، البحث الشامل، تسمية ذكية، كشف التكرار، تشابه بصري، مقارنة مجلدين، محلل المساحة) بدون رفع أي بيانات.</strong>
  </p>
  <p>
    <strong>Privacy-first local media &amp; file studio uniting 14 tools (Video Quality Compare, Dual Sync Player, Image Compare, Laqtat, Lossless Trim, Cover Editor, Privacy Metadata Cleaner, Media Health, Deep Search, Smart Batch Rename, Duplicates Finder, Visual Similarity, Folder Diff, and Space Lens).</strong>
  </p>
  <br />
  <img src="assets/screenshots/home-desktop.png" alt="tamyiz Desktop Home" width="880" />
</div>

---

<div dir="rtl">

## العربية

### نبذة عن المشروع

**تمييز (tamyiz)** تطبيق وسائط متعدد المنصات مبني بتقنيات **Flutter** و **Riverpod**، ويعتمد على محرك معالجة مشترك بلغة **Rust** عبر `flutter_rust_bridge` ومكتبات **FFmpeg (LGPL)** على سطح المكتب والهاتف، و **ffmpeg.wasm** داخل **Web Worker** على الويب. يعمل التطبيق بالكامل محلياً عبر منتقي ملفات النظام دون أذونات تخزين، مع معالجة في الخلفية ودعم التقدم والإلغاء.

### الوظائف الأساسية

- **مقارنة الجودة (Video Quality Compare):** فحص فيديوهين في اللحظات نفسها وقياس الحدة (Laplacian)، والتكتل (8×8 Blocking)، والدقة الفعلية وكشف الترقية الوهمية (Upscaling)، ومعدل البت والترميز وFPS، مع حكم نهائي ونسبة ثقة وأهم 3 أسباب رقمية، إضافةً لمعاينة بصرية بأربعة أوضاع (`جنباً لجنب`، `سلايدر`، `تبديل A/B`، `خريطة الفرق`) وتكبير متزامن ببكسلات حقيقية فوق `2x`.
- **تشغيل فيديوهين (Dual Player):** تشغيل فيديوهين معاً في شاشة مقسومة نصفين (`50/50`) مع عرض اسم كل فيديو في الأعلى وشريط تمرير موحد يتنقل في الاثنين معاً، وزر `Space` لتشغيل أو إيقاف الاثنين في نفس اللحظة.
- **لقطات (Laqtat):** استخراج 4 أو 8 أو 16 لقطة متباعدة بانتظام مع الطوابع الزمنية وعرضها في شبكة قابلة لإعادة التوليد (`R`) مع اختيار الجودة وتصديرها في صورة واحدة (`PNG` أو `JPG`).
- **محرر الأغلفة (Cover Editor):** استعراض صورة الغلاف وتبديل وضع العرض (احتواء كامل / ملء الإطار)، واختيار غلاف جديد أو تنزيله أو حذفه، وتعديل حقول `Title` و`Artist` و`Album` والحفظ بدون إعادة ترميز لملفات الصوت والفيديو (`MP3`, `M4A`, `FLAC`, `MP4`, `MKV`)، مع التقاط إطار مباشر من الفيديو كغلاف.
- **البحث الشامل (Deep Search):** اختيار مجلد والبحث داخله في أسماء المجلدات وأسماء الملفات ومحتوى الملفات بمختلف صيغها، مع مطابقة ذكية للعربية (توحيد `أ/إ/آ` مع `ا` و`ة` مع `ه` وتجاهل التشكيل)، وإمكانية فتح موقع المجلد بالنقر المزدوج.
- **كشف التكرار (Duplicates Finder):** فحص مجلد لكشف الفيديوهات والصور والملفات المتكررة عبر مقارنة الحجم وبصمة `SHA-256` مع حساب المساحة المهدورة وإمكانية فتح الموقع بالنقر المزدوج أو حذف النسخ الزائدة بتأكيد.
- **مقارنة صورتين (Image Compare):** مقارنة بصرية بين صورتين بأوضاع السحب وجنباً لجنب و`A/B` وخريطة الفروقات مع قياس `PSNR` و`SSIM` والتكبير الحقيقي بالبكسل.
- **قص سريع (Lossless Trim):** معاينة إطارَي البداية والنهاية وقص الفيديو فوراً بنسخ الحزم (`Stream Copy`) بدون إعادة ترميز أو فقد جودة.
- **بيانات الخصوصية (Metadata Cleaner):** فحص وسوم `EXIF` و`GPS` والكاميرا والوسائط ومسحها بنقرة واحدة بدون المساس بالجودة.
- **سلامة الوسائط (Media Health):** فحص مجلدات الفيديو والصور لاكتشاف الملفات المعطوبة أو المقطوعة أو التي يخالف امتدادها نوعها الفعلي.
- **تسمية ذكية (Batch Smart Rename):** إعادة تسمية الملفات بالجملة بقوالب ديناميكية (`{name}`, `{n}`, `{res}`) وتوحيد عربي ومعاينة فورية مع تراجع بنقرة واحدة.
- **تشابه بصري (Visual Similarity):** بصمة `dHash` لاكتشاف الصور والفيديوهات المتشابهة رغم اختلاف الدقة أو الصيغة مع فتح مباشر في مقارنة الجودة وتشغيل فيديوهين.
- **مقارنة مجلدين (Folder Diff):** مقارنة مجلدين بالمسار والحجم وبصمة `SHA-256` لعرض الناقص والمعدل والمتطابق حتى عند إعادة التسمية.
- **محلل المساحة (Space Lens):** تفصيل استهلاك المساحة حسب المجلدات والأنواع مع قائمة أكبر الملفات لسهولة التنظيف.
- **واجهة ثنائية اللغة (عربي / إنجليزي):** تبديل مباشر من الإعدادات بين العربية (`RTL`) والإنجليزية (`LTR`) مع وضع داكن موحد.
- **خصوصية كاملة 100%:** جميع العمليات محلية عبر منتقي ملفات النظام دون أي رفع أو أذونات تخزين.

### المنصات المدعومة

- **Linux** (`tar.gz`, `.deb`, `.rpm`, `.pkg.tar.zst`, `.AppImage`)
- **Android** (`arm64-v8a`, `armeabi-v7a`, `x86`, `x86_64` بمحاذاة صفحات 16KB)
- **Windows** & **macOS** & **iOS**
- **Web** (`WebAssembly` / `Web Worker`)

### لقطات من التطبيق

<table>
  <tr>
    <td align="center"><b>مقارنة الجودة والمعاينة البصرية</b><br /><img src="assets/screenshots/compare-desktop.png" alt="Quality Compare" width="430" /></td>
    <td align="center"><b>تشغيل فيديوهين متزامن (50/50)</b><br /><img src="assets/screenshots/dual-player.png" alt="Dual Sync Player" width="430" /></td>
  </tr>
  <tr>
    <td align="center"><b>البحث الشامل وتوحيد الحروف العربية</b><br /><img src="assets/screenshots/deep-search.png" alt="Deep Search" width="430" /></td>
    <td align="center"><b>كشف التكرار وحساب المساحة المهدرة</b><br /><img src="assets/screenshots/duplicates.png" alt="Duplicates Finder" width="430" /></td>
  </tr>
  <tr>
    <td align="center"><b>محلل المساحة والملفات الضخمة</b><br /><img src="assets/screenshots/space-analyzer.png" alt="Space Analyzer" width="430" /></td>
    <td align="center"><b>واجهة الجوال المتجاوبة (RTL)</b><br /><img src="assets/screenshots/home-mobile.png" alt="Mobile UI" width="210" /></td>
  </tr>
</table>

### التطوير والبناء وتوليد حزم لينكس

```bash
# جلب اعتمادات Flutter
flutter pub get

# تشغيل اختبارات محرك Rust و FFmpeg
cd rust && cargo test -- --nocapture && cd ..

# فحص الكود وتشغيل اختبارات Flutter
flutter analyze && flutter test

# بناء نسخة لينكس النهائية
flutter build linux --release

# توليد حزم لينكس محلياً (.tar.gz / .deb / .rpm / .pkg.tar.zst / .AppImage)
./scripts/build_linux_packages.sh

# بناء نسخ الويب وأندرويد
flutter build web
flutter build apk --debug
```

</div>

---

## English

### Overview

**tamyiz (تمييز)** is a cross-platform local media studio built with **Flutter** and **Riverpod**, powered by a shared **Rust** native engine via `flutter_rust_bridge` and **FFmpeg (LGPL)** on Desktop and Mobile, plus **ffmpeg.wasm** inside a **Web Worker** on the Web. Every workflow stays 100% on-device through system file pickers with no storage permissions, running heavy work off the UI thread with progress reporting and cancellation.

### Features

- **Video Quality Compare:** Samples matching timestamps across two videos to evaluate luma sharpness, 8×8 compression blocking, effective vs. upscaled resolution, bitrate, codec, and FPS—delivering a weighted verdict with 3 numeric reasons, metrics table, and a 4-mode visual inspector (Side-by-Side, Wipe Slider, A/B Toggle, Diff Heatmap) with synced zoom/pan and `FilterQuality.none` above `2x`.
- **Dual Sync Player:** Plays two videos side-by-side in a 50/50 split with each filename shown above its pane, one unified scrub/seek bar moving both videos together, and Spacebar play/pause toggling both simultaneously.
- **Laqtat (Contact Sheet):** Extracts 4, 8, or 16 evenly spaced frames with timestamps, lets you switch grid quality or regenerate (`R`), and exports the contact sheet as a single `PNG` or `JPG` image.
- **Cover Editor:** Inspects, replaces, downloads, or removes cover art (with Contain/Fill preview), edits `Title`, `Artist`, and `Album` metadata, and writes changes without re-encoding for `MP3`, `M4A`, `FLAC`, `MP4`, and `MKV` files—including a frame-capture slider for video files.
- **Deep Search:** Pick a folder and search recursively across folder names, filenames, and file contents with smart Arabic normalization (`أ/إ/آ → ا`, `ة → ه`, diacritic stripping), category filters, and double-click to open the containing folder.
- **Duplicates Finder:** Scans folders for exact duplicate videos, images, and files using file size + SHA-256 hashing, shows wasted space, supports category filtering, double-click to open location, and safe duplicate removal.
- **Image Compare:** Pixel-accurate inspection with Wipe Slider, Side-by-Side, A/B Toggle, Diff Heatmap, PSNR/SSIM metrics, and crisp zoom (`FilterQuality.none` above 2x).
- **Lossless Trim:** Start/end frame preview sliders and instant packet stream-copy video trimming without re-encoding.
- **Privacy Metadata Cleaner:** Inspects EXIF/GPS/camera/stream metadata tags and strips private tags without touching media quality.
- **Media Health Checker:** Audits folders to catch unreadable, truncated, or extension-mismatched video, audio, and image files.
- **Smart Batch Rename:** Bulk renames files with templates (`{name}`, `{n}`, `{res}`), Arabic normalization, live collision-checked previews, and one-click Undo.
- **Visual Similarity (dHash):** Finds similar videos/images across resolutions and formats, with direct handoff into Quality Compare and Dual Sync Player.
- **Folder Diff:** Compares two folders by path, size, and SHA-256 hash—detecting missing, modified, and moved/renamed-identical files.
- **Space Analyzer:** Breaks down subfolder sizes, media type distribution bars, and largest files with quick open/delete controls.
- **Bilingual UI (AR / EN):** Instant toggle in Settings between Arabic (`RTL`) and English (`LTR`) in a focused dark workspace.
- **100% Local & Private:** Uses system file pickers with zero storage permissions and zero external uploads.

### Supported Platforms

- **Linux** (`tar.gz`, `.deb`, `.rpm`, `.pkg.tar.zst`, `.AppImage`)
- **Android** (`arm64-v8a`, `armeabi-v7a`, `x86`, `x86_64`, 16KB ELF page-aligned)
- **Windows**, **macOS**, **iOS**
- **Web** (`WebAssembly` / `Web Worker`)

### Screenshots

<table>
  <tr>
    <td align="center"><b>Video Quality Compare &amp; Wipe Inspector</b><br /><img src="assets/screenshots/compare-desktop.png" alt="Quality Compare" width="430" /></td>
    <td align="center"><b>Dual Sync Video Player (50/50 Split)</b><br /><img src="assets/screenshots/dual-player.png" alt="Dual Sync Player" width="430" /></td>
  </tr>
  <tr>
    <td align="center"><b>Deep Search (Arabic Normalization)</b><br /><img src="assets/screenshots/deep-search.png" alt="Deep Search" width="430" /></td>
    <td align="center"><b>Duplicates Finder (SHA-256)</b><br /><img src="assets/screenshots/duplicates.png" alt="Duplicates Finder" width="430" /></td>
  </tr>
  <tr>
    <td align="center"><b>Space Analyzer &amp; Largest Files</b><br /><img src="assets/screenshots/space-analyzer.png" alt="Space Analyzer" width="430" /></td>
    <td align="center"><b>Responsive Mobile Shell</b><br /><img src="assets/screenshots/home-mobile.png" alt="Mobile UI" width="210" /></td>
  </tr>
</table>

### Development & Linux Packaging

```bash
# Install Flutter dependencies
flutter pub get

# Run Rust + FFmpeg unit tests
cd rust && cargo test -- --nocapture && cd ..

# Analyze & run Flutter tests
flutter analyze && flutter test

# Build Linux release bundle
flutter build linux --release

# Build local Linux packages (.tar.gz / .deb / .rpm / .pkg.tar.zst / .AppImage)
./scripts/build_linux_packages.sh

# Build Web & Android targets
flutter build web
flutter build apk --debug
```

---

## المطور / Developer

- **الاسم / Name:** حسام حسن مجرشي
- **البريد / Email:** [Hossam.Majrashi@gmail.com](mailto:Hossam.Majrashi@gmail.com)
- **الموقع / Website:** [https://hossam-majrashi.github.io/Works/](https://hossam-majrashi.github.io/Works/)

## License

[MIT License](LICENSE)
