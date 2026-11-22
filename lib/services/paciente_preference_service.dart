import 'package:shared_preferences/shared_preferences.dart';

import '../models/paciente.dart';

/// Recuerda localmente en el dispositivo cuál paciente está activo, para
/// que no haga falta volver a elegirlo cada vez que se abre la app.
class PacientePreferenceService {
  static const String _keyPacienteId = 'paciente_id_activo';

  Future<Paciente?> getPacienteActivo() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final int? id = prefs.getInt(_keyPacienteId);
    if (id == null) return null;

    for (final paciente in pacientesDisponibles) {
      if (paciente.id == id) return paciente;
    }
    return null;
  }

  /// Igual que [getPacienteActivo], pero si no hay ninguno elegido devuelve
  /// el primero de la lista (para no dejar lecturas sin paciente).
  Future<Paciente> getPacienteActivoOrDefault() async {
    return await getPacienteActivo() ?? pacientesDisponibles.first;
  }

  Future<void> setPacienteActivo(int pacienteId) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_keyPacienteId, pacienteId);
  }
}
