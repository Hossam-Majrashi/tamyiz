import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tamyiz/app.dart';
import 'package:tamyiz/features/compare/models/compare_models.dart';
import 'package:tamyiz/features/cover_editor/models/cover_editor_models.dart';
import 'package:tamyiz/features/cover_editor/services/cover_editor_controller.dart';
import 'package:tamyiz/features/deep_search/models/deep_search_models.dart';
import 'package:tamyiz/features/deep_search/widgets/deep_search_screen.dart';
import 'package:tamyiz/features/dual_player/models/dual_player_models.dart';
import 'package:tamyiz/features/duplicates/models/duplicates_models.dart';
import 'package:tamyiz/features/laqtat/models/laqtat_models.dart';
import 'package:tamyiz/platform/media_engine.dart';
import 'package:tamyiz/platform/platform_info.dart';

class _FakeDeepSearchEngine implements MediaEngine {
  bool holdForCancel = false;
  bool cancelCalled = false;
  StreamController<DeepSearchProgressEvent>? heldController;
  String? lastQuery;
  String? lastOpenedTarget;
  String? lastOpenedParent;
  bool? lastOpenedIsDir;

  @override
  Future<void> ensureInitialized() async {}

  @override
  Future<PickedMediaFile?> pickAudioOrVideoFile() async => null;

  @override
  Future<PickedMediaFile?> pickVideoFile() async => null;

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
      path: '/home/hossam/Documents/Archive',
      displayName: 'Archive',
    );
  }

  @override
  Stream<DeepSearchProgressEvent> deepSearchDirectory({
    required String jobId,
    required String rootDir,
    required String query,
  }) {
    lastQuery = query;
    if (holdForCancel) {
      heldController = StreamController<DeepSearchProgressEvent>.broadcast();
      return heldController!.stream;
    }

    final normQ = normalizeDeepSearchText(query);
    final all = const [
      DeepSearchHit(
        kind: DeepSearchMatchKind.folder,
        name: 'وثائق_الإدارة_العامة',
        fullPath: '/home/hossam/Documents/Archive/وثائق_الإدارة_العامة',
        parentDir: '/home/hossam/Documents/Archive',
        relativePath: './وثائق_الإدارة_العامة',
        lineNumber: 0,
        snippet: '',
      ),
      DeepSearchHit(
        kind: DeepSearchMatchKind.fileName,
        name: 'تقرير_إدارة_المشاريع.md',
        fullPath:
            '/home/hossam/Documents/Archive/وثائق_الإدارة_العامة/تقرير_إدارة_المشاريع.md',
        parentDir: '/home/hossam/Documents/Archive/وثائق_الإدارة_العامة',
        relativePath: './وثائق_الإدارة_العامة/تقرير_إدارة_المشاريع.md',
        lineNumber: 0,
        snippet: '',
      ),
      DeepSearchHit(
        kind: DeepSearchMatchKind.fileContent,
        name: 'محضر_الاجتماع.txt',
        fullPath: '/home/hossam/Documents/Archive/ملاحظات/محضر_الاجتماع.txt',
        parentDir: '/home/hossam/Documents/Archive/ملاحظات',
        relativePath: './ملاحظات/محضر_الاجتماع.txt',
        lineNumber: 18,
        snippet: '...تم اعتماد خطة الإدارة الفصلية ومراجعة الميزانية...',
      ),
    ];

    final matched = all
        .where(
          (h) =>
              normalizeDeepSearchText(h.name).contains(normQ) ||
              normalizeDeepSearchText(h.snippet).contains(normQ),
        )
        .toList();

    return Stream.fromIterable([
      DeepSearchProgressEvent(
        scannedFiles: 428,
        scannedDirs: 42,
        hits: matched,
        truncated: false,
        done: true,
      ),
    ]);
  }

  @override
  Future<bool> openFolderLocation({
    required String targetPath,
    required String parentDir,
    required bool isDirectory,
  }) async {
    lastOpenedTarget = targetPath;
    lastOpenedParent = parentDir;
    lastOpenedIsDir = isDirectory;
    return true;
  }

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
    heldController?.add(
      const DeepSearchProgressEvent(
        scannedFiles: 10,
        scannedDirs: 2,
        hits: [],
        truncated: false,
        done: true,
        error: 'CANCELLED',
      ),
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName}');
}

void main() {
  test('normalizeDeepSearchText unifies أ/إ/آ with ا, ة with ه, ى with ي', () {
    expect(normalizeDeepSearchText('الإدارة'), 'الاداره');
    expect(normalizeDeepSearchText('اداره'), 'اداره');
    expect(normalizeDeepSearchText('آمالٌ مُشرِقَة'), 'امال مشرقه');
    expect(normalizeDeepSearchText('مَدْرَسَة'), 'مدرسه');
    expect(normalizeDeepSearchText('مستشفى'), 'مستشفي');
  });

  testWidgets(
    'Deep Search desktop flow: pick folder, Arabic normalized search, filters, and double-click open folder',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final fake = _FakeDeepSearchEngine();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [mediaEngineProvider.overrideWithValue(fake)],
          child: const TamyizApp(shellKindOverride: PlatformShellKind.desktop),
        ),
      );
      await tester.pumpAndSettle();

      // Open Deep Search from sidebar
      await tester.tap(find.text('البحث الشامل').first);
      await tester.pumpAndSettle();

      expect(
        find.text('اختر مجلداً للبحث الشامل في كل ما بداخله'),
        findsOneWidget,
      );

      // Pick folder
      await tester.tap(find.text('اختيار مجلد').last);
      await tester.pumpAndSettle();
      expect(find.text('/home/hossam/Documents/Archive'), findsOneWidget);

      // Type "اداره" without hamza or taa-marbuta -> finds "الإدارة" / "إدارة"
      await tester.enterText(find.byType(TextField), 'اداره');
      await tester.tap(find.text('بحث'));
      await tester.pumpAndSettle();

      expect(fake.lastQuery, 'اداره');
      expect(find.text('وثائق_الإدارة_العامة'), findsOneWidget);
      expect(find.text('تقرير_إدارة_المشاريع.md'), findsOneWidget);
      expect(find.text('محضر_الاجتماع.txt'), findsOneWidget);

      // Filter by Content
      await tester.tap(find.text('المحتوى (1)'));
      await tester.pumpAndSettle();
      expect(find.text('وثائق_الإدارة_العامة'), findsNothing);
      expect(find.text('محضر_الاجتماع.txt'), findsOneWidget);

      // Filter back to All
      await tester.tap(find.text('الكل (3)'));
      await tester.pumpAndSettle();

      // Double-click result card to open containing folder location
      final cardFinder = find.text('تقرير_إدارة_المشاريع.md');
      await tester.tap(cardFinder);
      await tester.pump(kDoubleTapMinTime);
      await tester.tap(cardFinder);
      await tester.pumpAndSettle();

      expect(
        fake.lastOpenedTarget,
        '/home/hossam/Documents/Archive/وثائق_الإدارة_العامة/تقرير_إدارة_المشاريع.md',
      );
      expect(
        fake.lastOpenedParent,
        '/home/hossam/Documents/Archive/وثائق_الإدارة_العامة',
      );
      expect(fake.lastOpenedIsDir, isFalse);
    },
  );

  testWidgets(
    'Deep Search mobile flow supports layout & cancel off UI thread',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final fake = _FakeDeepSearchEngine()..holdForCancel = true;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [mediaEngineProvider.overrideWithValue(fake)],
          child: const TamyizApp(shellKindOverride: PlatformShellKind.mobile),
        ),
      );
      await tester.pumpAndSettle();

      final searchTab = find.text('البحث');
      await tester.ensureVisible(searchTab);
      await tester.pumpAndSettle();
      await tester.tap(searchTab);
      await tester.pumpAndSettle();

      await tester.tap(
        find.descendant(
          of: find.byType(DeepSearchScreen),
          matching: find.text('اختيار مجلد'),
        ).first,
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'اداره');
      await tester.pump();
      await tester.tap(find.text('بحث'));
      await tester.pump();

      expect(find.text('إلغاء'), findsOneWidget);
      await tester.tap(find.text('إلغاء'));
      await tester.pumpAndSettle();

      expect(fake.cancelCalled, isTrue);
      expect(find.text('تم إلغاء البحث'), findsOneWidget);
    },
  );
}
