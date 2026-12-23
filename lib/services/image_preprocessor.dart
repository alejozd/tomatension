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
