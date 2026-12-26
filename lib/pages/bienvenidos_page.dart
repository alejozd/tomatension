import 'dart:async';

import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../models/paciente.dart';
import '../services/paciente_preference_service.dart';
import '../services/sync_service.dart';
import '../theme/app_theme.dart';
import '../widgets/sync_status_card.dart';
import 'exportar_datos_page.dart';
import 'recordatorios_page.dart';
import 'seleccionar_paciente_page.dart';
import 'tomar_tension_page.dart';
import 'ver_datos_page.dart';
import 'ver_grafico_page.dart';

class BienvenidosPage extends StatefulWidget {
  const BienvenidosPage({super.key});

  @override
  State<BienvenidosPage> createState() => _BienvenidosPageState();
}

class _BienvenidosPageState extends State<BienvenidosPage> with WidgetsBindingObserver {
  final PacientePreferenceService _preferenceService =
      PacientePreferenceService();
  String _appVersion = '';
  Paciente? _pacienteActivo;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadAppVersion();
    _loadPacienteActivo();
    unawaited(SyncService.instance.resume());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Al volver a la app se reintenta lo pendiente: los reintentos automáticos
  /// se detienen después de unos minutos sin conexión.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(SyncService.instance.resume());
  }

  Future<void> _loadPacienteActivo() async {
    final paciente = await _preferenceService.getPacienteActivo();
    if (mounted) {
      setState(() => _pacienteActivo = paciente);
    }
  }

  Future<void> _cambiarPaciente() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) =>
            const SeleccionarPacientePage(esCambioDePaciente: true),
      ),
    );
    await _loadPacienteActivo();
  }

  Future<void> _loadAppVersion() async {
    final PackageInfo packageInfo = await PackageInfo.fromPlatform();
    if (!mounted) return;
    setState(() {
      _appVersion = packageInfo.version;
    });
  }

  Widget _menuCard({
    required IconData icon,
    required String title,
    required String subtitle,
    required List<Color> gradient,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: onTap,
      child: Ink(
        width: 320,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: gradient),
          borderRadius: BorderRadius.circular(18),
          boxShadow: const [
            BoxShadow(
              color: Color(0x1A000000),
              blurRadius: 12,
              offset: Offset(0, 5),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: Colors.white),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 19,
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      color: Color(0xFFE2E8F0),
                      fontSize: 15,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.arrow_forward_ios, color: Colors.white, size: 16),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Toma Tensión'),
        backgroundColor: context.isDarkMode ? null : const Color(0xFF4F46E5),
        actions: [
          TextButton.icon(
            onPressed: _cambiarPaciente,
            icon: const Icon(Icons.person, color: Colors.white),
            label: Text(
              _pacienteActivo?.nombre ?? '...',
              style: const TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: <Widget>[
              Container(
                width: 320,
                padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
                decoration: BoxDecoration(
                  color: context.surfaceColor,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: context.borderColor),
                ),
                child: Column(
                  children: [
                    const Icon(Icons.favorite, color: Color(0xFFEF4444), size: 34),
                    const SizedBox(height: 8),
                    const Text(
                      '¡Bienvenido!',
                      style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Accede rápidamente a cada sección desde este panel.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: context.mutedTextColor),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              SyncStatusCard(syncService: SyncService.instance),
              const SizedBox(height: 12),
              _menuCard(
                icon: Icons.add_chart,
                title: 'Ingresar Datos',
                subtitle: 'Registrar una nueva medición',
                gradient: const [Color(0xFF3B82F6), Color(0xFF2563EB)],
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (context) => const TomarTensionPage()),
                  );
                },
              ),
              const SizedBox(height: 12),
              _menuCard(
                icon: Icons.fact_check,
                title: 'Ver Datos',
                subtitle: 'Consultar historial de mediciones',
                gradient: const [Color(0xFF10B981), Color(0xFF059669)],
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (context) => const VerDatosPage()),
                  );
                },
              ),
              const SizedBox(height: 12),
              _menuCard(
                icon: Icons.backup,
                title: 'Exportar / Backup',
                subtitle: 'Compartir, respaldar y restaurar datos',
                gradient: const [Color(0xFFF43F5E), Color(0xFFE11D48)],
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (context) => const ExportarDatosPage()),
                  );
                },
              ),
              const SizedBox(height: 12),
              _menuCard(
                icon: Icons.show_chart,
                title: 'Ver Gráfico',
                subtitle: 'Visualizar tendencias y evolución',
                gradient: const [Color(0xFFF59E0B), Color(0xFFD97706)],
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (context) => const VerGraficoPage()),
                  );
                },
              ),
              const SizedBox(height: 12),
              _menuCard(
                icon: Icons.alarm,
                title: 'Recordatorios',
                subtitle: 'Avisos diarios para medirte',
                gradient: const [Color(0xFF8B5CF6), Color(0xFF7C3AED)],
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (context) => const RecordatoriosPage()),
                  );
                },
              ),
              const SizedBox(height: 20),
              Text(
                'Versión: $_appVersion',
                style: const TextStyle(fontSize: 14, color: Colors.grey),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
