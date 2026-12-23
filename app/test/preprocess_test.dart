import 'dart:typed_data';

import 'package:ekboond_app/services/weed_detector.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

/// The model must see the middle of the photo, also after a white paper
/// border has been trimmed off.
void main() {
  const int size = 64;

  /// A [width] x [height] subject, dark red on the left half and dark green
  /// on the right half, with white borders of the given widths.
  Uint8List photo(
    int width,
    int height, {
    int left = 0,
    int top = 0,
    int right = 0,
    int bottom = 0,
  }) {
    final img.Image page =
        img.Image(width: left + width + right, height: top + height + bottom)
          ..clear(img.ColorRgb8(255, 255, 255));
    for (int y = 0; y < height; y++) {
      for (int x = 0; x < width; x++) {
        final bool redHalf = x < width ~/ 2;
        page.setPixelRgb(left + x, top + y, redHalf ? 120 : 0, redHalf ? 0 : 120, 0);
      }
    }
    return img.encodePng(page);
  }

  /// Red and green at one pixel of the model input.
  (double, double) at(Float32List input, int x, int y) {
    final int i = (y * size + x) * 3;
    return (input[i], input[i + 1]);
  }

  void expectCentred(Uint8List bytes) {
    final Map<String, Object> result =
        preprocessPhoto(<String, Object>{'bytes': bytes, 'size': size});
    final Float32List input = result['input']! as Float32List;

    for (final int y in <int>[4, size ~/ 2, size - 5]) {
      final (double leftR, double leftG) = at(input, size ~/ 2 - 6, y);
      final (double rightR, double rightG) = at(input, size ~/ 2 + 6, y);
      expect(leftR, greaterThan(leftG), reason: 'left of centre, row $y');
      expect(rightG, greaterThan(rightR), reason: 'right of centre, row $y');
    }
  }

  test('a photo with no border is cropped around its centre', () {
    expectCentred(photo(400, 200));
  });

  test('a photo with an even white border is cropped around its centre', () {
    expectCentred(photo(400, 200, left: 150, top: 150, right: 150, bottom: 150));
  });

  test('a photo with an uneven white border is cropped around its centre', () {
    expectCentred(photo(400, 200, left: 40, top: 20, right: 260, bottom: 200));
  });
}
