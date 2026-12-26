import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tomatension/models/tension_data.dart';
import 'package:tomatension/pages/tomar_tension_page.dart';
import 'package:tomatension/services/bp_ocr_parser.dart';
import 'package:tomatension/services/database_service.dart';
import 'package:tomatension/services/ocr_service.dart';
import 'package:tomatension/services/sync_service.dart';

class _FakeDb extends DatabaseService {
  final List<TensionData> guardadas = [];
  bool fallar = false;

  @override
  Future<TensionData> insertTensionData(TensionData data) async {
    if (fallar) throw StateError('disco lleno');
    guardadas.add(data);
    return data.copyWith(id: guardadas.length, clientUuid: 'uuid-${guardadas.length}');
  }

  @override
  Future<void> enqueueSyncOperation(SyncOperation operation) async {}

  @override
  Future<List<SyncOperation>> getPendingSyncOperations({int limit = 25}) async => [];
}

class _FakeOcr implements OcrService {
  final List<BloodPressureReading> lecturas = [];

  @override
  Future<BloodPressureReading?> captureAndRecognize() async => lecturas.removeAt(0);

  @override
  void dispose() {}
}

void main() {
  late _FakeDb db;
  late _FakeOcr ocr;

  setUp(() {
    SharedPreferences.setMockInitialValues({'paciente_id_activo': 1});
    db = _FakeDb();
    ocr = _FakeOcr();
  });

  /// Abre el formulario encima de una pantalla de inicio, como en la app.
  Future<void> abrir(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) => TomarTensionPage(
                  databaseService: db,
                  ocrService: ocr,
                  syncService: SyncService(
                    client: MockClient((_) async => http.Response('', 200)),
                    databaseService: db,
                  ),
                ),
              ),
            ),
            child: const Text('INICIO'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('INICIO'));
    await tester.pumpAndSettle();
  }

  Future<void> escribir(WidgetTester tester, String sis, String dia, String pulso) async {
    await tester.enterText(find.byType(TextField).at(0), sis);
    await tester.enterText(find.byType(TextField).at(1), dia);
    await tester.enterText(find.byType(TextField).at(2), pulso);
    await tester.pump();
  }

  String campo(WidgetTester tester, int i) =>
      tester.widget<TextField>(find.byType(TextField).at(i)).controller!.text;

  final guardar = find.text('GUARDAR LECTURA');

  testWidgets('un doble toque guarda una sola vez y vuelve al inicio', (tester) async {
    await abrir(tester);
    await escribir(tester, '120', '75', '70');

    final centro = tester.getCenter(guardar);
    await tester.tapAt(centro);
    await tester.tapAt(centro);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tapAt(centro); // también durante el visto verde
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();

    expect(db.guardadas, hasLength(1));
    expect(find.text('INICIO'), findsOneWidget);
  });

  testWidgets('volver atrás mientras se guarda no cierra también el inicio', (tester) async {
    await abrir(tester);
    await escribir(tester, '120', '75', '70');
    await tester.tap(guardar);
    await tester.pump(const Duration(milliseconds: 900));
    await tester.pageBack();
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));

    expect(find.text('INICIO'), findsOneWidget);
  });

  testWidgets('si falla el guardado se puede volver a intentar', (tester) async {
    await abrir(tester);
    await escribir(tester, '120', '75', '70');
    db.fallar = true;
    await tester.tap(guardar);
    await tester.pumpAndSettle();
    expect(db.guardadas, isEmpty);

    db.fallar = false;
    await tester.tap(find.text('ERROR'));
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(db.guardadas, hasLength(1));
  });

  testWidgets('guardar con datos incompletos explica qué falta', (tester) async {
    await abrir(tester);
    await escribir(tester, '120', '', '70');
    await tester.tap(guardar);
    await tester.pumpAndSettle();

    expect(find.text('Falta este valor'), findsOneWidget);
    expect(db.guardadas, isEmpty);
  });

  testWidgets('un valor extremo se confirma, se guarda y avisa de crisis', (tester) async {
    await abrir(tester);
    await escribir(tester, '265', '130', '70');
    await tester.tap(guardar);
    await tester.pumpAndSettle();
    expect(find.text('¿Los valores son correctos?'), findsOneWidget);
    expect(db.guardadas, isEmpty);

    await tester.tap(find.text('SÍ, GUARDAR'));
    await tester.pumpAndSettle();
    expect(db.guardadas.single.sistole, 265);
    expect(find.text('Presión muy alta'), findsOneWidget);

    await tester.tap(find.text('ENTENDIDO'));
    await tester.pumpAndSettle();
    expect(find.text('INICIO'), findsOneWidget);
  });

  testWidgets('al corregir un valor extremo no se guarda y se puede seguir', (tester) async {
    await abrir(tester);
    await escribir(tester, '265', '130', '70');
    await tester.tap(guardar);
    await tester.pumpAndSettle();
    await tester.tap(find.text('CORREGIR'));
    await tester.pumpAndSettle();
    expect(db.guardadas, isEmpty);

    await escribir(tester, '125', '75', '70');
    await tester.tap(guardar);
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(db.guardadas.single.sistole, 125);
  });

  testWidgets('un segundo escaneo incompleto no conserva valores del primero', (tester) async {
    ocr.lecturas.addAll(const [
      BloodPressureReading(sistole: 130, diastole: 85, ritmoCardiaco: 70),
      BloodPressureReading(sistole: 150),
      BloodPressureReading(),
    ]);
    await abrir(tester);

    await tester.tap(find.byTooltip('Escanear tensiómetro'));
    await tester.pumpAndSettle();
    expect([campo(tester, 0), campo(tester, 1), campo(tester, 2)], ['130', '85', '70']);

    await tester.tap(find.byTooltip('Escanear tensiómetro'));
    await tester.pumpAndSettle();
    expect([campo(tester, 0), campo(tester, 1), campo(tester, 2)], ['150', '', '']);

    // Si no se leyó nada, no se borra lo que ya hay.
    await tester.tap(find.byTooltip('Escanear tensiómetro'));
    await tester.pumpAndSettle();
    expect(campo(tester, 0), '150');
  });

  testWidgets('muestra el paciente y guarda con el que se ve al cambiarlo', (tester) async {
    await abrir(tester);
    expect(find.text('José Luis'), findsOneWidget);

    await tester.tap(find.text('CAMBIAR'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Alejandro'));
    await tester.pumpAndSettle();
    expect(find.text('Alejandro'), findsOneWidget);

    await escribir(tester, '120', '75', '70');
    await tester.tap(guardar);
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(db.guardadas.single.pacienteId, 2);
  });

  testWidgets('cabe en una pantalla estrecha con letra grande', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await abrir(tester);
    tester.view.physicalSize = const Size(900, 1800); // 360 de ancho
    await escribir(tester, '75', '45', '70');
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Presión baja'), findsOneWidget);
  });
}
