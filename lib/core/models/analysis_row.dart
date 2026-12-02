class AnalysisRow {
  const AnalysisRow({
    required this.id,
    required this.isVideo,
    required this.size,
    required this.hash,
    required this.blur,
    required this.width,
    required this.height,
    required this.createdMs,
  });

  final String id;
  final bool isVideo;
  final int size;
  final String hash;
  final double blur;
  final int width;
  final int height;
  final int createdMs;

  int get pixels => width * height;
  DateTime get created => DateTime.fromMillisecondsSinceEpoch(createdMs);

  Map<String, Object?> toMap() => {
        'asset_id': id,
        'kind': isVideo ? 2 : 1,
        'size': size,
        'hash': hash,
        'blur': blur,
        'width': width,
        'height': height,
        'created_ms': createdMs,
      };

  factory AnalysisRow.fromMap(Map<String, Object?> m) => AnalysisRow(
        id: m['asset_id']! as String,
        isVideo: (m['kind']! as num).toInt() == 2,
        size: (m['size']! as num).toInt(),
        hash: (m['hash'] as String?) ?? '',
        blur: ((m['blur'] as num?) ?? -1).toDouble(),
        width: ((m['width'] as num?) ?? 0).toInt(),
        height: ((m['height'] as num?) ?? 0).toInt(),
        createdMs: ((m['created_ms'] as num?) ?? 0).toInt(),
      );
}
