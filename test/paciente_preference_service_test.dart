import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tomatension/services/paciente_preference_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('PacientePreferenceService', () {
    test('sin selección previa, no hay paciente activo', () async {
      SharedPreferences.setMockInitialValues({});
      final service = PacientePreferenceService();

      final paciente = await service.getPacienteActivo();

      expect(paciente, isNull);
    });

    test('guarda y recupera el paciente activo', () async {
      SharedPreferences.setMockInitialValues({});
      final service = PacientePreferenceService();

      await service.setPacienteActivo(2);
      final paciente = await service.getPacienteActivo();

      expect(paciente?.id, 2);
      expect(paciente?.nombre, 'Alejandro');
    });

    test('un id guardado que ya no existe en la lista no revienta', () async {
      SharedPreferences.setMockInitialValues({'paciente_id_activo': 99});
      final service = PacientePreferenceService();

      final paciente = await service.getPacienteActivo();

      expect(paciente, isNull);
    });
  });
}
