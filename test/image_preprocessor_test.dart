import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:tomatension/services/image_preprocessor.dart';

void main() {
  group('preprocessForOcr', () {
    test('convierte la imagen a escala de grises', () {
      final image = img.Image(width: 1, height: 1);
      image.setPixelRgb(0, 0, 200, 50, 10);

      final result = preprocessForOcr(image);
      final pixel = result.getPixel(0, 0);

      expect(pixel.r, pixel.g);
      expect(pixel.g, pixel.b);
    });

    test('aumenta el contraste: un gris oscuro se oscurece más', () {
      final image = img.Image(width: 1, height: 1);
      image.setPixelRgb(0, 0, 90, 90, 90);

      final result = preprocessForOcr(image, contrastLevel: 200);

      expect(result.getPixel(0, 0).r, lessThan(90));
    });

    test('aumenta el contraste: un gris claro se aclara más', () {
      final image = img.Image(width: 1, height: 1);
      image.setPixelRgb(0, 0, 180, 180, 180);

      final result = preprocessForOcr(image, contrastLevel: 200);

      expect(result.getPixel(0, 0).r, greaterThan(180));
    });
  });
}
