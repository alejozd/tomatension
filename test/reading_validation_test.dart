import 'package:flutter_test/flutter_test.dart';
import 'package:tomatension/utils/reading_validation.dart';

void main() {
  test('una lectura habitual es válida y no pide confirmación', () {
    final v = ReadingValidation.of(sistole: 120, diastole: 75, ritmo: 70);
    expect(v.isValid, isTrue);
    expect(v.needsConfirmation, isFalse);
  });

  test('los valores extremos pero posibles se aceptan con confirmación', () {
    for (final v in [
      ReadingValidation.of(sistole: 265, diastole: 130, ritmo: 70),
      ReadingValidation.of(sistole: 100, diastole: 38, ritmo: 70),
      ReadingValidation.of(sistole: 100, diastole: 60, ritmo: 28),
    ]) {
      expect(v.isValid, isTrue);
      expect(v.needsConfirmation, isTrue);
    }
  });

  test('explica cada campo vacío o imposible', () {
    final v = ReadingValidation.of(sistole: 1200, diastole: null, ritmo: 7);
    expect(v.isValid, isFalse);
    expect(v.sistoleError, contains('300'));
    expect(v.diastoleError, isNotNull);
    expect(v.ritmoError, contains('20'));
  });

  test('la diastólica debe ser menor que la sistólica', () {
    final v = ReadingValidation.of(sistole: 80, diastole: 80, ritmo: 70);
    expect(v.isValid, isFalse);
    expect(v.diastoleError, contains('menor'));
  });
}
