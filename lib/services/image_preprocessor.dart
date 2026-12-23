import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// Convierte la foto a escala de grises y aumenta su contraste antes de
/// pasarla a ML Kit. En las pruebas reales, ML Kit lee bien las etiquetas
/// impresas (SYS/DIA/PUL) pero falla con frecuencia en los dígitos grandes
/// de la pantalla LCD, sobre todo con brillo o reflejos; resaltar el
/// contraste ayuda a separar los segmentos oscuros del fondo.
img.Image preprocessForOcr(img.Image image, {num contrastLevel = 150}) {
  final grayscale = img.grayscale(image);
  return img.contrast(grayscale, contrast: contrastLevel);
}

/// Aplica [preprocessForOcr] a los bytes de una foto y devuelve un JPG nuevo.
///
/// Devuelve `null` si los bytes no son una imagen que se pueda leer. Aplica
/// antes la orientación que guarda la cámara (EXIF), para que ML Kit reciba
/// la foto derecha. Es lenta en fotos grandes: conviene llamarla fuera del
/// hilo de la interfaz.
Uint8List? preprocessPhotoBytes(Uint8List bytes) {
  final img.Image? decoded;
  try {
    decoded = img.decodeImage(bytes);
  } catch (_) {
    // Un archivo dañado puede lanzar una excepción en vez de devolver null.
    return null;
  }
  if (decoded == null) return null;

  final upright = img.bakeOrientation(decoded);
  return img.encodeJpg(preprocessForOcr(upright), quality: 95);
}
