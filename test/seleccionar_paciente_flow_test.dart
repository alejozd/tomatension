import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:tomatension/pages/seleccionar_paciente_page.dart';
import 'package:tomatension/pages/splash_page.dart';
import 'package:tomatension/services/paciente_preference_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    PackageInfo.setMockInitialValues(
      appName: 'TomaTension',
      packageName: 'com.zambranosoft.tomatension',
      version: '0.0.0',
      buildNumber: '1',
      buildSignature: '',
    );
  });

  group('SeleccionarPacientePage', () {
    testWidgets(
        'al cambiar de paciente, seleccionar uno guarda la preferencia y '
        'devuelve el resultado sin navegar a otra pantalla', (tester) async {
      SharedPreferences.setMockInitialValues({});

      await tester.pumpWidget(
        const MaterialApp(
          home: SeleccionarPacientePage(esCambioDePaciente: true),
        ),
      );

      expect(find.text('¿Quién va a registrar la medición?'), findsOneWidget);

      await tester.tap(find.text('Alejandro'));
      await tester.pumpAndSettle();

      final paciente =
          await PacientePreferenceService().getPacienteActivo();
      expect(paciente?.id, 2);
      expect(paciente?.nombre, 'Alejandro');
    });
  });

  group('SplashPage', () {
    testWidgets(
        'sin paciente activo guardado, navega al selector de paciente',
        (tester) async {
      SharedPreferences.setMockInitialValues({});

      await tester.pumpWidget(const MaterialApp(home: SplashPage()));
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();

      expect(find.text('¿Quién va a registrar la medición?'), findsOneWidget);
    });

    testWidgets('con paciente activo guardado, navega directo al inicio',
        (tester) async {
      SharedPreferences.setMockInitialValues({'paciente_id_activo': 1});

      await tester.pumpWidget(const MaterialApp(home: SplashPage()));
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();

      expect(find.text('¡Bienvenido!'), findsOneWidget);
      expect(find.text('José Luis'), findsOneWidget);
    });
  });
}
