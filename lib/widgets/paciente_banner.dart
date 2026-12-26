import 'package:flutter/material.dart';

import '../models/paciente.dart';
import '../services/paciente_preference_service.dart';
import '../theme/app_theme.dart';

/// Muestra de quién son los datos de la pantalla, para no registrar ni leer
/// los de otra persona por error.
class PacienteBanner extends StatelessWidget {
  const PacienteBanner({super.key, required this.nombre, this.onCambiar});

  final String nombre;

  /// Si se indica, muestra el botón para cambiar de paciente.
  final VoidCallback? onCambiar;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: context.surfaceColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: context.borderColor),
      ),
      child: Row(
        children: [
          const Icon(Icons.person, size: 28),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Paciente', style: TextStyle(fontSize: 14, color: context.mutedTextColor)),
                Text(nombre, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
              ],
            ),
          ),
          if (onCambiar != null)
            TextButton(onPressed: onCambiar, child: const Text('CAMBIAR')),
        ],
      ),
    );
  }
}

/// [PacienteBanner] con el paciente activo del dispositivo.
class PacienteActivoBanner extends StatefulWidget {
  const PacienteActivoBanner({super.key});

  @override
  State<PacienteActivoBanner> createState() => _PacienteActivoBannerState();
}

class _PacienteActivoBannerState extends State<PacienteActivoBanner> {
  final Future<Paciente> _paciente = PacientePreferenceService().getPacienteActivoOrDefault();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Paciente>(
      future: _paciente,
      builder: (context, snapshot) => PacienteBanner(nombre: snapshot.data?.nombre ?? '...'),
    );
  }
}
