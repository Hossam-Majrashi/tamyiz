import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Supported UI languages for the Tamyiz application.
enum AppLanguage {
  ar('ar', 'العربية', true),
  en('en', 'English', false);

  const AppLanguage(this.code, this.displayLabel, this.isRtl);
  final String code;
  final String displayLabel;
  final bool isRtl;
}

/// Manages active application UI language and syncs static localization lookup.
class AppLanguageNotifier extends Notifier<AppLanguage> {
  @override
  AppLanguage build() {
    AppStrings.language = AppLanguage.ar;
    return AppLanguage.ar;
  }

  void setLanguage(AppLanguage language) {
    if (state == language && AppStrings.language == language) {
      return;
    }
    AppStrings.language = language;
    state = language;
  }
}

final languageProvider = NotifierProvider<AppLanguageNotifier, AppLanguage>(
  AppLanguageNotifier.new,
);

/// Centralized bilingual (Arabic RTL / English LTR) strings for Tamyiz.
abstract final class AppStrings {
  static AppLanguage language = AppLanguage.ar;

  static bool get isEnglish => language == AppLanguage.en;

  // Brand & Developer (Developer name is identical across all languages)
  static String get appName => isEnglish ? 'tamyiz' : 'تمييز';
  static const String appLatinName = 'tamyiz';
  static String get appWindowTitle => 'تمييز — tamyiz';

  static const String developerName = 'حسام حسن مجرشي';
  static const String developerEmail = 'Hossam.Majrashi@gmail.com';
  static const String developerWebsite =
      'https://hossam-majrashi.github.io/Works/';

  // Navigation
  static String get navHome => isEnglish ? 'Home' : 'الرئيسية';
  static String get navToolsSection => isEnglish ? 'Tools' : 'الأدوات';
  static String get navCompareFull =>
      isEnglish ? 'Quality Compare' : 'مقارنة الجودة';
  static String get navCompareShort => isEnglish ? 'Compare' : 'المقارنة';
  static String get navDualPlayerFull =>
      isEnglish ? 'Dual Player' : 'تشغيل فيديوهين';
  static String get navDualPlayerShort => isEnglish ? 'Dual' : 'فيديوهين';
  static String get navImageCompareFull =>
      isEnglish ? 'Image Compare' : 'مقارنة صورتين';
  static String get navImageCompareShort => isEnglish ? 'Images' : 'صورتين';
  static String get navLaqtat => isEnglish ? 'Laqtat' : 'لقطات';
  static String get navLosslessTrimFull =>
      isEnglish ? 'Lossless Trim' : 'قص سريع';
  static String get navLosslessTrimShort => isEnglish ? 'Trim' : 'قص سريع';
  static String get navCoverEditorFull =>
      isEnglish ? 'Cover Editor' : 'محرر الأغلفة';
  static String get navCoverEditorShort => isEnglish ? 'Covers' : 'الأغلفة';
  static String get navMetadataCleanerFull =>
      isEnglish ? 'Privacy Metadata' : 'بيانات الخصوصية';
  static String get navMetadataCleanerShort => isEnglish ? 'Privacy' : 'الخصوصية';
  static String get navMediaHealthFull =>
      isEnglish ? 'Media Health' : 'سلامة الوسائط';
  static String get navMediaHealthShort => isEnglish ? 'Health' : 'السلامة';
  static String get navDeepSearchFull =>
      isEnglish ? 'Deep Search' : 'البحث الشامل';
  static String get navDeepSearchShort => isEnglish ? 'Search' : 'البحث';
  static String get navBatchRenameFull =>
      isEnglish ? 'Smart Rename' : 'تسمية ذكية';
  static String get navBatchRenameShort => isEnglish ? 'Rename' : 'التسمية';
  static String get navDuplicatesFull =>
      isEnglish ? 'Duplicates' : 'كشف التكرار';
  static String get navDuplicatesShort => isEnglish ? 'Dups' : 'التكرار';
  static String get navVisualSimilarityFull =>
      isEnglish ? 'Visual Match' : 'تشابه بصري';
  static String get navVisualSimilarityShort => isEnglish ? 'Similar' : 'التشابه';
  static String get navFolderDiffFull =>
      isEnglish ? 'Folder Diff' : 'مقارنة مجلدين';
  static String get navFolderDiffShort => isEnglish ? 'Folders' : 'المجلدات';
  static String get navSpaceAnalyzerFull =>
      isEnglish ? 'Space Lens' : 'محلل المساحة';
  static String get navSpaceAnalyzerShort => isEnglish ? 'Space' : 'المساحة';
  static String get navSettings => isEnglish ? 'Settings' : 'الإعدادات';
  static String get backLabel => isEnglish ? 'Back' : 'رجوع';
  static String get openTool => isEnglish ? 'Open' : 'فتح';
  static String get deleteLabel => isEnglish ? 'Delete' : 'حذف';
  static String get cancelLabel => isEnglish ? 'Cancel' : 'إلغاء';

  // Home
  static String get homeTitle => isEnglish ? 'Choose a Tool' : 'اختر الأداة';
  static String get homeSubtitle => isEnglish
      ? 'Each tool is a full studio inside this same window.'
      : 'كل أداة تطبيق كامل، وتفتح هنا في نفس النافذة.';

  // Tool descriptions
  static String get compareDescription => isEnglish
      ? 'Compares two videos and identifies the better one by sharpness, blocking, and real resolution.'
      : 'يقارن فيديوهين ويحدد الأفضل بالحدة والتكتل والدقة الحقيقية.';
  static String get dualPlayerDescription => isEnglish
      ? 'Plays two videos side-by-side in a 50/50 split with one shared seek bar and Spacebar toggle.'
      : 'يشغل فيديوهين معاً في نصفين متزامنين بشريط تمرير واحد وزر مسافة.';
  static String get laqtatDescription => isEnglish
      ? 'Extracts 4, 8, or 16 frames from a video and stitches them into one image.'
      : 'يستخرج 4 أو 8 أو 16 لقطة من الفيديو ويجمعها في صورة واحدة.';
  static String get coverEditorDescription => isEnglish
      ? 'Edits metadata and cover art for audio & video files (MP3, M4A, FLAC, MP4, MKV).'
      : 'يعدل بيانات والغلاف لملفات الصوت والفيديو (MP3, M4A, FLAC, MP4, MKV).';
  static String get deepSearchDescription => isEnglish
      ? 'Searches folders, filenames, and file contents with smart Arabic normalization and double-click to open location.'
      : 'يبحث في المجلدات وأسماء الملفات ومحتواها مع توحيد الهمزات والتاء والهاء وفتح الموقع بنقرتين.';
  static String get duplicatesDescription => isEnglish
      ? 'Scans folders to detect exact duplicate videos, images, and files using size and SHA-256.'
      : 'يفحص المجلدات لكشف الفيديوهات والصور والملفات المتكررة ومساحتها المهدورة.';
  static String get imageCompareDescription => isEnglish
      ? 'Inspects two images with wipe slider, side-by-side view, diff heatmap, and pixel-level zoom.'
      : 'مقارنة بصرية بين صورتين بالسحب والتكبير وخريطة الفروقات قبل وبعد الضغط.';
  static String get losslessTrimDescription => isEnglish
      ? 'Cuts video clips cleanly without re-encoding using FFmpeg stream copy and frame previews.'
      : 'قص الفيديو فوراً بدون إعادة ترميز مع معاينة الإطارات وبأعلى سرعة.';
  static String get metadataCleanerDescription => isEnglish
      ? 'Inspects EXIF, GPS, camera, and stream metadata tags and strips private tags losslessly.'
      : 'يفحص بيانات EXIF والموقع GPS والكاميرا ويمسحها لحماية الخصوصية.';
  static String get mediaHealthDescription => isEnglish
      ? 'Scans folders to detect corrupted, truncated, or extension-mismatched media files.'
      : 'يفحص مجلدات الفيديو والصور لاكتشاف الملفات التالفة أو المقطوعة أو الخاطئة.';
  static String get batchRenameDescription => isEnglish
      ? 'Renames files in bulk using templates, resolution tags, Arabic normalization, and one-click undo.'
      : 'يعيد تسمية عشرات الملفات بالجملة مع قواعد ذكية وتوحيد عربي وتراجع.';
  static String get visualSimilarityDescription => isEnglish
      ? 'Finds visually similar images and videos across resolutions and formats via dHash fingerprints.'
      : 'يكشف الصور والفيديوهات المتشابهة بصرياً حتى لو اختلفت الدقة أو الصيغة.';
  static String get folderDiffDescription => isEnglish
      ? 'Compares two folders cleanly to highlight missing, modified, or renamed-identical files.'
      : 'يقارن مجلدين لإظهار الناقص والمعدل والمتطابق حتى عند اختلاف الأسماء.';
  static String get spaceAnalyzerDescription => isEnglish
      ? 'Breaks down folder sizes, file types, and largest media files for fast cleanup.'
      : 'يحلل أين تذهب المساحة ويرتب أكبر المجلدات والفيديوهات لتنظيف أسرع.';

  // Web privacy notice
  static String get webPrivacyNotice => isEnglish
      ? 'All analysis and processing run locally in your browser. Nothing is uploaded.'
      : 'التحليل والمعالجة تتم داخل المتصفح، ولا يُرفع أي ملف.';

  // Tool step-1 shell status
  static String get nextBuildNotice => isEnglish
      ? 'Ready in the application shell'
      : 'جاهز في الغلاف التنفيذي للتطبيق';

  // Settings
  static String get settingsTitle => isEnglish ? 'Settings' : 'الإعدادات';
  static String get settingsSubtitle => isEnglish
      ? 'Language preferences, local processing engine info, and developer details.'
      : 'إعدادات اللغة والتطبيق ومعلومات المحرك المحلي والخصوصية.';
  static String get settingsLanguageTitle => isEnglish ? 'Language' : 'اللغة';
  static String get settingsLanguageSubtitle => isEnglish
      ? 'Switch interface language and layout direction between Arabic (RTL) and English (LTR).'
      : 'تبديل لغة الواجهة واتجاه العرض بين العربية (RTL) والإنجليزية (LTR).';
  static String get settingsAppearanceTitle => isEnglish ? 'Appearance' : 'المظهر';
  static String get settingsAppearanceValue => isEnglish
      ? 'Dark theme only · English (LTR)'
      : 'الوضع الداكن فقط · العربية (RTL)';
  static String get settingsPrivacyTitle =>
      isEnglish ? 'Privacy & Files' : 'الخصوصية والملفات';
  static String get settingsPrivacyBody => isEnglish
      ? 'All processing runs locally on your device via system file pickers without storage permissions. No files are uploaded.'
      : 'تتم جميع العمليات محلياً على جهازك باستخدام منتقي ملفات النظام دون الحاجة لأذونات التخزين، ولا يُرفع أي ملف إلى خوادم خارجية.';
  static String get settingsEngineTitle =>
      isEnglish ? 'Processing Engine' : 'محرك المعالجة';
  static String get settingsEngineNative => isEnglish
      ? 'Shared Rust engine via flutter_rust_bridge with FFmpeg libraries (LGPL).'
      : 'محرك مشترك بلغة Rust عبر flutter_rust_bridge مع مكتبات FFmpeg (LGPL).';
  static String get settingsEngineWeb => isEnglish
      ? 'WebAssembly engine (ffmpeg.wasm) running inside a browser Web Worker.'
      : 'محرك WebAssembly (ffmpeg.wasm) داخل Web Worker في المتصفح.';
  static String get settingsPlatformTitle =>
      isEnglish ? 'Current Platform' : 'المنصة الحالية';
  static String get settingsDeveloperTitle =>
      isEnglish ? 'Developer' : 'المطور';
  static String get settingsDeveloperNameLabel =>
      isEnglish ? 'Name' : 'الاسم';
  static String get settingsDeveloperEmailLabel =>
      isEnglish ? 'Email' : 'البريد';
  static String get settingsDeveloperWebsiteLabel =>
      isEnglish ? 'Website' : 'الموقع';
  static String copiedToClipboard(String value) => isEnglish
      ? 'Copied: $value'
      : 'تم نسخ: $value';

  // Cover Editor
  static String get coverOpenFile => isEnglish ? 'Open File' : 'فتح ملف';
  static String get coverCurrentTitle =>
      isEnglish ? 'Current Cover' : 'الغلاف الحالي';
  static String get coverChooseNewImage =>
      isEnglish ? 'Choose New Image' : 'اختيار صورة جديدة';
  static String get coverShortNewImage =>
      isEnglish ? 'New Image' : 'صورة جديدة';
  static String get coverDownload =>
      isEnglish ? 'Download Cover' : 'تنزيل الغلاف';
  static String get coverShortDownload => isEnglish ? 'Download' : 'تنزيل';
  static String get coverVideoTag => isEnglish ? 'Video' : 'فيديو';
  static String get coverMetadataTitle =>
      isEnglish ? 'ID3 Metadata' : 'بيانات ID3';
  static String get coverFieldTitle => isEnglish ? 'Title' : 'العنوان';
  static String get coverFieldArtist => isEnglish ? 'Artist' : 'الفنان';
  static String get coverFieldAlbum => isEnglish ? 'Album' : 'الألبوم';
  static String coverSavingProgress(int percent) => isEnglish
      ? 'Saving without re-encoding ($percent%)'
      : 'جاري الحفظ بدون إعادة ترميز ($percent%)';
  static String get coverSaveCompact =>
      isEnglish ? 'Save Changes' : 'حفظ التعديلات';
  static String get coverSaveFull =>
      isEnglish ? 'Save Changes to File' : 'حفظ التعديلات في الملف';
  static String get coverCaptureFrameTitle =>
      isEnglish ? 'Capture Frame as Cover' : 'التقاط إطار كغلاف';
  static String get coverUseThisFrame =>
      isEnglish ? 'Use This Frame' : 'استخدام هذا الإطار';
  static String get coverNoCoverImage =>
      isEnglish ? 'No cover image' : 'لا توجد صورة غلاف';
  static String get coverContainLabel => isEnglish ? 'Contain' : 'احتواء كامل';
  static String get coverFillLabel => isEnglish ? 'Fill' : 'ملء الإطار';
  static String get coverEmptyTitle => isEnglish
      ? 'Pick an audio or video file to edit its cover and metadata'
      : 'اختر ملف صوت أو فيديو لتعديل غلافه وبياناته';
  static String get coverEmptyBody => isEnglish
      ? 'Supports MP3 · M4A · FLAC · MP4 · MKV without re-encoding, directly via system file pickers.'
      : 'يدعم MP3 · M4A · FLAC · MP4 · MKV دون إعادة ترميز، وعبر منتقي ملفات النظام مباشرة.';
  static String get coverLoadingProbe => isEnglish
      ? 'Reading file metadata and cover...'
      : 'جاري قراءة بيانات الملف والغلاف...';
  static String get coverNoCoverSummary =>
      isEnglish ? 'No cover' : 'لا يوجد غلاف';
  static String coverOpenError(Object error) =>
      isEnglish ? 'Failed to open file: $error' : 'تعذر فتح الملف: $error';
  static String get coverPickedStatus => isEnglish
      ? 'New cover image selected (press Save to apply)'
      : 'تم اختيار صورة غلاف جديدة (اضغط حفظ لتطبيقها)';
  static String coverImageReadError(Object error) => isEnglish
      ? 'Failed to read cover image: $error'
      : 'تعذر قراءة صورة الغلاف: $error';
  static String get coverDownloadedStatus =>
      isEnglish ? 'Cover image downloaded' : 'تم تنزيل صورة الغلاف';
  static String coverDownloadError(Object error) =>
      isEnglish ? 'Failed to download cover: $error' : 'تعذر تنزيل الغلاف: $error';
  static String get coverMarkedDeleteStatus => isEnglish
      ? 'Cover will be removed when saving'
      : 'سيتم حذف الغلاف عند الحفظ';
  static String get coverCapturedFrameStatus => isEnglish
      ? 'Captured frame set as cover (press Save to apply)'
      : 'تم اعتماد الإطار الملتقط كغلاف (اضغط حفظ لتطبيقه)';
  static String coverCaptureError(Object error) => isEnglish
      ? 'Failed to capture frame: $error'
      : 'تعذر التقاط الإطار: $error';
  static String coverSaveFailed(Object? error) =>
      isEnglish ? 'Save failed: $error' : 'فشل الحفظ: $error';
  static String get coverSaveCancelled =>
      isEnglish ? 'Save cancelled' : 'تم إلغاء الحفظ';
  static String get coverSavedInFile => isEnglish
      ? 'Changes saved to file successfully'
      : 'تم حفظ التعديلات في الملف بنجاح';
  static String get coverSavedSuccess =>
      isEnglish ? 'Changes saved successfully' : 'تم حفظ التعديلات بنجاح';

  // Laqtat
  static String get laqtatOpenVideo =>
      isEnglish ? 'Open Video' : 'فتح فيديو';
  static String get laqtatDetailsTitle =>
      isEnglish ? 'Project Details' : 'تفاصيل المشروع';
  static String get laqtatDurationLabel => isEnglish ? 'Duration: ' : 'المدة: ';
  static String get laqtatResolutionLabel =>
      isEnglish ? 'Resolution: ' : 'الدقة: ';
  static String laqtatShotsCountValue(int count) =>
      isEnglish ? '$count frames' : '$count لقطة';
  static String get laqtatShotsCountTitle =>
      isEnglish ? 'Frame Count' : 'عدد اللقطات';
  static String get laqtatGridQualityTitle =>
      isEnglish ? 'Grid Quality' : 'دقة الشبكة';
  static String get laqtatQualityStandard => isEnglish ? 'Standard' : 'قياسية';
  static String get laqtatQualityHigh => isEnglish ? 'High' : 'عالية';
  static String get laqtatRegenerateFull =>
      isEnglish ? 'Regenerate (R)' : 'إعادة توليد (R)';
  static String get laqtatRegenerateShort =>
      isEnglish ? 'Regenerate' : 'إعادة';
  static String get laqtatDownloadPng =>
      isEnglish ? 'Download PNG' : 'تنزيل PNG';
  static String laqtatExtractingProgress(int count, int percent) => isEnglish
      ? 'Extracting $count frames ($percent%)'
      : 'جاري استخراج $count لقطات ($percent%)';
  static String get laqtatEmptyTitle => isEnglish
      ? 'Pick a video to extract a frame grid'
      : 'اختر فيديو لاستخراج شبكة اللقطات';
  static String get laqtatEmptyBody => isEnglish
      ? 'Extracts 4, 8, or 16 evenly spaced frames with timestamps and exports them as a single PNG or JPG image.'
      : 'يستخرج 4 أو 8 أو 16 لقطة متباعدة بانتظام مع الطوابع الزمنية ويصدرها كصورة واحدة PNG أو JPG.';
  static String get laqtatPreparing =>
      isEnglish ? 'Preparing frames...' : 'جاري تجهيز اللقطات...';
  static String laqtatPickError(Object error) => isEnglish
      ? 'Failed to pick video: $error'
      : 'تعذر اختيار الفيديو: $error';
  static String laqtatExtractError(Object? error) => isEnglish
      ? 'Failed to extract frames: $error'
      : 'تعذر استخراج اللقطات: $error';
  static String get laqtatExtractCancelled =>
      isEnglish ? 'Extraction cancelled' : 'تم إلغاء الاستخراج';
  static String laqtatExportedStatus(String ext) => isEnglish
      ? 'Grid exported as ${ext.toUpperCase()}'
      : 'تم تصدير الشبكة بصيغة ${ext.toUpperCase()}';
  static String laqtatExportError(Object error) => isEnglish
      ? 'Failed to export image: $error'
      : 'فشل تصدير الصورة: $error';

  // Compare
  static String get compareDepthFast =>
      isEnglish ? 'Fast · 12' : 'سريع · 12';
  static String get compareDepthAccurate =>
      isEnglish ? 'Accurate · 30' : 'دقيق · 30';
  static String get compareModeSideBySide =>
      isEnglish ? 'Side by Side' : 'جنباً لجنب';
  static String get compareModeWipeSlider =>
      isEnglish ? 'Slider' : 'سلايدر';
  static String get compareModeAbDesktop =>
      isEnglish ? 'A/B Toggle' : 'تبديل A/B';
  static String get compareModeAbMobile => isEnglish ? 'Toggle' : 'تبديل';
  static String get compareModeHeatmapDesktop =>
      isEnglish ? 'Diff Heatmap' : 'خريطة الفرق';
  static String get compareModeHeatmapMobile => isEnglish ? 'Diff' : 'الفرق';
  static String get compareNewTitle =>
      isEnglish ? 'New Compare' : 'مقارنة جديدة';
  static String get compareChooseVideo1 =>
      isEnglish ? 'Select Video 1' : 'اختر الفيديو 1';
  static String get compareChooseVideo2 =>
      isEnglish ? 'Select Video 2' : 'اختر الفيديو 2';
  static String get compareStartButton =>
      isEnglish ? 'Start Compare' : 'ابدأ المقارنة';
  static String get compareRecompareButton =>
      isEnglish ? 'Compare Again' : 'إعادة المقارنة';
  static String get compareShortcutsHint => isEnglish
      ? 'Space: Toggle · ←/→: Frame · +/−: Zoom'
      : 'مسافة: تبديل · ←/→: لقطة · +/−: تكبير';
  static String get compareResultTitle => isEnglish ? 'Result' : 'النتيجة';
  static String get compareVisualTitle =>
      isEnglish ? 'Visual Compare' : 'المقارنة البصرية';
  static String compareFrameCounter(
    int current,
    int total,
    String timestamp,
  ) =>
      isEnglish
          ? 'Frame $current of $total · $timestamp'
          : 'اللقطة $current من $total · $timestamp';
  static String get compareHoldToSwitch =>
      isEnglish ? 'Press & hold to toggle A/B' : 'اضغط مطوّلاً للتبديل A/B';
  static String get compareDepthTitle =>
      isEnglish ? 'Analysis Depth' : 'عمق التحليل';
  static String get compareShowPreviousResult =>
      isEnglish ? 'View Previous Result' : 'عرض النتيجة السابقة';
  static String get compareTapToPickVideo =>
      isEnglish ? 'Tap to select a video file' : 'اضغط لاختيار ملف فيديو';
  static String compareVideoNumberLabel(int number) =>
      isEnglish ? 'Video $number' : 'الفيديو $number';
  static String compareTapToPickSlot(int number) => isEnglish
      ? 'Tap to select Video $number'
      : 'اضغط لاختيار الفيديو $number';
  static String get compareVerdictSection => isEnglish ? 'Verdict' : 'الحكم';
  static String get compareReasonsSection => isEnglish ? 'Reasons' : 'الأسباب';
  static String get compareMetricHeader => isEnglish ? 'Metric' : 'المقياس';
  static String get compareMetricEffectiveRes =>
      isEnglish ? 'Effective Res' : 'الدقة الفعلية';
  static String get compareMetricSharpness =>
      isEnglish ? 'Sharpness' : 'الحدة';
  static String get compareMetricBlockiness =>
      isEnglish ? 'Blockiness' : 'التكتل';
  static String get compareMetricBitrate => isEnglish ? 'Bitrate' : 'البت';
  static String get compareMetricCodec => isEnglish ? 'Codec' : 'الترميز';
  static String get compareMetricActualFps =>
      isEnglish ? 'Actual FPS' : 'FPS الفعلي';
  static String compareAnalyzingPercent(int percent) => isEnglish
      ? 'Analyzing ($percent%)'
      : 'جاري التحليل ($percent%)';
  static String get compareEmptyAnalyzing => isEnglish
      ? 'Extracting frames and computing quality metrics...'
      : 'جاري استخراج اللقطات وحساب مقاييس الجودة...';
  static String get compareEmptyReady => isEnglish
      ? 'Press "Start Compare" to measure sharpness, blockiness, real resolution, and open visual inspection.'
      : 'اضغط "ابدأ المقارنة" لقياس الحدة والتكتل والدقة الحقيقية وعرض المعاينة البصرية.';
  static String get compareEmptyNeedTwo => isEnglish
      ? 'Select two videos from the side panel to start comparing quality.'
      : 'اختر الفيديوهين من القائمة الجانبية لبدء مقارنة الجودة.';
  static String compareZoomBadge(String zoomStr, bool pixelExact) {
    if (isEnglish) {
      return pixelExact ? '$zoomStr× Zoom · Pixel-exact' : '$zoomStr× Zoom';
    }
    return pixelExact ? 'تكبير $zoomStr× · بكسلات حقيقية' : 'تكبير $zoomStr×';
  }

  static String compareVideoReadError(int slot, Object error) => isEnglish
      ? 'Failed to read Video $slot: $error'
      : 'تعذر قراءة ملف الفيديو $slot: $error';
  static String get compareStartingStage =>
      isEnglish ? 'Starting video analysis...' : 'جاري بدء تحليل الفيديو...';
  static String compareAnalysisFailed(Object? error) =>
      isEnglish ? 'Analysis failed: $error' : 'فشل التحليل: $error';

  static String localizeCompareStage(String raw) {
    if (!isEnglish) return raw;
    if (raw.contains('قراءة خصائص')) {
      return 'Reading properties of both videos...';
    }
    if (raw.contains('الفيديو 1')) {
      return 'Sampling frames from Video 1...';
    }
    if (raw.contains('الفيديو 2')) {
      return 'Sampling frames from Video 2...';
    }
    if (raw.contains('حساب الحدة')) {
      return 'Computing sharpness, blockiness, and real resolution...';
    }
    if (raw.contains('اكتملت')) {
      return 'Comparison complete';
    }
    return raw;
  }

  static String compareVerdictTitle(int winner) => switch (winner) {
        1 => isEnglish ? 'Video 1 is better' : 'الفيديو 1 أفضل',
        2 => isEnglish ? 'Video 2 is better' : 'الفيديو 2 أفضل',
        _ => isEnglish ? 'Close quality' : 'الجودة متقاربة',
      };

  static String compareConfidenceText({
    required int winner,
    required String arabicFallback,
    required int winCountVideo1,
    required int winCountVideo2,
    required int totalFrames,
  }) {
    if (!isEnglish) {
      final winCount = winner == 1 ? winCountVideo1 : winCountVideo2;
      if (winner == 0) {
        return '$arabicFallback · $totalFrames لقطة';
      }
      return '$arabicFallback · فاز في $winCount من $totalFrames لقطة';
    }

    final winCount = winner == 1 ? winCountVideo1 : winCountVideo2;
    final ratio = totalFrames > 0 ? winCount / totalFrames : 0.0;
    final level = winner == 0
        ? 'Close result'
        : ratio >= 0.75
            ? 'High confidence'
            : ratio >= 0.55
                ? 'Medium confidence'
                : 'Slight margin';
    if (winner == 0) {
      return '$level · $totalFrames frames';
    }
    return '$level · Won $winCount of $totalFrames frames';
  }

  // Deep Search
  static String get deepSearchPickFolder =>
      isEnglish ? 'Select Folder' : 'اختيار مجلد';
  static String get deepSearchPickFolderShort =>
      isEnglish ? 'Folder' : 'مجلد';
  static String get deepSearchButton => isEnglish ? 'Search' : 'بحث';
  static String get deepSearchHint => isEnglish
      ? 'Search filenames, folders, and inside files...'
      : 'ابحث في أسماء الملفات، المجلدات، ومحتوى الملفات...';
  static String get deepSearchNormHint => isEnglish
      ? 'Normalizes Arabic letters (أ/إ/آ → ا, ة → ه) · Double-click result to open folder'
      : 'يطابق أ/إ/آ مع ا، و ة مع ه · انقر مرتين لفتح موقع المجلد';
  static String get deepSearchFilterAll => isEnglish ? 'All' : 'الكل';
  static String get deepSearchFilterFolders =>
      isEnglish ? 'Folders' : 'المجلدات';
  static String get deepSearchFilterFileNames =>
      isEnglish ? 'Names' : 'الأسماء';
  static String get deepSearchFilterContents =>
      isEnglish ? 'Content' : 'المحتوى';
  static String get deepSearchKindFolder => isEnglish ? 'Folder' : 'مجلد';
  static String get deepSearchKindFileName =>
      isEnglish ? 'Filename' : 'اسم ملف';
  static String get deepSearchKindContent => isEnglish ? 'Content' : 'محتوى';
  static String get deepSearchOpenLocation =>
      isEnglish ? 'Open Location' : 'فتح الموقع';
  static String deepSearchLineNumber(int line) =>
      isEnglish ? 'Line $line' : 'سطر $line';
  static String deepSearchScannedStats(int files, int dirs) => isEnglish
      ? 'Scanned $files files · $dirs folders'
      : 'تم فحص $files ملفاً · $dirs مجلداً';
  static String deepSearchSearchingStats(int files, int dirs) => isEnglish
      ? 'Searching... $files files · $dirs folders'
      : 'جاري البحث... $files ملفاً · $dirs مجلداً';
  static String get deepSearchTruncatedNotice => isEnglish
      ? 'Showing first 500 matches. Refine your query to narrow results.'
      : 'يتم عرض أول 500 نتيجة. خصص عبارة البحث لتضييق النتائج.';
  static String get deepSearchEmptyFolderTitle => isEnglish
      ? 'Choose a folder to search everything inside'
      : 'اختر مجلداً للبحث الشامل في كل ما بداخله';
  static String get deepSearchEmptyFolderBody => isEnglish
      ? 'Searches folder names, filenames, and file contents locally with Arabic normalization (أ/إ/آ ↔ ا, ة ↔ ه) and opens the folder on double-click.'
      : 'يبحث في أسماء المجلدات والملفات ومحتوى الملفات محلياً مع مطابقة أ/إ/آ مع ا و ة مع ه، وفتح موقع النتيجة بالنقر المزدوج.';
  static String get deepSearchReadyPrompt => isEnglish
      ? 'Type any word or phrase and press Search (or Enter).'
      : 'اكتب أي كلمة أو جملة واضغط بحث (أو Enter).';
  static String get deepSearchNoResults => isEnglish
      ? 'No matching folders, filenames, or file contents found.'
      : 'لم يتم العثور على نتائج مطابقة في الأسماء أو المجلدات أو المحتوى.';
  static String get deepSearchCancelled =>
      isEnglish ? 'Search cancelled' : 'تم إلغاء البحث';
  static String deepSearchPickError(Object err) =>
      isEnglish ? 'Failed to select folder: $err' : 'تعذر اختيار المجلد: $err';
  static String deepSearchFailed(Object? err) =>
      isEnglish ? 'Search failed: $err' : 'تعذر إتمام البحث: $err';
  static String deepSearchOpenedFolder(String path) =>
      isEnglish ? 'Opened folder: $path' : 'تم فتح المجلد: $path';
  static String deepSearchOpenFolderError(String path, Object err) => isEnglish
      ? 'Copied path ($path) because opening file manager failed: $err'
      : 'تم نسخ المسار ($path) لتعذر فتح مدير الملفات: $err';

  // Dual Player
  static String get dualPlayerPickVideo1 =>
      isEnglish ? 'Select Video 1' : 'اختر الفيديو 1';
  static String get dualPlayerPickVideo2 =>
      isEnglish ? 'Select Video 2' : 'اختر الفيديو 2';
  static String get dualPlayerChange => isEnglish ? 'Change' : 'تغيير';
  static String get dualPlayerPlay => isEnglish ? 'Play' : 'تشغيل';
  static String get dualPlayerPause => isEnglish ? 'Pause' : 'إيقاف';
  static String get dualPlayerPlayPause =>
      isEnglish ? 'Play / Pause' : 'تشغيل / إيقاف';
  static String get dualPlayerHint => isEnglish
      ? 'Space: Play/Pause both · ←/→: Seek ±5s · Drag slider for synced scrub'
      : 'مسافة: تشغيل/إيقاف الاثنين معاً · ←/→: تقديم أو تأخير 5 ثوانٍ · اسحب الشريط للتنقل المتزامن';
  static String get dualPlayerLoading =>
      isEnglish ? 'Opening both videos...' : 'جاري تجهيز الفيديوهين للتشغيل المتزامن...';
  static String get dualPlayerPickPrompt => isEnglish
      ? 'Pick two videos to play them side-by-side at full width in sync.'
      : 'اختر فيديوهين لتشغيلهما معاً بنصفين متساويين ومقارنة الصفاوة أثناء الحركة.';
  static String dualPlayerOpenError(Object err) => isEnglish
      ? 'Failed to open dual player: $err'
      : 'تعذر فتح الفيديوهين: $err';

  // Duplicates Finder
  static String get duplicatesKindVideo => isEnglish ? 'Video' : 'فيديو';
  static String get duplicatesKindImage => isEnglish ? 'Image' : 'صور';
  static String get duplicatesKindFile => isEnglish ? 'File' : 'ملفات';
  static String get duplicatesFilterAll => isEnglish ? 'All' : 'الكل';
  static String get duplicatesFilterVideos => isEnglish ? 'Videos' : 'فيديو';
  static String get duplicatesFilterImages => isEnglish ? 'Images' : 'صور';
  static String get duplicatesFilterFiles => isEnglish ? 'Files' : 'ملفات';
  static String get duplicatesRescan => isEnglish ? 'Rescan' : 'إعادة فحص';
  static String get duplicatesEmptyTitle => isEnglish
      ? 'Choose a folder to find duplicate videos, images, and files'
      : 'اختر مجلداً لكشف الفيديوهات والصور والملفات المتكررة';
  static String get duplicatesEmptyBody => isEnglish
      ? 'Compares exact sizes and SHA-256 hashes locally, shows wasted storage, and lets you open folders or remove copies safely.'
      : 'يفحص الحجم وبصمة SHA-256 محلياً لكشف الملفات المتطابقة، ويعرض المساحة المهدورة مع إمكانية فتح الموقع أو حذف النسخ الزائدة.';
  static String duplicatesSummary(int groups, String wasted) => isEnglish
      ? '$groups duplicate groups · $wasted wasted'
      : '$groups مجموعات تكرار · $wasted مساحة مهدورة';
  static String duplicatesScanning(int scanned, int candidates, int hashed) =>
      isEnglish
          ? 'Scanning $scanned files · Verifying $hashed / $candidates...'
          : 'جاري فحص $scanned ملفاً · مطابقة $hashed / $candidates...';
  static String duplicatesGroupMeta(int copies, String singleSize) => isEnglish
      ? '$copies copies · $singleSize each'
      : '$copies نسخ · $singleSize للنسخة';
  static String duplicatesWastedBadge(String wasted) =>
      isEnglish ? 'Wasted: $wasted' : 'مهدور: $wasted';
  static String get duplicatesNoneFound => isEnglish
      ? 'No duplicate files found in this folder.'
      : 'لم يتم العثور على أي ملفات متكررة في هذا المجلد.';
  static String get duplicatesDeleteConfirmTitle =>
      isEnglish ? 'Delete Duplicate File?' : 'حذف الملف المكرر؟';
  static String duplicatesDeleteConfirmBody(String path) => isEnglish
      ? 'This permanently removes:\n$path'
      : 'سيتم حذف هذا الملف نهائياً من الجهاز:\n$path';
  static String get duplicatesDeletedStatus =>
      isEnglish ? 'Duplicate file deleted' : 'تم حذف النسخة المكررة';
  static String duplicatesDeleteError(Object err) =>
      isEnglish ? 'Failed to delete file: $err' : 'تعذر حذف الملف: $err';
  static String get duplicatesCancelled =>
      isEnglish ? 'Duplicate scan cancelled' : 'تم إلغاء فحص التكرار';
  static String duplicatesScanFailed(Object? err) =>
      isEnglish ? 'Duplicate scan failed: $err' : 'تعذر فحص التكرار: $err';
  static String get duplicatesWebDeleteUnsupported => isEnglish
      ? 'Browser security prevents deleting local files directly; copy the path to remove it from your file manager.'
      : 'المتصفح لا يسمح بحذف الملفات المحلية مباشرة؛ انسخ المسار لحذفه من مدير الملفات.';
}
