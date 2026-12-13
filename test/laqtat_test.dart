import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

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

class _FakeLaqtatEngine implements MediaEngine {
  PickedMediaFile? nextPickedVideo;
  int lastCount = 0;
  bool lastHighQuality = false;
  int lastSeed = -1;
  bool? lastExportIsPng;
  String? lastSavedFileName;
  bool cancelCalled = false;
  bool holdStreamForCancelTest = false;
  StreamController<LaqtatExtractProgressEvent>? heldController;

  @override
  Future<void> ensureInitialized() async {}

  @override
  Future<PickedMediaFile?> pickAudioOrVideoFile() async => null;

  @override
  Future<PickedMediaFile?> pickVideoFile() async => nextPickedVideo;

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
  }) {
    lastCount = count;
    lastHighQuality = highQuality;
    lastSeed = seed;

    if (holdStreamForCancelTest) {
      heldController = StreamController<LaqtatExtractProgressEvent>.broadcast();
      return heldController!.stream;
    }

    final frames = List.generate(
      count,
      (i) => LaqtatFrameTile(
        timestampMs: (i + 1) * 2300,
        timestampLabel: formatLaqtatTimestamp((i + 1) * 2300),
        jpegBytes: _samplePng,
        width: highQuality ? 960 : 480,
        height: highQuality ? 540 : 270,
      ),
    );

    return Stream.fromIterable([
      const LaqtatExtractProgressEvent(progress: 0.5, done: false),
      LaqtatExtractProgressEvent(
        progress: 1.0,
        done: true,
        result: LaqtatProjectResult(
          fileName: video.fileName,
          filePath: video.filePath,
          durationMs: 39300,
          videoWidth: 1280,
          videoHeight: 720,
          frames: frames,
        ),
      ),
    ]);
  }

  @override
  Future<Uint8List> exportLaqtatSheet({
    required List<LaqtatFrameTile> frames,
    required bool isPng,
  }) async {
    lastExportIsPng = isPng;
    return _samplePng;
  }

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
  }) async {
    lastSavedFileName = suggestedFileName;
    return true;
  }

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
      'Laqtat desktop flow: extract 16 frames, switch 4/8/high quality, R regenerate, export PNG & JPG',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final fakeEngine = _FakeLaqtatEngine()
      ..nextPickedVideo = const PickedMediaFile(
        fileName: 'lecture.mp4',
        filePath: '/tmp/lecture.mp4',
      );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          mediaEngineProvider.overrideWithValue(fakeEngine),
        ],
        child: const TamyizApp(shellKindOverride: PlatformShellKind.desktop),
      ),
    );
    await tester.pumpAndSettle();

    // Open Laqtat from sidebar
    await tester.tap(find.text(AppRoute.laqtat.sidebarLabel).first);
    await tester.pumpAndSettle();

    // Pick video
    await tester.tap(find.text('فتح فيديو').last);
    await tester.pumpAndSettle();

    expect(fakeEngine.lastCount, 16);
    expect(fakeEngine.lastHighQuality, isFalse);
    expect(fakeEngine.lastSeed, 0);
    expect(find.text('lecture.mp4'), findsOneWidget);
    expect(find.text('16 لقطة'), findsOneWidget);
    expect(find.textContaining('1280×720', findRichText: true), findsOneWidget);
    expect(find.text('00:02.3'), findsWidgets);

    // Switch to 8 frames
    await tester.ensureVisible(find.text('8'));
    await tester.tap(find.text('8'));
    await tester.pumpAndSettle();
    expect(fakeEngine.lastCount, 8);
    expect(find.text('8 لقطة'), findsOneWidget);

    // Switch quality to High
    await tester.ensureVisible(find.text('عالية'));
    await tester.tap(find.text('عالية'));
    await tester.pumpAndSettle();
    expect(fakeEngine.lastHighQuality, isTrue);

    // Regenerate via R keyboard shortcut
    await tester.sendKeyEvent(LogicalKeyboardKey.keyR);
    await tester.pumpAndSettle();
    expect(fakeEngine.lastSeed, 1);

    // Export PNG & JPG
    await tester.ensureVisible(find.text('تنزيل PNG'));
    await tester.tap(find.text('تنزيل PNG'));
    await tester.pumpAndSettle();
    expect(fakeEngine.lastExportIsPng, isTrue);
    expect(fakeEngine.lastSavedFileName, 'lecture_laqtat_8.png');

    await tester.ensureVisible(find.text('JPG'));
    await tester.tap(find.text('JPG'));
    await tester.pumpAndSettle();
    expect(fakeEngine.lastExportIsPng, isFalse);
    expect(fakeEngine.lastSavedFileName, 'lecture_laqtat_8.jpg');

    // Clear project
    await tester.ensureVisible(find.text('حذف'));
    await tester.tap(find.text('حذف'));
    await tester.pumpAndSettle();
    expect(find.text('اختر فيديو لاستخراج شبكة اللقطات'), findsOneWidget);
  });

  testWidgets('Laqtat mobile flow supports progress & cancel off UI thread',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final fakeEngine = _FakeLaqtatEngine()
      ..nextPickedVideo = const PickedMediaFile(
        fileName: 'clip.mp4',
        filePath: '/tmp/clip.mp4',
      )
      ..holdStreamForCancelTest = true;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          mediaEngineProvider.overrideWithValue(fakeEngine),
        ],
        child: const TamyizApp(shellKindOverride: PlatformShellKind.mobile),
      ),
    );
    await tester.pumpAndSettle();

    final laqtatTab = find.text(AppRoute.laqtat.bottomNavLabel).last;
    await tester.ensureVisible(laqtatTab);
    await tester.pumpAndSettle();
    await tester.tap(laqtatTab);
    await tester.pumpAndSettle();

    await tester.tap(find.text('فتح فيديو').last);
    await tester.pump();
    fakeEngine.heldController!.add(
      const LaqtatExtractProgressEvent(progress: 0.25, done: false),
    );
    await tester.pump();

    expect(find.textContaining('25%'), findsOneWidget);
    await tester.tap(find.text('إلغاء'));
    await tester.pumpAndSettle();

    expect(fakeEngine.cancelCalled, isTrue);
    await fakeEngine.heldController!.close();
  });
}
