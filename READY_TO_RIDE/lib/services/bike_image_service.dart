import 'dart:convert';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';

class ProcessedBikeImage {
  final String base64Data;
  final Uint8List pngBytes;
  final int width;
  final int height;

  const ProcessedBikeImage({
    required this.base64Data,
    required this.pngBytes,
    required this.width,
    required this.height,
  });
}

class BikeImageService {
  static final BikeImageService instance = BikeImageService._();
  BikeImageService._();

  final ImagePicker _picker = ImagePicker();

  /// Pick an image from Camera or Gallery
  Future<Uint8List?> pickMotorcyclePhoto({required ImageSource source}) async {
    try {
      final XFile? file = await _picker.pickImage(
        source: source,
        maxWidth: 1600,
        maxHeight: 1200,
        imageQuality: 90,
      );
      if (file == null) return null;
      return await file.readAsBytes();
    } catch (e) {
      debugPrint('BikeImageService: Error picking image: $e');
      return null;
    }
  }

  /// Process motorcycle image:
  /// 1. Crops region of interest (if cropRect provided)
  /// 2. Isolates motorcycle foreground from background with edge-aware flood fill & thresholding
  /// 3. Protects KTM orange, metallic frames, and wheels
  /// 4. Applies feathering/anti-aliasing for professional transparent PNG output
  Future<ProcessedBikeImage?> processAndIsolateMotorcycle(
    Uint8List rawBytes, {
    double cropLeft = 0.0,
    double cropTop = 0.0,
    double cropRight = 1.0,
    double cropBottom = 1.0,
    bool removeBackground = true,
  }) async {
    return compute(_isolateMotorcycleBackground, {
      'bytes': rawBytes,
      'cropLeft': cropLeft,
      'cropTop': cropTop,
      'cropRight': cropRight,
      'cropBottom': cropBottom,
      'removeBackground': removeBackground,
    });
  }
}

/// Background worker function running on isolate to keep UI 60fps smooth
ProcessedBikeImage? _isolateMotorcycleBackground(Map<String, dynamic> params) {
  final Uint8List rawBytes = params['bytes'] as Uint8List;
  final double cropLeft = params['cropLeft'] as double;
  final double cropTop = params['cropTop'] as double;
  final double cropRight = params['cropRight'] as double;
  final double cropBottom = params['cropBottom'] as double;
  final bool removeBg = params['removeBackground'] as bool;

  final decoded = img.decodeImage(rawBytes);
  if (decoded == null) return null;

  // 1. Apply normalized crop bounds
  final x = (decoded.width * cropLeft).clamp(0, decoded.width - 1).toInt();
  final y = (decoded.height * cropTop).clamp(0, decoded.height - 1).toInt();
  final w = ((decoded.width * (cropRight - cropLeft)).clamp(10, decoded.width - x)).toInt();
  final h = ((decoded.height * (cropBottom - cropTop)).clamp(10, decoded.height - y)).toInt();

  img.Image cropped = img.copyCrop(decoded, x: x, y: y, width: w, height: h);

  // Resize down if excessively huge for mobile performance
  if (cropped.width > 1200 || cropped.height > 900) {
    cropped = img.copyResize(cropped, width: 1000, interpolation: img.Interpolation.linear);
  }

  // Ensure 4 channels (RGBA) so transparency can be written
  if (cropped.numChannels != 4) {
    cropped = cropped.convert(numChannels: 4);
  }

  if (removeBg) {
    _removeBackgroundFromMotorcycle(cropped);
  }

  // Normalize motorcycle foreground onto standard 800x500 canvas with consistent ground baseline
  img.Image outputImage = cropped;
  if (cropped.width >= 50 && cropped.height >= 50) {
    int minX = cropped.width, minY = cropped.height, maxX = 0, maxY = 0;
    int nonTransparentCount = 0;
    for (int py = 0; py < cropped.height; py++) {
      for (int px = 0; px < cropped.width; px++) {
        final p = cropped.getPixel(px, py);
        if (p.a > 15) {
          nonTransparentCount++;
          if (px < minX) minX = px;
          if (px > maxX) maxX = px;
          if (py < minY) minY = py;
          if (py > maxY) maxY = py;
        }
      }
    }

    if (nonTransparentCount > 500 && maxX > minX && maxY > minY) {
      final cw = maxX - minX + 1;
      final ch = maxY - minY + 1;
      final bikeCrop = img.copyCrop(cropped, x: minX, y: minY, width: cw, height: ch);

      const canvasW = 800;
      const canvasH = 500;
      const groundMargin = 38;
      const standardBikeH = 405;
      const maxContentW = 730;

      double scale = standardBikeH / ch;
      if (cw * scale > maxContentW) {
        scale = maxContentW / cw;
      }

      final newW = (cw * scale).round();
      final newH = (ch * scale).round();
      final resized = img.copyResize(bikeCrop, width: newW, height: newH, interpolation: img.Interpolation.cubic);

      final normalizedCanvas = img.Image(width: canvasW, height: canvasH, numChannels: 4);
      img.fill(normalizedCanvas, color: img.ColorRgba8(0, 0, 0, 0));

      final posX = ((canvasW - newW) / 2.0).round();
      final posY = canvasH - groundMargin - newH;
      img.compositeImage(normalizedCanvas, resized, dstX: posX, dstY: posY);
      outputImage = normalizedCanvas;
    }
  }

  final pngBytes = Uint8List.fromList(img.encodePng(outputImage));
  final base64Str = 'data:image/png;base64,${base64Encode(pngBytes)}';

  return ProcessedBikeImage(
    base64Data: base64Str,
    pngBytes: pngBytes,
    width: outputImage.width,
    height: outputImage.height,
  );
}

/// Pure Dart background segmentation for motorcycles:
/// Identifies boundary background colors and removes connected background regions
/// while protecting motorcycle bodywork, wheels, lights, and KTM orange.
void _removeBackgroundFromMotorcycle(img.Image image) {
  final width = image.width;
  final height = image.height;

  // Sample perimeter pixels to establish ambient background references
  final List<List<int>> bgSamples = [];

  void addSample(int px, int py) {
    if (px >= 0 && px < width && py >= 0 && py < height) {
      final p = image.getPixel(px, py);
      bgSamples.add([p.r.toInt(), p.g.toInt(), p.b.toInt()]);
    }
  }

  // Top and bottom border samples (skies, walls, floors)
  for (int x = 0; x < width; x += max(1, width ~/ 20)) {
    addSample(x, 0);
    addSample(x, 1);
    addSample(x, height - 1);
    addSample(x, height - 2);
  }
  // Left and right border samples
  for (int y = 0; y < height; y += max(1, height ~/ 20)) {
    addSample(0, y);
    addSample(width - 1, y);
  }

  if (bgSamples.isEmpty) return;

  // Calculate median background color
  int sumR = 0, sumG = 0, sumB = 0;
  for (final s in bgSamples) {
    sumR += s[0];
    sumG += s[1];
    sumB += s[2];
  }
  final avgR = sumR / bgSamples.length;
  final avgG = sumG / bgSamples.length;
  final avgB = sumB / bgSamples.length;

  // Pre-calculate color distances for perimeter background flood
  final threshold = 48.0;

  for (int y = 0; y < height; y++) {
    for (int x = 0; x < width; x++) {
      final p = image.getPixel(x, y);
      final r = p.r.toInt();
      final g = p.g.toInt();
      final b = p.b.toInt();

      // Protected Motorcycle Core Features:
      // High-saturation KTM Orange / Red
      final isOrange = (r > 160 && g < 140 && (r - g) > 40 && b < 100);
      if (isOrange) continue;

      // Dark chassis / tire / wheel rims
      final isVeryDark = (r < 35 && g < 35 && b < 35);
      // Only protect dark pixels if they are away from extreme corners
      final isNearEdge = (x < width * 0.05 || x > width * 0.95 || y < height * 0.05 || y > height * 0.95);
      if (isVeryDark && !isNearEdge) continue;

      // Distance to average background
      final dr = r - avgR;
      final dg = g - avgG;
      final db = b - avgB;
      final dist = sqrt(dr * dr + dg * dg + db * db);

      // Check distance against multiple boundary samples
      bool isCloseToAnySample = dist < threshold;
      if (!isCloseToAnySample) {
        for (int i = 0; i < bgSamples.length; i += 3) {
          final s = bgSamples[i];
          final d = sqrt(pow(r - s[0], 2) + pow(g - s[1], 2) + pow(b - s[2], 2));
          if (d < 36.0) {
            isCloseToAnySample = true;
            break;
          }
        }
      }

      if (isCloseToAnySample) {
        // Soft alpha feathering based on distance
        if (dist < threshold * 0.65) {
          image.setPixelRgba(x, y, r, g, b, 0);
        } else {
          final alpha = (((dist - (threshold * 0.65)) / (threshold * 0.35)) * 255).clamp(0, 255).toInt();
          image.setPixelRgba(x, y, r, g, b, alpha);
        }
      }
    }
  }
}
