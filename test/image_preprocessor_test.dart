import 'dart:typed_data';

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

  group('preprocessPhotoBytes', () {
    test('devuelve un JPG en grises del mismo tamaño', () {
      final photo = img.Image(width: 40, height: 20);
      img.fill(photo, color: img.ColorRgb8(200, 50, 10));

      final result = preprocessPhotoBytes(img.encodeJpg(photo));
      final decoded = img.decodeJpg(result!)!;
      final pixel = decoded.getPixel(20, 10);

      expect(decoded.width, 40);
      expect(decoded.height, 20);
      expect((pixel.r - pixel.g).abs(), lessThanOrEqualTo(2));
      expect((pixel.g - pixel.b).abs(), lessThanOrEqualTo(2));
    });

    test('endereza la foto según la orientación de la cámara', () {
      final photo = img.Image(width: 40, height: 20);
      photo.exif.imageIfd.orientation = 6; // girada 90 grados

      final result = preprocessPhotoBytes(img.encodeJpg(photo));
      final decoded = img.decodeJpg(result!)!;

      expect(decoded.width, 20);
      expect(decoded.height, 40);
      expect(decoded.exif.imageIfd.orientation ?? 1, 1);
    });

    test('devuelve null si los bytes no son una imagen', () {
      expect(preprocessPhotoBytes(Uint8List.fromList([1, 2, 3])), isNull);
      expect(preprocessPhotoBytes(Uint8List(0)), isNull);
    });
  });
}
