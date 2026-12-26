import '../utils/reading_validation.dart';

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
  double get width => right - left;
  double get height => bottom - top;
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

  int get _detectedCount =>
      [sistole, diastole, ritmoCardiaco].whereType<int>().length;
}

/// Elige entre la lectura de la foto original y la de la foto procesada.
///
/// Gana la que detectó más valores; en empate, la original. No se combinan
/// campos de una y otra: si las dos lecturas no coinciden, mezclarlas podría
/// dar una medición que nunca apareció en la pantalla.
BloodPressureReading pickBestReading(
  BloodPressureReading original,
  BloodPressureReading processed,
) =>
    processed._detectedCount > original._detectedCount ? processed : original;

/// Interpreta los bloques de texto detectados en la foto de un tensiómetro
/// digital (formato HomeLife y similares: etiquetas "SYS", "DIA" y "PULSE" o "PUL"
/// impresas junto a los valores grandes de 7 segmentos).
///
/// Para cada etiqueta busca, entre los bloques puramente numéricos de 2-3
/// dígitos, el más cercano que quede a su izquierda (así se descartan la
/// hora y la fecha, que quedan lejos en el eje horizontal aunque a veces
/// coincidan en altura con el pulso). La asignación es global y sin
/// repetición: un mismo bloque numérico no puede quedar asignado a dos
/// etiquetas. Sin esto, si el OCR solo logra leer un número (los dígitos de
/// 7 segmentos suelen confundir al reconocedor de texto genérico), ese único
/// valor terminaba siendo el "más cercano" de las tres etiquetas y se repetía
/// en sistole, diastole y pulso en lugar de dejar los otros dos en null.
BloodPressureReading parseBloodPressureReading(List<OcrTextBlock> blocks) {
  final OcrTextBlock? sysLabel = _findLabel(blocks, 'SYS');
  final OcrTextBlock? diaLabel = _findLabel(blocks, 'DIA');
  // Cubre "PUL", "PUL/min", "PULSE" y "PULSO".
  final OcrTextBlock? pulseLabel = _findLabel(blocks, 'PUL');

  final List<_NumericBlock> numericBlocks = blocks
      .map(_asNumericBlock)
      .whereType<_NumericBlock>()
      .toList();

  final Map<String, int> assignments = _assignClosestUnique(
    {
      'sistole': sysLabel,
      'diastole': diaLabel,
      'ritmoCardiaco': pulseLabel,
    },
    numericBlocks,
  );

  // Un valor poco creíble suele ser un dígito mal leído: es mejor dejarlo
  // vacío para que se escriba a mano.
  int? sistole = _usualOrNull(assignments['sistole'], sistoleRange);
  int? diastole = _usualOrNull(assignments['diastole'], diastoleRange);
  if (sistole != null && diastole != null && diastole >= sistole) {
    // Alguno de los dos está mal y no se sabe cuál.
    sistole = null;
    diastole = null;
  }

  return BloodPressureReading(
    sistole: sistole,
    diastole: diastole,
    ritmoCardiaco: _usualOrNull(assignments['ritmoCardiaco'], ritmoRange),
  );
}

int? _usualOrNull(int? value, ReadingRange range) =>
    value != null && range.isUsual(value) ? value : null;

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

class _Pairing {
  const _Pairing(this.labelKey, this.candidate, this.distance);

  final String labelKey;
  final _NumericBlock candidate;
  final double distance;
}

/// Cuántas veces el ancho de la etiqueta se tolera como separación
/// horizontal máxima entre una etiqueta y su valor numérico. El hueco real
/// entre el dígito y su etiqueta (SYS/DIA/PULSE) en la pantalla del
/// tensiómetro es de 1-2 veces el ancho de la etiqueta; la hora/fecha, que
/// está en una columna completamente distinta, queda mucho más lejos. Este
/// límite evita que, si el OCR no logra leer el número real de un campo, se
/// le asigne por descarte un bloque numérico ajeno (como la fecha) que
/// simplemente resultó ser el "menos lejano" de los que quedaban libres.
const double _maxLabelWidthMultiplier = 3;

/// Margen vertical, como fracción de la altura del número, para fotos algo
/// inclinadas. La etiqueta debe quedar a la altura de su número: sin esto, si
/// no se leía la diastólica, su etiqueta tomaba el pulso de la fila de abajo.
const double _rowTolerance = 0.25;

bool _isSameRow(OcrTextBlock label, OcrTextBlock number) {
  final double margin = number.height * _rowTolerance;
  return label.centerY >= number.top - margin && label.centerY <= number.bottom + margin;
}

/// Asigna a cada etiqueta el bloque numérico a su izquierda más cercano,
/// de forma global: procesa todos los pares (etiqueta, candidato) del más
/// cercano al más lejano y descarta los que ya tengan alguno de los dos
/// lados ocupado. Así un mismo número nunca queda asignado a dos etiquetas.
Map<String, int> _assignClosestUnique(
  Map<String, OcrTextBlock?> labels,
  List<_NumericBlock> numericBlocks,
) {
  final List<_Pairing> pairings = [];

  for (final entry in labels.entries) {
    final OcrTextBlock? label = entry.value;
    if (label == null) continue;

    for (final candidate in numericBlocks) {
      if (candidate.block.centerX >= label.centerX) continue;

      final double dx = candidate.block.centerX - label.centerX;
      if (dx.abs() > label.width * _maxLabelWidthMultiplier) continue;

      if (!_isSameRow(label, candidate.block)) continue;

      final double dy = candidate.block.centerY - label.centerY;
      pairings.add(_Pairing(entry.key, candidate, dx * dx + dy * dy));
    }
  }

  pairings.sort((a, b) => a.distance.compareTo(b.distance));

  final Map<String, int> assignments = {};
  final Set<_NumericBlock> usedCandidates = {};

  for (final pairing in pairings) {
    if (assignments.containsKey(pairing.labelKey)) continue;
    if (usedCandidates.contains(pairing.candidate)) continue;

    assignments[pairing.labelKey] = pairing.candidate.value;
    usedCandidates.add(pairing.candidate);
  }

  return assignments;
}
