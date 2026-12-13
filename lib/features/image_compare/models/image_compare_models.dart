import 'dart:typed_data';

enum ImageCompareVisualMode { wipe, sideBySide, abToggle, heatmap }

class ImageCompareData {
  const ImageCompareData({
    required this.nameA,
    required this.nameB,
    required this.widthA,
    required this.heightA,
    required this.widthB,
    required this.heightB,
    required this.sizeABytes,
    required this.sizeBBytes,
    required this.psnrDb,
    required this.ssimApprox,
    required this.sharpnessA,
    required this.sharpnessB,
    required this.meanPixelDiff,
    required this.pngA,
    required this.pngB,
    required this.heatmapPng,
    required this.summary,
  });

  final String nameA;
  final String nameB;
  final int widthA;
  final int heightA;
  final int widthB;
  final int heightB;
  final int sizeABytes;
  final int sizeBBytes;
  final double psnrDb;
  final double ssimApprox;
  final double sharpnessA;
  final double sharpnessB;
  final double meanPixelDiff;
  final Uint8List pngA;
  final Uint8List pngB;
  final Uint8List heatmapPng;
  final String summary;
}
