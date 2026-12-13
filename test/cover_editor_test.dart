import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tamyiz/app.dart';
import 'package:tamyiz/core/navigation/app_route.dart';
import 'package:tamyiz/features/compare/models/compare_models.dart';
import 'package:tamyiz/features/cover_editor/models/cover_editor_models.dart';
import 'package:tamyiz/features/cover_editor/services/cover_editor_controller.dart';
import 'package:tamyiz/features/cover_editor/widgets/cover_editor_screen.dart';
import 'package:tamyiz/features/deep_search/models/deep_search_models.dart';
import 'package:tamyiz/features/dual_player/models/dual_player_models.dart';
import 'package:tamyiz/features/duplicates/models/duplicates_models.dart';
import 'package:tamyiz/features/laqtat/models/laqtat_models.dart';
import 'package:tamyiz/platform/media_engine.dart';
import 'package:tamyiz/platform/platform_info.dart';

// 1x1 transparent PNG
final Uint8List _samplePng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=',
);

class _FakeMediaEngine implements MediaEngine {
  PickedMediaFile? nextPickedMedia;
  CoverMediaInfo? nextProbeResult;
  PickedImageFile? nextPickedImage;
  InspectedImageResult? nextInspectResult;
  InspectedImageResult? nextCapturedFrame;
  bool downloadCalled = false;
  String? lastDownloadedName;
  bool cancelCalled = false;
  CoverPendingAction? lastSavedAction;
  String? lastSavedTitle;

  final StreamController<CoverSaveProgressEvent> saveStreamController =
      StreamController<CoverSaveProgressEvent>.broadcast();

  @override
  Future<void> ensureInitialized() async {}

  @override
  Future<PickedMediaFile?> pickAudioOrVideoFile() async => nextPickedMedia;

  @override
  Future<PickedMediaFile?> pickVideoFile() async => nextPickedMedia;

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
  Future<PickedImageFile?> pickCoverImageFile() async => nextPickedImage;

  @override
  Future<CoverMediaInfo> probeMedia({
    required String fileName,
    String? filePath,
    Uint8List? fileBytes,
  }) async {
    return nextProbeResult!;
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
    return nextCapturedFrame ??
        InspectedImageResult(
          bytes: _samplePng,
          width: 480,
          height: 270,
          mime: 'image/png',
        );
  }

  @override
  Future<InspectedImageResult> inspectCoverImage(Uint8List bytes) async {
    return nextInspectResult ??
        InspectedImageResult(
          bytes: bytes,
          width: 600,
          height: 800,
          mime: 'image/png',
        );
  }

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
  }) {
    lastSavedAction = coverAction;
    lastSavedTitle = title;
    return saveStreamController.stream;
  }

  @override
  Future<bool> saveExportedBytes({
    required String suggestedFileName,
    required Uint8List bytes,
  }) async {
    downloadCalled = true;
    lastDownloadedName = suggestedFileName;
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
  testWidgets('Cover Editor audio workflow: cover toggle, replace, download, delete, save & cancel',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final fakeEngine = _FakeMediaEngine()
      ..nextPickedMedia = const PickedMediaFile(
        fileName: 'nasheed.mp3',
        filePath: '/tmp/nasheed.mp3',
      )
      ..nextProbeResult = CoverMediaInfo(
        fileName: 'nasheed.mp3',
        filePath: '/tmp/nasheed.mp3',
        formatName: 'MP3',
        isVideo: false,
        durationMs: 367000,
        bitrateKbps: 128,
        videoWidth: 0,
        videoHeight: 0,
        title: 'السعادة',
        artist: 'سمير البشيري',
        album: 'أيام',
        coverBytes: _samplePng,
        coverWidth: 960,
        coverHeight: 1280,
        coverMime: 'image/png',
      )
      ..nextPickedImage = PickedImageFile(
        fileName: 'new_cover.png',
        bytes: _samplePng,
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

    // Open Cover Editor from sidebar
    await tester.tap(find.text(AppRoute.coverEditor.sidebarLabel).first);
    await tester.pumpAndSettle();

    // Pick file
    await tester.tap(find.text('فتح ملف').last);
    await tester.pumpAndSettle();

    expect(find.text('nasheed.mp3'), findsOneWidget);
    expect(find.text('MP3'), findsOneWidget);
    expect(find.text('128 kbps'), findsOneWidget);
    expect(find.textContaining('960×1280'), findsOneWidget);
    expect(find.text('التقاط إطار كغلاف'), findsNothing);

    // Toggle contain / fill
    await tester.tap(find.text('ملء الإطار'));
    await tester.pumpAndSettle();

    // Download cover
    await tester.tap(find.text('تنزيل الغلاف'));
    await tester.pumpAndSettle();
    expect(fakeEngine.downloadCalled, isTrue);
    expect(fakeEngine.lastDownloadedName, 'nasheed_cover.png');

    // Pick new cover image
    await tester.tap(find.text('اختيار صورة جديدة'));
    await tester.pumpAndSettle();
    expect(find.textContaining('600×800'), findsOneWidget);

    // Delete cover
    await tester.tap(find.text('حذف'));
    await tester.pumpAndSettle();
    expect(find.text('لا يوجد غلاف'), findsOneWidget);

    // Save & cancel off UI thread
    await tester.tap(find.text('حفظ التعديلات في الملف'));
    await tester.pump();
    fakeEngine.saveStreamController.add(
      const CoverSaveProgressEvent(progress: 0.4, done: false),
    );
    await tester.pump();

    expect(fakeEngine.lastSavedAction, CoverPendingAction.delete);
    expect(find.textContaining('40%'), findsOneWidget);
    await tester.tap(find.text('إلغاء'));
    await tester.pump();
    expect(fakeEngine.cancelCalled, isTrue);

    fakeEngine.saveStreamController.add(
      const CoverSaveProgressEvent(
        progress: 0,
        done: true,
        error: 'CANCELLED',
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('تم إلغاء الحفظ'), findsOneWidget);
  });

  testWidgets('Cover Editor video workflow shows frame capture slider on mobile',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final fakeEngine = _FakeMediaEngine()
      ..nextPickedMedia = const PickedMediaFile(
        fileName: 'lecture.mp4',
        filePath: '/tmp/lecture.mp4',
      )
      ..nextProbeResult = CoverMediaInfo(
        fileName: 'lecture.mp4',
        filePath: '/tmp/lecture.mp4',
        formatName: 'MP4',
        isVideo: true,
        durationMs: 1845000,
        bitrateKbps: 1500,
        videoWidth: 1280,
        videoHeight: 720,
        title: 'محاضرة',
        artist: '',
        album: '',
        coverBytes: _samplePng,
        coverWidth: 480,
        coverHeight: 280,
        coverMime: 'image/png',
      );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          mediaEngineProvider.overrideWithValue(fakeEngine),
        ],
        child: const TamyizApp(shellKindOverride: PlatformShellKind.mobile),
      ),
    );
    await tester.pumpAndSettle();

    // Open Cover Editor from bottom navigation
    final coverTab = find.text(AppRoute.coverEditor.bottomNavLabel);
    await tester.ensureVisible(coverTab);
    await tester.pumpAndSettle();
    await tester.tap(coverTab);
    await tester.pumpAndSettle();

    await tester.tap(
      find.descendant(
        of: find.byType(CoverEditorScreen),
        matching: find.text('فتح ملف'),
      ).first,
    );
    await tester.pumpAndSettle();

    expect(find.text('MP4 · فيديو'), findsOneWidget);
    expect(find.text('1280×720'), findsOneWidget);
    expect(find.text('التقاط إطار كغلاف'), findsOneWidget);
    expect(find.byType(Slider), findsOneWidget);
    expect(find.text('استخدام هذا الإطار'), findsOneWidget);

    await tester.tap(find.text('استخدام هذا الإطار'));
    await tester.pumpAndSettle();
    expect(find.textContaining('480×270'), findsOneWidget);
  });
}
