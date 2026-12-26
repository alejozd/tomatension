import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tomatension/models/tension_data.dart';
import 'package:tomatension/pages/tomar_tension_page.dart';
import 'package:tomatension/services/database_service.dart';
import 'package:tomatension/services/sync_service.dart';

class _FakeDb extends DatabaseService {
  final List<TensionData> guardadas = [];
  bool fallar = false;

  @override
  Future<TensionData> saveReading(TensionData data, {DateTime? fechaAnterior}) async {
    if (fallar) throw StateError('disco lleno');
    guardadas.add(data);
    return data.copyWith(id: guardadas.length, clientUuid: 'uuid-${guardadas.length}');
  }

  @override
  Future<List<SyncOperation>> getPendingSyncOperations() async => [];

  @override
  Future<int> countPendingSyncOperations() async => 0;

  @override
  Future<int> countRejectedSyncOperations() async => 0;
}

void main() {
  late _FakeDb db;

  setUp(() {
    SharedPreferences.setMockInitialValues({'paciente_id_activo': 1});
    db = _FakeDb();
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

  testWidgets('pasa solo al siguiente campo al completar el número, no al borrar', (tester) async {
    bool enfocado(int i) =>
        tester.widgetList<EditableText>(find.byType(EditableText)).elementAt(i).focusNode.hasFocus;
    await abrir(tester);

    await tester.enterText(find.byType(TextField).at(0), '12');
    await tester.pump();
    expect(enfocado(0), isTrue);
    await tester.enterText(find.byType(TextField).at(0), '120');
    await tester.pump();
    expect(enfocado(1), isTrue);

    await tester.enterText(find.byType(TextField).at(1), '75');
    await tester.pump();
    expect(enfocado(2), isTrue);

    await tester.enterText(find.byType(TextField).at(0), '95');
    await tester.pump();
    expect(enfocado(0), isTrue, reason: 'de "120" a "95" se está borrando');
  });

  testWidgets('sin elegir fecha se guarda la hora del momento de guardar', (tester) async {
    await abrir(tester);
    expect(find.text('Ahora'), findsOneWidget);
    await escribir(tester, '120', '75', '70');
    // Reloj real: la hora no puede quedar fijada al abrir el formulario.
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    final antesDeGuardar = DateTime.now();
    await tester.tap(guardar);
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(db.guardadas.single.fechaHora.isBefore(antesDeGuardar), isFalse);
  });
}
