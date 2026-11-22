import 'dart:async';

import 'package:flutter/material.dart';

import '../models/paciente.dart';
import '../services/paciente_preference_service.dart';
import 'bienvenidos_page.dart';

/// Pantalla para elegir cuál de los pacientes fijos queda activo en este
/// dispositivo. Se muestra sola en el primer inicio (sin botón de volver) y
/// también se puede abrir después desde el menú para cambiar de paciente.
class SeleccionarPacientePage extends StatefulWidget {
  const SeleccionarPacientePage({super.key, this.esCambioDePaciente = false});

  final bool esCambioDePaciente;

  @override
  State<SeleccionarPacientePage> createState() =>
      _SeleccionarPacientePageState();
}

class _SeleccionarPacientePageState extends State<SeleccionarPacientePage> {
  final PacientePreferenceService _preferenceService =
      PacientePreferenceService();
  bool _isSaving = false;

  Future<void> _seleccionar(Paciente paciente) async {
    setState(() => _isSaving = true);
    await _preferenceService.setPacienteActivo(paciente.id);
    if (!mounted) return;

    if (widget.esCambioDePaciente) {
      Navigator.pop(context, paciente);
    } else {
      unawaited(Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (context) => const BienvenidosPage()),
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: widget.esCambioDePaciente,
      child: Scaffold(
        appBar: widget.esCambioDePaciente
            ? AppBar(title: const Text('Cambiar paciente'))
            : null,
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.favorite, color: Color(0xFFEF4444), size: 48),
                  const SizedBox(height: 16),
                  const Text(
                    '¿Quién va a registrar la medición?',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 32),
                  for (final paciente in pacientesDisponibles) ...[
                    SizedBox(
                      width: 260,
                      child: ElevatedButton(
                        onPressed:
                            _isSaving ? null : () => _seleccionar(paciente),
                        child: Text(paciente.nombre),
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
