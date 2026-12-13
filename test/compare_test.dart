import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tamyiz/app.dart';
import 'package:tamyiz/core/navigation/app_route.dart';
import 'package:tamyiz/features/compare/models/compare_models.dart';
import 'package:tamyiz/features/cover_editor/models/cover_editor_models.dart';
import 'package:tamyiz/features/cover_editor/services/cover_editor_controller.dart';
import 'package:tamyiz/features/deep_search/models/deep_search_models.dart';
import 'package:tamyiz/features/dual_player/models/dual_player_models.dart';
import 'package:tamyiz/features/duplicates/models/duplicates_models.dart';
import 'package:tamyiz/features/laqtat/models/laqtat_models.dart';
import 'package:tamyiz/platform/media_engine.dart';
import 'package:tamyiz/platform/platform_info.dart';

final Uint8List _samplePng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=',
);

class _FakeCompareEngine implements MediaEngine {
  int pickCallCount = 0;
  int lastSampleCount = 0;
  bool cancelCalled = false;
  bool holdForCancel = false;
  StreamController<CompareProgressEvent>? heldController;

  @override
  Future<void> ensureInitialized() async {}

  @override
  Future<PickedMediaFile?> pickAudioOrVideoFile() async => null;

  @override
  Future<PickedMediaFile?> pickVideoFile() async {
    pickCallCount++;
    if (pickCallCount == 1) {
      return const PickedMediaFile(
        fileName: 'clip_copy_a.mp4',
        filePath: '/tmp/clip_copy_a.mp4',
      );
    }
    return const PickedMediaFile(
      fileName: 'clip_copy_b.mkv',
      filePath: '/tmp/clip_copy_b.mkv',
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
  Future<CompareVideoSlot> probeVideoForCompare(PickedMediaFile file) async {
    final isFirst = file.fileName.contains('_a');
    return CompareVideoSlot(
      file: file,
      codecName: 'H.264',
      width: 1280,
      height: 720,
      fps: 30,
      bitrateKbps: isFirst ? 900 : 2100,
      durationMs: 42000,
      fileSizeBytes: isFirst ? 4900000 : 11200000,
    );
  }

  @override
  Stream<CompareProgressEvent> analyzeVideoComparison({
    required String jobId,
    required CompareVideoSlot video1,
    required CompareVideoSlot video2,
    required int sampleCount,
  }) {
    lastSampleCount = sampleCount;
    if (holdForCancel) {
      heldController = StreamController<CompareProgressEvent>.broadcast();
      return heldController!.stream;
    }

    final frames = List.generate(
      sampleCount,
      (i) => CompareFrameItem(
        timestampMs: (i + 1) * 3200,
        timestampLabel: formatCompareTimestamp((i + 1) * 3200),
        frame1Bytes: _samplePng,
        frame2Bytes: _samplePng,
        heatmapBytes: _samplePng,
        sharpness1: 112,
        sharpness2: 159,
        blockiness1: 1.41,
        blockiness2: 1.06,
        winner: i == 2 ? 1 : 2,
      ),
    );

    return Stream.fromIterable([
      const CompareProgressEvent(
        progress: 0.5,
        stageLabel: 'جاري فحص لقطات الفيديو 2...',
        done: false,
      ),
      CompareProgressEvent(
        progress: 1.0,
        stageLabel: 'اكتملت المقارنة',
        done: true,
        report: CompareReport(
          video1Codec: 'H.264',
          video1Width: 1280,
          video1Height: 720,
          video1Fps: 30,
          video1BitrateKbps: 900,
          video2Codec: 'H.264',
          video2Width: 1280,
          video2Height: 720,
          video2Fps: 30,
          video2BitrateKbps: 2100,
          winner: 2,
          confidenceLabel: 'ثقة عالية',
          winCountVideo1: 1,
          winCountVideo2: sampleCount - 1,
          totalFrames: sampleCount,
          reasons: const [
            'دقة حقيقية 720p، والفيديو 1 مكبّر من ~480p',
            'الحدة أعلى بنسبة 42% (159 مقابل 112)',
            'تكتل الضغط أقل في الفيديو 2 (1.06 مقابل 1.41)',
          ],
          sharpness1: 112,
          sharpness2: 159,
          blockiness1: 1.41,
          blockiness2: 1.06,
          effectiveHeight1: 480,
          effectiveHeight2: 720,
          upscaled1: true,
          upscaled2: false,
          frames: frames,
        ),
      ),
    ]);
  }

  @override
  Future<bool> saveExportedBytes({
    required String suggestedFileName,
    required Uint8List bytes,
  }) async =>
      true;

  @override
  Future<PickedSearchFolder?> pickSearchFolder() async => null;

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
  }) async =>
      true;

  @override
  Future<DualPlayerSessionInfo> dualPlayerOpen({
    required String sessionId,
    required PickedMediaFile video1,
    required PickedMediaFile video2,
    required int maxWidth,
  }) =>
      throw UnimplementedError();

  @override
  Future<DualFramePairResult> dualPlayerSeek({
    required String sessionId,
    required int targetMs,
  }) =>
      throw UnimplementedError();

  @override
  Future<DualFramePairResult> dualPlayerStepNext({
    required String sessionId,
    required int targetMs,
  }) =>
      throw UnimplementedError();

  @override
  Future<void> dualPlayerClose(String sessionId) async {}

  @override
  Stream<DuplicateScanProgressEvent> scanDuplicatesDirectory({
    required String jobId,
    required String rootDir,
  }) =>
      const Stream.empty();

  @override
  Future<void> deleteDuplicateFile(String fullPath) async {}

  @override
  Future<void> cancelJob(String jobId) async {
    cancelCalled = true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName}');
}

void main() {
  testWidgets(
      'Compare desktop flow: verdict, 3 reasons, metrics table, 4 visual modes, FilterQuality.none > 2x',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final fakeEngine = _FakeCompareEngine();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          mediaEngineProvider.overrideWithValue(fakeEngine),
        ],
        child: const TamyizApp(shellKindOverride: PlatformShellKind.desktop),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text(AppRoute.compare.sidebarLabel).first);
    await tester.pumpAndSettle();

    // Pick Video 1 and Video 2
    await tester.tap(find.text('اختر الفيديو 1'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('اختر الفيديو 2'));
    await tester.pumpAndSettle();

    expect(find.text('clip_copy_a.mp4'), findsOneWidget);
    expect(find.text('clip_copy_b.mkv'), findsOneWidget);

    // Switch depth to accurate 30 then start comparison
    await tester.tap(find.text('دقيق · 30'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ابدأ المقارنة'));
    await tester.pumpAndSettle();

    expect(fakeEngine.lastSampleCount, 30);
    expect(find.text('الفيديو 2 أفضل'), findsOneWidget);
    expect(find.textContaining('ثقة عالية'), findsOneWidget);
    expect(find.text('~480p'), findsOneWidget);
    expect(find.text('720p'), findsOneWidget);
    expect(find.text('159'), findsOneWidget);
    expect(find.text('1.06'), findsOneWidget);

    // Zoom above 2x using '+' button twice (1 -> 1.5 -> 2.25)
    await tester.tap(find.text('+'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('+'));
    await tester.pumpAndSettle();

    expect(find.textContaining('بكسلات حقيقية'), findsOneWidget);
    final images = tester.widgetList<Image>(find.byType(Image)).toList();
    expect(images, isNotEmpty);
    expect(
      images.first.filterQuality,
      FilterQuality.none,
    );

    // Switch across all 4 visual modes
    await tester.tap(find.text('جنباً لجنب'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('خريطة الفرق'));
    await tester.pumpAndSettle();
    expect(find.text('خريطة الفرق'), findsNWidgets(2));

    // Space toggles to A/B mode
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pumpAndSettle();
    expect(find.text('2'), findsWidgets);
  });

  testWidgets('Compare mobile flow navigates Setup -> Cancel/Result -> Visual Compare',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final fakeEngine = _FakeCompareEngine()..holdForCancel = true;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          mediaEngineProvider.overrideWithValue(fakeEngine),
        ],
        child: const TamyizApp(shellKindOverride: PlatformShellKind.mobile),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text(AppRoute.compare.bottomNavLabel).last);
    await tester.pumpAndSettle();

    await tester.tap(find.text('الفيديو 1'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('الفيديو 2'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('ابدأ المقارنة'));
    await tester.tap(find.text('ابدأ المقارنة'));
    await tester.pump();
    fakeEngine.heldController!.add(
      const CompareProgressEvent(
        progress: 0.35,
        stageLabel: 'جاري فحص لقطات الفيديو 1...',
        done: false,
      ),
    );
    await tester.pump();

    expect(find.textContaining('35%'), findsOneWidget);
    await tester.ensureVisible(find.text('إلغاء'));
    await tester.tap(find.text('إلغاء'));
    await tester.pumpAndSettle();
    expect(fakeEngine.cancelCalled, isTrue);

    // Run full analysis to Result -> Visual Compare
    fakeEngine.holdForCancel = false;
    await tester.ensureVisible(find.text('ابدأ المقارنة'));
    await tester.tap(find.text('ابدأ المقارنة'));
    await tester.pumpAndSettle();

    expect(find.text('النتيجة'), findsOneWidget);
    expect(find.text('الفيديو 2 أفضل'), findsOneWidget);

    await tester.ensureVisible(find.text('المقارنة البصرية'));
    await tester.tap(find.text('المقارنة البصرية'));
    await tester.pumpAndSettle();

    expect(find.text('المقارنة البصرية'), findsOneWidget);
    expect(find.textContaining('اللقطة 1 من 12'), findsOneWidget);
  });
}
