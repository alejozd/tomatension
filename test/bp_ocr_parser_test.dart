import 'package:flutter_test/flutter_test.dart';
import 'package:tomatension/services/bp_ocr_parser.dart';

/// Bloques sintéticos que imitan la disposición real de un tensiómetro
/// digital HomeLife: valores grandes a la izquierda, etiquetas SYS/DIA/PULSE
/// a la derecha, y hora/fecha abajo a la izquierda (misma zona vertical que
/// el pulso, lo que es la principal fuente de confusión a evitar).
List<OcrTextBlock> _homeLifeDisplayBlocks({
  String sysValue = '101',
  String diaValue = '76',
  String pulseValue = '58',
}) {
  return [
    const OcrTextBlock(text: '>HomeLife', left: 300, top: 0, right: 900, bottom: 60),
    OcrTextBlock(text: sysValue, left: 550, top: 200, right: 950, bottom: 460),
    const OcrTextBlock(text: 'SYS', left: 1000, top: 280, right: 1150, bottom: 350),
    const OcrTextBlock(text: 'mmHg', left: 1000, top: 350, right: 1150, bottom: 400),
    const OcrTextBlock(text: 'mmHg', left: 600, top: 480, right: 750, bottom: 540),
    OcrTextBlock(text: diaValue, left: 700, top: 560, right: 900, bottom: 820),
    const OcrTextBlock(text: 'DIA', left: 1000, top: 620, right: 1150, bottom: 690),
    const OcrTextBlock(text: 'mmHg', left: 1000, top: 690, right: 1150, bottom: 740),
    const OcrTextBlock(text: '9:18', left: 280, top: 850, right: 520, bottom: 930),
    const OcrTextBlock(text: 'AM', left: 520, top: 850, right: 560, bottom: 880),
    OcrTextBlock(text: pulseValue, left: 750, top: 850, right: 950, bottom: 1050),
    const OcrTextBlock(text: 'PULSE', left: 1000, top: 900, right: 1150, bottom: 970),
    const OcrTextBlock(text: '/min', left: 1000, top: 970, right: 1150, bottom: 1020),
    const OcrTextBlock(text: '7', left: 280, top: 930, right: 330, bottom: 1020),
    const OcrTextBlock(text: '19', left: 330, top: 930, right: 420, bottom: 1020),
  ];
}

void main() {
  group('parseBloodPressureReading', () {
    test('extrae sistole, diastole y pulso de la pantalla del tensiómetro', () {
      final reading = parseBloodPressureReading(_homeLifeDisplayBlocks());

      expect(reading.sistole, 101);
      expect(reading.diastole, 76);
      expect(reading.ritmoCardiaco, 58);
      expect(reading.isComplete, isTrue);
    });

    test('no confunde la fecha ("19") con el pulso', () {
      final reading = parseBloodPressureReading(_homeLifeDisplayBlocks());

      expect(reading.ritmoCardiaco, isNot(19));
    });

    test('normaliza dígitos confundidos con letras (O -> 0, l -> 1)', () {
      final reading = parseBloodPressureReading(
        _homeLifeDisplayBlocks(sysValue: 'l0l', diaValue: '76', pulseValue: '58'),
      );

      expect(reading.sistole, 101);
    });

    test('deja el valor en null si no se detecta su etiqueta', () {
      final blocks = _homeLifeDisplayBlocks()
          .where((b) => b.text != 'PULSE')
          .toList();

      final reading = parseBloodPressureReading(blocks);

      expect(reading.sistole, 101);
      expect(reading.diastole, 76);
      expect(reading.ritmoCardiaco, isNull);
      expect(reading.isComplete, isFalse);
    });

    test('lista vacía produce una lectura vacía', () {
      final reading = parseBloodPressureReading(const []);

      expect(reading.isEmpty, isTrue);
      expect(reading.isComplete, isFalse);
    });

    test(
        'si el OCR solo reconoce un número válido, no lo repite en los '
        'demás campos (deben quedar en null)', () {
      // Simula el caso real: el dígito de 7 segmentos de "76" y "58" se
      // reconoce como texto que no matchea el regex numérico (p. ej. "S8",
      // "5B"), así que numericBlocks solo contiene el valor de sistole.
      final blocks = _homeLifeDisplayBlocks()
          .map((b) => b.text == '76' || b.text == '58'
              ? OcrTextBlock(
                  text: 'X',
                  left: b.left,
                  top: b.top,
                  right: b.right,
                  bottom: b.bottom,
                )
              : b)
          .toList();

      final reading = parseBloodPressureReading(blocks);

      expect(reading.sistole, 101);
      expect(reading.diastole, isNull);
      expect(reading.ritmoCardiaco, isNull);
    });

    // Texto de los bloques que el OCR no leyó -> lectura esperada. Ningún
    // número puede terminar en el campo de otro: mejor vacío que equivocado.
    final casos = <List<String>, List<int?>>{
      ['76', 'PULSE']: [101, null, null],
      ['101', 'PULSE']: [null, 76, null],
      ['101', 'DIA']: [null, null, 58],
      ['101', '76', 'PULSE']: [null, null, null],
      ['SYS', '76']: [null, null, 58],
    };
    casos.forEach((faltan, esperado) {
      test('si no se lee ${faltan.join(' ni ')}, no mezcla los campos', () {
        final reading = parseBloodPressureReading(
          _homeLifeDisplayBlocks().where((b) => !faltan.contains(b.text)).toList(),
        );
        expect([reading.sistole, reading.diastole, reading.ritmoCardiaco], esperado);
      });
    });

    for (final etiqueta in ['PUL', 'PUL/min', 'Pulse']) {
      test('reconoce la etiqueta de pulso "$etiqueta"', () {
        final blocks = _homeLifeDisplayBlocks()
            .map((b) => b.text == 'PULSE'
                ? OcrTextBlock(
                    text: etiqueta, left: b.left, top: b.top, right: b.right, bottom: b.bottom)
                : b)
            .toList();
        expect(parseBloodPressureReading(blocks).ritmoCardiaco, 58);
      });
    }

    test('descarta sistólica y diastólica si se contradicen', () {
      final reading = parseBloodPressureReading(
        _homeLifeDisplayBlocks(sysValue: '70', diaValue: '76'),
      );
      expect(reading.sistole, isNull);
      expect(reading.diastole, isNull);
      expect(reading.ritmoCardiaco, 58);
    });

    test('descarta valores fuera de lo habitual', () {
      final reading = parseBloodPressureReading(
        _homeLifeDisplayBlocks(sysValue: '701', pulseValue: '11'),
      );
      expect(reading.sistole, isNull);
      expect(reading.diastole, 76);
      expect(reading.ritmoCardiaco, isNull);
    });
  });

  group('pickBestReading', () {
    const parcial = BloodPressureReading(sistole: 101);
    const completa =
        BloodPressureReading(sistole: 121, diastole: 76, ritmoCardiaco: 58);

    test('gana la foto procesada si detectó más valores', () {
      expect(pickBestReading(parcial, completa), same(completa));
    });

    test('en empate gana la foto original', () {
      const otra = BloodPressureReading(diastole: 76);

      expect(pickBestReading(parcial, otra), same(parcial));
    });

    test('no pierde lo leído si la procesada detectó menos', () {
      const vacia = BloodPressureReading();

      expect(pickBestReading(parcial, vacia), same(parcial));
    });
  });
}
