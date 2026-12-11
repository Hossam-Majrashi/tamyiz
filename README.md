<div align="center">
  <img src="assets/icon.svg" alt="tamyiz Icon" width="84" height="84" />
  <h1>تمييز — tamyiz</h1>
  <p dir="rtl">
    <strong>استوديو وسائط وملفات محلي يجمع مقارنة جودة الفيديو، والتشغيل المتزامن لفيديوهين، واستخراج اللقطات، ومحرر الأغلفة، والبحث الشامل، وكشف الملفات المتكررة بدون رفع أي بيانات.</strong>
  </p>
  <p>
    <strong>Privacy-first local media &amp; file studio uniting Video Quality Compare, Dual Sync Player, Laqtat Frame Grid, Cover Editor, Arabic-normalized Deep Search, and Duplicate Finder.</strong>
  </p>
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
- **واجهة ثنائية اللغة (عربي / إنجليزي):** تبديل مباشر من الإعدادات بين العربية (`RTL`) والإنجليزية (`LTR`) مع وضع داكن موحد.
- **خصوصية كاملة 100%:** جميع العمليات محلية عبر منتقي ملفات النظام دون أي رفع أو أذونات تخزين.

### المنصات المدعومة

- **Linux** (`tar.gz`, `.deb`, `.rpm`, `.pkg.tar.zst`, `.AppImage`)
- **Android** (`arm64-v8a`, `armeabi-v7a`, `x86`, `x86_64` بمحاذاة صفحات 16KB)
- **Windows** & **macOS** & **iOS**
- **Web** (`WebAssembly` / `Web Worker`)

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
- **Bilingual UI (AR / EN):** Instant toggle in Settings between Arabic (`RTL`) and English (`LTR`) in a focused dark workspace.
- **100% Local & Private:** Uses system file pickers with zero storage permissions and zero external uploads.

### Supported Platforms

- **Linux** (`tar.gz`, `.deb`, `.rpm`, `.pkg.tar.zst`, `.AppImage`)
- **Android** (`arm64-v8a`, `armeabi-v7a`, `x86`, `x86_64`, 16KB ELF page-aligned)
- **Windows**, **macOS**, **iOS**
- **Web** (`WebAssembly` / `Web Worker`)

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
