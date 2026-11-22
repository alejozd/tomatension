import 'package:flutter/material.dart';
import 'dart:async';
import '../services/paciente_preference_service.dart';
import 'bienvenidos_page.dart';
import 'seleccionar_paciente_page.dart';

class SplashPage extends StatefulWidget {
  const SplashPage({super.key});

  @override
  State<SplashPage> createState() => _SplashPageState();
}

class _SplashPageState extends State<SplashPage> {
  final PacientePreferenceService _preferenceService =
      PacientePreferenceService();

  @override
  void initState() {
    super.initState();
    _navigateToHome();
  }

  /// Muestra el logo un instante (lo justo para que no parpadee) y navega en
  /// cuanto se sabe qué paciente está activo.
  static const Duration _minimumSplashDuration = Duration(milliseconds: 800);

  Future<void> _navigateToHome() async {
    final minimumDelay = Future<void>.delayed(_minimumSplashDuration);
    final pacienteActivo = await _preferenceService.getPacienteActivo();
    await minimumDelay;

    if (mounted) {
      unawaited(Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (context) => pacienteActivo == null
              ? const SeleccionarPacientePage()
              : const BienvenidosPage(),
        ),
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white, // El logo es un JPG con fondo blanco.
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // Tu imagen de ZambranoSoft
            Image.asset(
              'assets/images/logoSplash.JPG', // Asegúrate de que esta ruta sea correcta
              width: 200, // Ajusta el tamaño según tu imagen
              height: 200,
            ),
            const SizedBox(height: 20),
            const Text(
              'TomaTension', // Puedes cambiar esto a 'ZambranoSoft' si quieres
              style: TextStyle(
                fontSize: 32,
                fontWeight: FontWeight.bold,
                color: Colors
                    .deepPurple, // Color oscuro para que se vea en fondo blanco
              ),
            ),
            const SizedBox(height: 50),
            const CircularProgressIndicator(
              valueColor: AlwaysStoppedAnimation<Color>(
                Colors.deepPurple,
              ), // Color del indicador de carga
            ),
          ],
        ),
      ),
    );
  }
}
