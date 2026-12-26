import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tomatension/models/tension_data.dart';
import 'package:tomatension/pages/bienvenidos_page.dart';
import 'package:tomatension/pages/exportar_datos_page.dart';
import 'package:tomatension/pages/ver_datos_page.dart';
import 'package:tomatension/pages/ver_grafico_page.dart';
import 'package:tomatension/services/database_service.dart';

/// Un desborde de texto hace fallar estos tests.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfiNoIsolate;
  late Directory dir;

  setUp(() async {
    SharedPreferences.setMockInitialValues({'paciente_id_activo': 1});
    PackageInfo.setMockInitialValues(
        appName: '', packageName: '', version: '0', buildNumber: '1', buildSignature: '');
    dir = Directory.systemTemp.createTempSync('tomatension_ui_test');
    DatabaseService.databasePathOverride = p.join(dir.path, 'tension_data.db');
    for (final (int sis, int dia) in [(120, 75), (185, 125), (75, 45)]) {
      await DatabaseService().insertTensionData(TensionData(
        pacienteId: 1,
        sistole: sis,
        diastole: dia,
        ritmoCardiaco: 100,
        fechaHora: DateTime.now().subtract(Duration(hours: sis)),
      ));
    }
  });

  tearDown(() async {
    await DatabaseService().closeDatabase();
    DatabaseService.databasePathOverride = null;
    dir.deleteSync(recursive: true);
  });

  final paginas = <String, (Widget, String)>{
    'inicio': (const BienvenidosPage(), 'Todo enviado al servidor'),
    'historial': (const VerDatosPage(), 'Presión baja'),
    'gráfico': (const VerGraficoPage(), 'José Luis'),
    'exportar': (const ExportarDatosPage(), 'José Luis'),
  };
  paginas.forEach((nombre, caso) {
    testWidgets('$nombre cabe en 360 px con letra al 150 %', (tester) async {
      tester.view.physicalSize = const Size(720, 1500);
      tester.view.devicePixelRatio = 2;
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      await tester.pumpWidget(MaterialApp(home: caso.$1));
      for (int i = 0; i < 10; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(find.text(caso.$2), findsWidgets);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 2));
    });
  });
}
