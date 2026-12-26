/// Rango de un valor: [min]-[max] es lo que se acepta y [usualMin]-[usualMax]
/// lo habitual. Lo que cae entre ambos es raro pero posible.
class ReadingRange {
  const ReadingRange(this.min, this.max, this.usualMin, this.usualMax);

  final int min;
  final int max;
  final int usualMin;
  final int usualMax;

  bool accepts(int value) => value >= min && value <= max;
  bool isUsual(int value) => value >= usualMin && value <= usualMax;
}

const ReadingRange sistoleRange = ReadingRange(40, 300, 60, 260);
const ReadingRange diastoleRange = ReadingRange(20, 200, 40, 180);
const ReadingRange ritmoRange = ReadingRange(20, 250, 30, 220);

/// Resultado de revisar los valores del formulario, con el motivo de cada
/// error para poder mostrarlo junto a su campo.
class ReadingValidation {
  const ReadingValidation._({
    this.sistoleError,
    this.diastoleError,
    this.ritmoError,
    this.needsConfirmation = false,
  });

  factory ReadingValidation.of({
    required int? sistole,
    required int? diastole,
    required int? ritmo,
  }) {
    final String? sistoleError = _check(sistole, sistoleRange);
    String? diastoleError = _check(diastole, diastoleRange);
    final String? ritmoError = _check(ritmo, ritmoRange);

    if (sistoleError == null && diastoleError == null && diastole! >= sistole!) {
      diastoleError = 'Debe ser menor que la sistólica';
    }

    final bool valid = sistoleError == null && diastoleError == null && ritmoError == null;
    return ReadingValidation._(
      sistoleError: sistoleError,
      diastoleError: diastoleError,
      ritmoError: ritmoError,
      needsConfirmation: valid &&
          !(sistoleRange.isUsual(sistole!) &&
              diastoleRange.isUsual(diastole!) &&
              ritmoRange.isUsual(ritmo!)),
    );
  }

  final String? sistoleError;
  final String? diastoleError;
  final String? ritmoError;

  /// Valores válidos pero tan poco habituales que pueden ser un error al
  /// escribirlos: hay que preguntar antes de guardar.
  final bool needsConfirmation;

  bool get isValid => sistoleError == null && diastoleError == null && ritmoError == null;

  static String? _check(int? value, ReadingRange range) {
    if (value == null) return 'Falta este valor';
    if (!range.accepts(value)) return 'Debe estar entre ${range.min} y ${range.max}';
    return null;
  }
}

/// Si ya no falta escribir más dígitos: "120" y "95" están completos, pero
/// "12" puede ser el comienzo de "120" y "38" es tan raro que mejor esperar.
bool isCompleteNumber(String text) =>
    text.length == 3 || (text.length == 2 && text.compareTo('40') >= 0);
