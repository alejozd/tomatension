/// Bloque de texto reconocido por OCR, con su posición en la imagen.
///
/// Es una representación mínima e independiente del plugin de OCR usado,
/// para que la lógica de interpretación se pueda probar con datos
/// sintéticos sin depender de ML Kit ni de una cámara real.
class OcrTextBlock {
  const OcrTextBlock({
    required this.text,
    required this.left,
    required this.top,
    required this.right,
    required this.bottom,
  });

  final String text;
  final double left;
  final double top;
  final double right;
  final double bottom;

  double get centerX => (left + right) / 2;
  double get centerY => (top + bottom) / 2;
}

/// Resultado de interpretar la foto de un tensiómetro digital.
class BloodPressureReading {
  const BloodPressureReading({this.sistole, this.diastole, this.ritmoCardiaco});

  final int? sistole;
  final int? diastole;
  final int? ritmoCardiaco;

  bool get isComplete =>
      sistole != null && diastole != null && ritmoCardiaco != null;

  bool get isEmpty =>
      sistole == null && diastole == null && ritmoCardiaco == null;
}

/// Interpreta los bloques de texto detectados en la foto de un tensiómetro
/// digital (formato HomeLife y similares: etiquetas "SYS", "DIA" y "PULSE"
/// impresas junto a los valores grandes de 7 segmentos).
///
/// Para cada etiqueta busca, entre los bloques puramente numéricos de 2-3
/// dígitos, el más cercano que quede a su izquierda (así se descartan la
/// hora y la fecha, que quedan lejos en el eje horizontal aunque a veces
/// coincidan en altura con el pulso).
BloodPressureReading parseBloodPressureReading(List<OcrTextBlock> blocks) {
  final OcrTextBlock? sysLabel = _findLabel(blocks, 'SYS');
  final OcrTextBlock? diaLabel = _findLabel(blocks, 'DIA');
  final OcrTextBlock? pulseLabel = _findLabel(blocks, 'PULSE') ??
      _findLabel(blocks, 'PULS');

  final List<_NumericBlock> numericBlocks = blocks
      .map(_asNumericBlock)
      .whereType<_NumericBlock>()
      .toList();

  return BloodPressureReading(
    sistole: _closestValueLeftOf(sysLabel, numericBlocks),
    diastole: _closestValueLeftOf(diaLabel, numericBlocks),
    ritmoCardiaco: _closestValueLeftOf(pulseLabel, numericBlocks),
  );
}

OcrTextBlock? _findLabel(List<OcrTextBlock> blocks, String keyword) {
  for (final block in blocks) {
    if (block.text.toUpperCase().contains(keyword)) {
      return block;
    }
  }
  return null;
}

class _NumericBlock {
  const _NumericBlock(this.value, this.block);

  final int value;
  final OcrTextBlock block;
}

_NumericBlock? _asNumericBlock(OcrTextBlock block) {
  final String normalized = block.text
      .trim()
      .replaceAll(RegExp('[oO]'), '0')
      .replaceAll(RegExp('[lI]'), '1');

  if (!RegExp(r'^\d{2,3}$').hasMatch(normalized)) {
    return null;
  }

  return _NumericBlock(int.parse(normalized), block);
}

int? _closestValueLeftOf(
  OcrTextBlock? label,
  List<_NumericBlock> numericBlocks,
) {
  if (label == null) return null;

  _NumericBlock? best;
  double bestDistance = double.infinity;

  for (final candidate in numericBlocks) {
    if (candidate.block.centerX >= label.centerX) continue;

    final double dx = candidate.block.centerX - label.centerX;
    final double dy = candidate.block.centerY - label.centerY;
    final double distance = dx * dx + dy * dy;

    if (distance < bestDistance) {
      bestDistance = distance;
      best = candidate;
    }
  }

  return best?.value;
}
