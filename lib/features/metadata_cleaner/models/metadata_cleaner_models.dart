import 'dart:typed_data';

class MetadataTagEntry {
  const MetadataTagEntry({
    required this.scope,
    required this.key,
    required this.value,
    required this.isSensitive,
  });

  final String scope;
  final String key;
  final String value;
  final bool isSensitive;
}

class MetadataInspectData {
  const MetadataInspectData({
    required this.fileName,
    required this.formatName,
    required this.sizeBytes,
    required this.sensitiveCount,
    required this.tags,
    required this.cleanSupported,
  });

  final String fileName;
  final String formatName;
  final int sizeBytes;
  final int sensitiveCount;
  final List<MetadataTagEntry> tags;
  final bool cleanSupported;
}

class MetadataCleanOutput {
  const MetadataCleanOutput({
    required this.outputSizeBytes,
    this.outputPath,
    this.outputBytes,
  });

  final int outputSizeBytes;
  final String? outputPath;
  final Uint8List? outputBytes;
}
