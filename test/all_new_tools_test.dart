import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tamyiz/app.dart';
import 'package:tamyiz/core/l10n/app_strings.dart';
import 'package:tamyiz/features/batch_rename/models/batch_rename_models.dart';
import 'package:tamyiz/features/batch_rename/widgets/batch_rename_screen.dart';
import 'package:tamyiz/features/cover_editor/models/cover_editor_models.dart';
import 'package:tamyiz/features/cover_editor/services/cover_editor_controller.dart';
import 'package:tamyiz/features/deep_search/models/deep_search_models.dart';
import 'package:tamyiz/features/folder_diff/models/folder_diff_models.dart';
import 'package:tamyiz/features/folder_diff/widgets/folder_diff_screen.dart';
import 'package:tamyiz/features/image_compare/models/image_compare_models.dart';
import 'package:tamyiz/features/image_compare/widgets/image_compare_screen.dart';
import 'package:tamyiz/features/lossless_trim/models/lossless_trim_models.dart';
import 'package:tamyiz/features/lossless_trim/widgets/lossless_trim_screen.dart';
import 'package:tamyiz/features/media_health/models/media_health_models.dart';
import 'package:tamyiz/features/media_health/widgets/media_health_screen.dart';
import 'package:tamyiz/features/metadata_cleaner/models/metadata_cleaner_models.dart';
import 'package:tamyiz/features/metadata_cleaner/widgets/metadata_cleaner_screen.dart';
import 'package:tamyiz/features/space_analyzer/models/space_analyzer_models.dart';
import 'package:tamyiz/features/space_analyzer/widgets/space_analyzer_screen.dart';
import 'package:tamyiz/features/visual_similarity/models/visual_similarity_models.dart';
import 'package:tamyiz/features/visual_similarity/widgets/visual_similarity_screen.dart';
import 'package:tamyiz/platform/media_engine.dart';
import 'package:tamyiz/platform/platform_info.dart';
import 'package:tamyiz/shared/widgets/app_sidebar.dart';

final Uint8List _tinyPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
);

class _FakeAll8Engine implements MediaEngine {
  int imagePickCalls = 0;
  int folderPickCalls = 0;
  bool metadataStripped = false;
  bool renameApplied = false;
  bool renameUndone = false;
  String? openedTarget;
  String? deletedPath;

  @override
  Future<void> ensureInitialized() async {}

  @override
  Future<PickedImageFile?> pickCoverImageFile() async {
    imagePickCalls++;
    return PickedImageFile(
      fileName: 'img_$imagePickCalls.png',
      bytes: _tinyPng,
    );
  }

  @override
  Future<ImageCompareData> compareTwoImages({
    required PickedImageFile imageA,
    required PickedImageFile imageB,
  }) async {
    return ImageCompareData(
      nameA: imageA.fileName,
      nameB: imageB.fileName,
      widthA: 1920,
      heightA: 1080,
      widthB: 1920,
      heightB: 1080,
      sizeABytes: 2500000,
      sizeBBytes: 620000,
      psnrDb: 42.3,
      ssimApprox: 0.985,
      sharpnessA: 18.4,
      sharpnessB: 14.1,
      meanPixelDiff: 1.9,
      pngA: _tinyPng,
      pngB: _tinyPng,
      heatmapPng: _tinyPng,
      summary: 'الصورة الأولى أعلى حدةً',
    );
  }

  @override
  Future<PickedMediaFile?> pickVideoFile() async => const PickedMediaFile(
        fileName: 'clip.mp4',
        filePath: '/tmp/clip.mp4',
      );

  @override
  Future<CoverMediaInfo> probeMedia({
    required String fileName,
    String? filePath,
    Uint8List? fileBytes,
  }) async {
    return CoverMediaInfo(
      fileName: fileName,
      filePath: filePath,
      formatName: 'MP4',
      isVideo: true,
      durationMs: 12000,
      bitrateKbps: 4200,
      videoWidth: 1920,
      videoHeight: 1080,
      title: '',
      artist: '',
      album: '',
      coverWidth: 0,
      coverHeight: 0,
      coverMime: '',
    );
  }

  @override
  Future<InspectedImageResult> captureVideoFrame({
    required String jobId,
    required String fileName,
    String? filePath,
    Uint8List? fileBytes,
    required int timestampMs,
    int maxWidth = 720,
  }) async {
    return InspectedImageResult(
      bytes: _tinyPng,
      width: 320,
      height: 180,
      mime: 'image/png',
    );
  }

  @override
  Stream<LosslessTrimProgressEvent> startLosslessTrim({
    required String jobId,
    required PickedMediaFile video,
    required int startMs,
    required int endMs,
  }) async* {
    yield const LosslessTrimProgressEvent(
      progress: 1.0,
      outputPath: '/tmp/clip_trimmed.mp4',
      outputSizeBytes: 1250000,
      done: true,
    );
  }

  @override
  Future<PickedMediaFile?> pickAnyFileForMetadata() async =>
      const PickedMediaFile(
        fileName: 'photo_trip.jpg',
        filePath: '/tmp/photo_trip.jpg',
      );

  @override
  Future<MetadataInspectData> inspectFileMetadata(PickedMediaFile file) async {
    return const MetadataInspectData(
      fileName: 'photo_trip.jpg',
      formatName: 'jpeg',
      sizeBytes: 340000,
      sensitiveCount: 1,
      tags: [
        MetadataTagEntry(
          scope: 'EXIF GPS',
          key: 'GPSLocation',
          value: '24.7136 N, 46.6753 E',
          isSensitive: true,
        ),
      ],
      cleanSupported: true,
    );
  }

  @override
  Future<MetadataCleanOutput> stripFileMetadata(PickedMediaFile file) async {
    metadataStripped = true;
    return const MetadataCleanOutput(
      outputSizeBytes: 332000,
      outputPath: '/tmp/photo_trip_clean.jpg',
    );
  }

  @override
  Future<PickedSearchFolder?> pickSearchFolder() async {
    folderPickCalls++;
    return PickedSearchFolder(
      path: folderPickCalls == 1 ? '/tmp/FolderA' : '/tmp/FolderB',
      displayName: folderPickCalls == 1 ? 'FolderA' : 'FolderB',
    );
  }

  @override
  Stream<MediaHealthProgressEvent> scanMediaHealthDirectory({
    required String jobId,
    required String rootDir,
  }) async* {
    yield const MediaHealthProgressEvent(
      scannedFiles: 2,
      healthyCount: 1,
      warningCount: 0,
      corruptCount: 1,
      items: [
        MediaHealthItemModel(
          name: 'broken.mp4',
          fullPath: '/tmp/FolderA/broken.mp4',
          parentDir: '/tmp/FolderA',
          relativePath: './broken.mp4',
          detectedFormat: 'mov',
          width: 0,
          height: 0,
          durationMs: 0,
          status: MediaHealthStatus.corrupt,
          detail: 'Truncated file',
        ),
        MediaHealthItemModel(
          name: 'good.png',
          fullPath: '/tmp/FolderA/good.png',
          parentDir: '/tmp/FolderA',
          relativePath: './good.png',
          detectedFormat: 'png',
          width: 800,
          height: 600,
          durationMs: 0,
          status: MediaHealthStatus.healthy,
          detail: 'OK',
        ),
      ],
      done: true,
    );
  }

  @override
  Future<List<BatchRenamePreviewEntry>> previewBatchRename({
    required String rootDir,
    required BatchRenameRule rule,
  }) async {
    return const [
      BatchRenamePreviewEntry(
        oldName: 'raw clip.mp4',
        newName: 'Clip_001.mp4',
        oldPath: '/tmp/FolderA/raw clip.mp4',
        newPath: '/tmp/FolderA/Clip_001.mp4',
        parentDir: '/tmp/FolderA',
        resolutionTag: '1080p',
        changed: true,
        collision: false,
      ),
    ];
  }

  @override
  Future<BatchRenameResult> applyBatchRename(
    List<BatchRenamePreviewEntry> items,
  ) async {
    renameApplied = true;
    return const BatchRenameResult(
      renamedCount: 1,
      skippedCount: 0,
      errors: [],
      appliedPairs: ['/tmp/FolderA/raw clip.mp4\t/tmp/FolderA/Clip_001.mp4'],
    );
  }

  @override
  Future<int> undoBatchRename(List<String> appliedPairs) async {
    renameUndone = true;
    return appliedPairs.length;
  }

  @override
  Stream<VisualSimilarityProgressEvent> scanVisualSimilarity({
    required String jobId,
    required String rootDir,
    int maxHammingBits = 8,
  }) async* {
    yield const VisualSimilarityProgressEvent(
      scannedFiles: 4,
      hashedFiles: 2,
      groups: [
        VisualSimilarGroupModel(
          isVideo: true,
          similarityPct: 97,
          totalSizeBytes: 5000000,
          items: [
            VisualSimilarEntryModel(
              name: 'movie_1080p.mkv',
              fullPath: '/tmp/FolderA/movie_1080p.mkv',
              parentDir: '/tmp/FolderA',
              relativePath: './movie_1080p.mkv',
              isVideo: true,
              width: 1920,
              height: 1080,
              sizeBytes: 3500000,
              durationMs: 60000,
              dhashHex: '00ff00ff00ff00ff',
            ),
            VisualSimilarEntryModel(
              name: 'movie_720p.mp4',
              fullPath: '/tmp/FolderA/movie_720p.mp4',
              parentDir: '/tmp/FolderA',
              relativePath: './movie_720p.mp4',
              isVideo: true,
              width: 1280,
              height: 720,
              sizeBytes: 1500000,
              durationMs: 60000,
              dhashHex: '00ff00ff00ff00fe',
            ),
          ],
        ),
      ],
      done: true,
    );
  }

  @override
  Stream<FolderDiffProgressEvent> compareTwoFolders({
    required String jobId,
    required String dirA,
    required String dirB,
  }) async* {
    yield const FolderDiffProgressEvent(
      scannedA: 2,
      scannedB: 2,
      onlyInACount: 1,
      onlyInBCount: 0,
      differentCount: 0,
      identicalCount: 1,
      movedCount: 0,
      entries: [
        FolderDiffItemModel(
          status: FolderDiffStatus.onlyInA,
          relativePath: 'missing_on_b.mp4',
          otherRelativePath: '',
          fullPathA: '/tmp/FolderA/missing_on_b.mp4',
          parentDirA: '/tmp/FolderA',
          fullPathB: '',
          parentDirB: '',
          sizeA: 420000,
          sizeB: 0,
        ),
      ],
      done: true,
    );
  }

  @override
  Stream<SpaceAnalyzerProgressEvent> analyzeDirectorySpace({
    required String jobId,
    required String rootDir,
  }) async* {
    yield const SpaceAnalyzerProgressEvent(
      scannedFiles: 3,
      totalBytes: 10000000,
      videoBytes: 7000000,
      imageBytes: 2000000,
      audioBytes: 500000,
      docBytes: 0,
      otherBytes: 500000,
      folders: [
        SpaceFolderItemModel(
          name: 'RawFootage',
          fullPath: '/tmp/FolderA/RawFootage',
          totalBytes: 7000000,
          fileCount: 1,
          sharePct: 70.0,
        ),
      ],
      largestFiles: [
        SpaceFileItemModel(
          name: 'huge_4k.mov',
          fullPath: '/tmp/FolderA/RawFootage/huge_4k.mov',
          parentDir: '/tmp/FolderA/RawFootage',
          relativePath: './RawFootage/huge_4k.mov',
          category: SpaceCategory.video,
          sizeBytes: 7000000,
          sharePct: 70.0,
        ),
      ],
      done: true,
    );
  }

  @override
  Future<bool> openFolderLocation({
    required String targetPath,
    required String parentDir,
    required bool isDirectory,
  }) async {
    openedTarget = targetPath;
    return true;
  }

  @override
  Future<void> deleteDuplicateFile(String fullPath) async {
    deletedPath = fullPath;
  }

  @override
  Future<void> cancelJob(String jobId) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName}');
}

void main() {
  testWidgets(
    'All 8 new tools render, execute primary flows, and update state cleanly',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final fake = _FakeAll8Engine();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [mediaEngineProvider.overrideWithValue(fake)],
          child: const TamyizApp(shellKindOverride: PlatformShellKind.desktop),
        ),
      );
      await tester.pumpAndSettle();

      Future<void> openSidebarTool(String label) async {
        final sb = find.byType(AppSidebar);
        final item = find.descendant(of: sb, matching: find.text(label));
        await tester.ensureVisible(item);
        await tester.pumpAndSettle();
        await tester.tap(item);
        await tester.pumpAndSettle();
      }

      // 1. Image Compare
      await openSidebarTool(AppStrings.navImageCompareFull);
      await tester.tap(
        find.descendant(
          of: find.byType(ImageCompareScreen),
          matching: find.text('اختر الصورة 1'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(ImageCompareScreen),
          matching: find.text('الصورة 2'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('PSNR 42.3 dB'), findsOneWidget);

      // 2. Lossless Trim
      await openSidebarTool(AppStrings.navLosslessTrimFull);
      await tester.tap(
        find.descendant(
          of: find.byType(LosslessTrimScreen),
          matching: find.text('اختيار فيديو').first,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('تصدير المقطع فوراً بدون فقد جودة'));
      await tester.pumpAndSettle();
      expect(find.textContaining('clip_trimmed.mp4'), findsWidgets);

      // 3. Privacy Metadata Cleaner
      await openSidebarTool(AppStrings.navMetadataCleanerFull);
      await tester.tap(
        find.descendant(
          of: find.byType(MetadataCleanerScreen),
          matching: find.text('اختيار صورة أو فيديو أو صوت'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('GPSLocation'), findsOneWidget);
      await tester.tap(find.text('مسح بيانات الخصوصية وحفظ نسخة نظيفة'));
      await tester.pumpAndSettle();
      expect(fake.metadataStripped, isTrue);

      // 4. Media Health
      await openSidebarTool(AppStrings.navMediaHealthFull);
      await tester.tap(
        find.descendant(
          of: find.byType(MediaHealthScreen),
          matching: find.text(AppStrings.deepSearchPickFolder).first,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('broken.mp4'), findsOneWidget);

      // 5. Batch Rename
      await openSidebarTool(AppStrings.navBatchRenameFull);
      await tester.tap(
        find.descendant(
          of: find.byType(BatchRenameScreen),
          matching: find.text(AppStrings.deepSearchPickFolder).first,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Clip_001.mp4'), findsOneWidget);
      await tester.tap(find.text('تطبيق التسمية (1)'));
      await tester.pumpAndSettle();
      expect(fake.renameApplied, isTrue);
      await tester.tap(find.text('تراجع'));
      await tester.pumpAndSettle();
      expect(fake.renameUndone, isTrue);

      // 6. Visual Similarity
      await openSidebarTool(AppStrings.navVisualSimilarityFull);
      await tester.tap(
        find.descendant(
          of: find.byType(VisualSimilarityScreen),
          matching: find.text(AppStrings.deepSearchPickFolder).first,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('movie_1080p.mkv'), findsOneWidget);

      // 7. Folder Diff
      await openSidebarTool(AppStrings.navFolderDiffFull);
      await tester.tap(
        find.descendant(
          of: find.byType(FolderDiffScreen),
          matching: find.text('اختيار المجلد أ'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(FolderDiffScreen),
          matching: find.text('المجلد ب'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('missing_on_b.mp4'), findsOneWidget);

      // 8. Space Analyzer
      await openSidebarTool(AppStrings.navSpaceAnalyzerFull);
      await tester.tap(
        find.descendant(
          of: find.byType(SpaceAnalyzerScreen),
          matching: find.text(AppStrings.deepSearchPickFolder).first,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('RawFootage'), findsOneWidget);
      expect(find.text('huge_4k.mov'), findsOneWidget);
    },
  );
}
