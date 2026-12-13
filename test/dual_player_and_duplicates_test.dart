import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tamyiz/app.dart';
import 'package:tamyiz/features/compare/models/compare_models.dart';
import 'package:tamyiz/features/cover_editor/models/cover_editor_models.dart';
import 'package:tamyiz/features/cover_editor/services/cover_editor_controller.dart';
import 'package:tamyiz/features/deep_search/models/deep_search_models.dart';
import 'package:tamyiz/features/dual_player/models/dual_player_models.dart';
import 'package:tamyiz/features/dual_player/services/dual_player_controller.dart';
import 'package:tamyiz/features/dual_player/widgets/dual_player_screen.dart';
import 'package:tamyiz/features/duplicates/models/duplicates_models.dart';
import 'package:tamyiz/features/duplicates/widgets/duplicates_screen.dart';
import 'package:tamyiz/features/laqtat/models/laqtat_models.dart';
import 'package:tamyiz/platform/media_engine.dart';
import 'package:tamyiz/platform/platform_info.dart';

DualFrameSample _solidRgbaFrame(int r, int g, int b, int ptsMs) {
  const w = 16;
  const h = 16;
  final bytes = Uint8List(w * h * 4);
  for (var i = 0; i < w * h; i++) {
    bytes[i * 4] = r;
    bytes[i * 4 + 1] = g;
    bytes[i * 4 + 2] = b;
    bytes[i * 4 + 3] = 255;
  }
  return DualFrameSample(
    rgbaBytes: bytes,
    width: w,
    height: h,
    ptsMs: ptsMs,
    eof: false,
  );
}

class _FakeDualAndDupsEngine implements MediaEngine {
  int pickVideoCount = 0;
  int seekCount = 0;
  int lastSeekMs = -1;
  int stepCount = 0;
  bool closeCalled = false;

  String? openedTarget;
  String? openedParent;
  String? deletedPath;

  @override
  Future<void> ensureInitialized() async {}

  @override
  Future<PickedMediaFile?> pickAudioOrVideoFile() async => null;

  @override
  Future<PickedMediaFile?> pickVideoFile() async {
    pickVideoCount++;
    if (pickVideoCount == 1) {
      return const PickedMediaFile(
        fileName: 'movie_encode_a.mp4',
        filePath: '/tmp/movie_encode_a.mp4',
      );
    }
    return const PickedMediaFile(
      fileName: 'movie_encode_b.mkv',
      filePath: '/tmp/movie_encode_b.mkv',
    );
  }

  @override
  Future<PickedImageFile?> pickCoverImageFile() async => null;

  @override
  Future<CoverMediaInfo> probeMedia({
    required String fileName,
    String? filePath,
    Uint8List? fileBytes,
  }) =>
      throw UnimplementedError();

  @override
  Future<InspectedImageResult> captureVideoFrame({
    required String jobId,
    required String fileName,
    String? filePath,
    Uint8List? fileBytes,
    required int timestampMs,
    int maxWidth = 720,
  }) =>
      throw UnimplementedError();

  @override
  Future<InspectedImageResult> inspectCoverImage(Uint8List bytes) =>
      throw UnimplementedError();

  @override
  Stream<CoverSaveProgressEvent> saveCoverAndMetadata({
    required String jobId,
    required CoverMediaInfo media,
    required String title,
    required String artist,
    required String album,
    required CoverPendingAction coverAction,
    Uint8List? coverBytes,
    required String coverMime,
  }) =>
      const Stream.empty();

  @override
  Stream<LaqtatExtractProgressEvent> extractLaqtatFrames({
    required String jobId,
    required PickedMediaFile video,
    required int count,
    required bool highQuality,
    required int seed,
  }) =>
      const Stream.empty();

  @override
  Future<Uint8List> exportLaqtatSheet({
    required List<LaqtatFrameTile> frames,
    required bool isPng,
  }) async =>
      Uint8List(0);

  @override
  Future<CompareVideoSlot> probeVideoForCompare(PickedMediaFile file) =>
      throw UnimplementedError();

  @override
  Stream<CompareProgressEvent> analyzeVideoComparison({
    required String jobId,
    required CompareVideoSlot video1,
    required CompareVideoSlot video2,
    required int sampleCount,
  }) =>
      const Stream.empty();

  @override
  Future<bool> saveExportedBytes({
    required String suggestedFileName,
    required Uint8List bytes,
  }) async =>
      true;

  @override
  Future<PickedSearchFolder?> pickSearchFolder() async {
    return const PickedSearchFolder(
      path: '/home/hossam/Videos/Archive',
      displayName: 'Archive',
    );
  }

  @override
  Stream<DeepSearchProgressEvent> deepSearchDirectory({
    required String jobId,
    required String rootDir,
    required String query,
  }) =>
      const Stream.empty();

  @override
  Future<bool> openFolderLocation({
    required String targetPath,
    required String parentDir,
    required bool isDirectory,
  }) async {
    openedTarget = targetPath;
    openedParent = parentDir;
    return true;
  }

  @override
  Future<DualPlayerSessionInfo> dualPlayerOpen({
    required String sessionId,
    required PickedMediaFile video1,
    required PickedMediaFile video2,
    required int maxWidth,
  }) async {
    return DualPlayerSessionInfo(
      duration1Ms: 42000,
      duration2Ms: 42000,
      maxDurationMs: 42000,
      srcWidth1: 1920,
      srcHeight1: 1080,
      fps1: 24,
      srcWidth2: 1920,
      srcHeight2: 1080,
      fps2: 30,
      initialFrame1: _solidRgbaFrame(56, 189, 248, 0),
      initialFrame2: _solidRgbaFrame(255, 162, 76, 0),
    );
  }

  @override
  Future<DualFramePairResult> dualPlayerSeek({
    required String sessionId,
    required int targetMs,
  }) async {
    seekCount++;
    lastSeekMs = targetMs;
    return DualFramePairResult(
      frame1: _solidRgbaFrame(56, 189, 248, targetMs),
      frame2: _solidRgbaFrame(255, 162, 76, targetMs),
    );
  }

  @override
  Future<DualFramePairResult> dualPlayerStepNext({
    required String sessionId,
    required int targetMs,
  }) async {
    stepCount++;
    return DualFramePairResult(
      frame1: _solidRgbaFrame(56, 189, 248, targetMs),
      frame2: _solidRgbaFrame(255, 162, 76, targetMs),
    );
  }

  @override
  Future<void> dualPlayerClose(String sessionId) async {
    closeCalled = true;
  }

  @override
  Stream<DuplicateScanProgressEvent> scanDuplicatesDirectory({
    required String jobId,
    required String rootDir,
  }) {
    return Stream.fromIterable([
      const DuplicateScanProgressEvent(
        scannedFiles: 120,
        candidateFiles: 5,
        hashedFiles: 5,
        totalDuplicateFiles: 3,
        totalWastedBytes: 516800000,
        done: true,
        groups: [
          DuplicateGroup(
            category: DuplicateCategory.video,
            sizeBytes: 500000000,
            wastedBytes: 500000000,
            sha256Prefix: 'aa11bb22cc33',
            files: [
              DuplicateFileEntry(
                name: 'episode_01_master.mkv',
                fullPath: '/home/hossam/Videos/Archive/Season1/episode_01_master.mkv',
                parentDir: '/home/hossam/Videos/Archive/Season1',
                relativePath: './Season1/episode_01_master.mkv',
              ),
              DuplicateFileEntry(
                name: 'episode_01_copy.mkv',
                fullPath: '/home/hossam/Videos/Archive/Backups/episode_01_copy.mkv',
                parentDir: '/home/hossam/Videos/Archive/Backups',
                relativePath: './Backups/episode_01_copy.mkv',
              ),
            ],
          ),
          DuplicateGroup(
            category: DuplicateCategory.image,
            sizeBytes: 8400000,
            wastedBytes: 16800000,
            sha256Prefix: 'dd44ee55ff66',
            files: [
              DuplicateFileEntry(
                name: 'IMG_2026_04.jpg',
                fullPath: '/home/hossam/Videos/Archive/Camera/IMG_2026_04.jpg',
                parentDir: '/home/hossam/Videos/Archive/Camera',
                relativePath: './Camera/IMG_2026_04.jpg',
              ),
              DuplicateFileEntry(
                name: 'IMG_2026_04_b.jpg',
                fullPath: '/home/hossam/Videos/Archive/Backup/IMG_2026_04_b.jpg',
                parentDir: '/home/hossam/Videos/Archive/Backup',
                relativePath: './Backup/IMG_2026_04_b.jpg',
              ),
              DuplicateFileEntry(
                name: 'IMG_2026_04_c.jpg',
                fullPath: '/home/hossam/Videos/Archive/Share/IMG_2026_04_c.jpg',
                parentDir: '/home/hossam/Videos/Archive/Share',
                relativePath: './Share/IMG_2026_04_c.jpg',
              ),
            ],
          ),
        ],
      ),
    ]);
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
    'Dual Player desktop flow: 50/50 split names, Spacebar play/pause both, and synced seek bar',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final fake = _FakeDualAndDupsEngine();
      final container = ProviderContainer(
        overrides: [mediaEngineProvider.overrideWithValue(fake)],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const TamyizApp(shellKindOverride: PlatformShellKind.desktop),
        ),
      );
      await tester.pumpAndSettle();

      // Open Dual Player from sidebar (under Quality Compare)
      await tester.tap(find.text('تشغيل فيديوهين').first);
      await tester.pumpAndSettle();

      // Pick Video 1 and Video 2 inside DualPlayerScreen center panes
      await tester.tap(
        find
            .descendant(
              of: find.byType(DualPlayerScreen),
              matching: find.text('اختر الفيديو 1'),
            )
            .last,
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find
            .descendant(
              of: find.byType(DualPlayerScreen),
              matching: find.text('اختر الفيديو 2'),
            )
            .last,
      );
      await tester.pumpAndSettle();

      // Both video filenames appear above their respective 50/50 halves
      expect(find.text('movie_encode_a.mp4'), findsOneWidget);
      expect(find.text('movie_encode_b.mkv'), findsOneWidget);

      // Verify 50/50 split panes sit side-by-side at equal halves of content width
      final pane1Rect = tester.getRect(find.text('movie_encode_a.mp4'));
      final pane2Rect = tester.getRect(find.text('movie_encode_b.mkv'));
      expect((pane1Rect.top - pane2Rect.top).abs(), lessThan(2));
      expect((pane1Rect.center.dx - pane2Rect.center.dx).abs(), greaterThan(300));

      // Press Space -> toggles Play in both simultaneously
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump(const Duration(milliseconds: 80));
      expect(container.read(dualPlayerProvider).isPlaying, isTrue);
      expect(fake.stepCount, greaterThan(0));

      // Press Space again -> pauses both simultaneously
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
      expect(container.read(dualPlayerProvider).isPlaying, isFalse);

      // Seek via shared slider controller seeks both decks together
      final slider = tester.widget<Slider>(find.byType(Slider));
      slider.onChanged!(21000.0);
      await tester.pumpAndSettle();
      expect(fake.lastSeekMs, 21000);
      expect(find.text('00:21'), findsOneWidget);
    },
  );

  testWidgets(
    'Duplicates Finder desktop flow: folder scan, filters, double-click open folder, and safe delete',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final fake = _FakeDualAndDupsEngine();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [mediaEngineProvider.overrideWithValue(fake)],
          child: const TamyizApp(shellKindOverride: PlatformShellKind.desktop),
        ),
      );
      await tester.pumpAndSettle();

      // Open Duplicates from sidebar
      await tester.tap(find.text('كشف التكرار').first);
      await tester.pumpAndSettle();

      // Pick folder
      await tester.tap(find.text('اختيار مجلد').last);
      await tester.pumpAndSettle();

      expect(find.text('/home/hossam/Videos/Archive'), findsOneWidget);
      expect(find.text('episode_01_master.mkv'), findsOneWidget);
      expect(find.text('IMG_2026_04.jpg'), findsOneWidget);

      // Filter by Images
      await tester.tap(find.text('صور (1)'));
      await tester.pumpAndSettle();
      expect(find.text('episode_01_master.mkv'), findsNothing);
      expect(find.text('IMG_2026_04.jpg'), findsOneWidget);

      // Back to All
      await tester.tap(find.text('الكل (2)'));
      await tester.pumpAndSettle();

      // Double-click duplicate file row to open folder
      final rowFinder = find.text('./Backups/episode_01_copy.mkv');
      await tester.tap(rowFinder);
      await tester.pump(kDoubleTapMinTime);
      await tester.tap(rowFinder);
      await tester.pumpAndSettle();
      expect(fake.openedParent, '/home/hossam/Videos/Archive/Backups');

      // Delete duplicate copy with confirmation dialog
      await tester.tap(
        find
            .descendant(
              of: find.byType(DuplicatesScreen),
              matching: find.text('حذف'),
            )
            .first,
      );
      await tester.pumpAndSettle();
      expect(find.text('حذف الملف المكرر؟'), findsOneWidget);
      await tester.tap(find.text('حذف').last);
      await tester.pumpAndSettle();

      expect(
        fake.deletedPath,
        '/home/hossam/Videos/Archive/Backups/episode_01_copy.mkv',
      );
      expect(find.text('تم حذف النسخة المكررة'), findsOneWidget);
      // Group disappears cleanly because < 2 copies remain
      expect(find.text('episode_01_master.mkv'), findsNothing);
    },
  );
}
