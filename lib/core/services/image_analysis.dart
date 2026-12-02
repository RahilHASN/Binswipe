import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// Variance of the Laplacian below this value is treated as "likely blurry".
/// Measured on a 128x128 grayscale thumbnail, so the scale is fixed.
const double kBlurThreshold = 60;

class ImageStats {
  const ImageStats(this.hash, this.blur);
  final String hash; // 64-bit difference hash, 16 hex chars ('' if undecodable)
  final double blur; // variance of Laplacian (-1 if undecodable)
}

/// Pure function, safe to run through `compute` (separate isolate).
ImageStats analyzeThumbnail(Uint8List bytes) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) return const ImageStats('', -1);

  // --- blur: variance of Laplacian on 128x128 luminance
  const n = 128;
  final g = img.copyResize(decoded,
      width: n, height: n, interpolation: img.Interpolation.average);
  final lum = List<double>.filled(n * n, 0);
  for (var y = 0; y < n; y++) {
    for (var x = 0; x < n; x++) {
      lum[y * n + x] = g.getPixel(x, y).luminance.toDouble();
    }
  }
  var sum = 0.0, sumSq = 0.0, count = 0;
  for (var y = 1; y < n - 1; y++) {
    for (var x = 1; x < n - 1; x++) {
      final i = y * n + x;
      final lap = lum[i - n] + lum[i + n] + lum[i - 1] + lum[i + 1] - 4 * lum[i];
      sum += lap;
      sumSq += lap * lap;
      count++;
    }
  }
  final mean = sum / count;
  final blur = sumSq / count - mean * mean;

  // --- dHash: 9x8 grayscale, compare horizontal neighbours
  final s = img.copyResize(decoded,
      width: 9, height: 8, interpolation: img.Interpolation.average);
  var hi = 0, lo = 0, bit = 0;
  for (var y = 0; y < 8; y++) {
    for (var x = 0; x < 8; x++) {
      final a = s.getPixel(x, y).luminance;
      final b = s.getPixel(x + 1, y).luminance;
      final v = a > b ? 1 : 0;
      if (bit < 32) {
        hi = (hi << 1) | v;
      } else {
        lo = (lo << 1) | v;
      }
      bit++;
    }
  }
  final hash = hi.toRadixString(16).padLeft(8, '0') + lo.toRadixString(16).padLeft(8, '0');
  return ImageStats(hash, blur);
}
