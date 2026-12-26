import 'package:flutter/material.dart';

import '../services/sync_service.dart';
import '../theme/app_theme.dart';

/// Dice si todas las lecturas llegaron al servidor y permite reintentar.
class SyncStatusCard extends StatelessWidget {
  const SyncStatusCard({super.key, required this.syncService});

  final SyncService syncService;

  static String _lecturas(int n) => n == 1 ? '1 cambio' : '$n cambios';

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<SyncStatus?>(
      valueListenable: syncService.status,
      builder: (context, status, _) {
        if (status == null) return const SizedBox.shrink();

        final (IconData icon, Color color, String text) = switch (status) {
          SyncStatus(isSynced: true) => (
              Icons.cloud_done,
              const Color(0xFF10B981),
              'Todo enviado al servidor',
            ),
          SyncStatus(rejected: > 0) => (
              Icons.error_outline,
              const Color(0xFFEF4444),
              'El servidor no aceptó ${_lecturas(status.rejected)}. '
                  'Nada se ha borrado de este teléfono.',
            ),
          _ => (
              Icons.cloud_upload,
              const Color(0xFFF59E0B),
              '${_lecturas(status.pending)} por enviar. '
                  'El envío es automático al tener conexión.',
            ),
        };

        return Container(
          width: 320,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: context.surfaceColor,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: context.borderColor),
          ),
          child: Row(
            children: [
              Icon(icon, color: color),
              const SizedBox(width: 12),
              Expanded(child: Text(text, style: const TextStyle(fontSize: 15))),
              if (!status.isSynced)
                IconButton(
                  onPressed: syncService.retryAll,
                  icon: const Icon(Icons.refresh),
                  tooltip: 'Reintentar ahora',
                ),
            ],
          ),
        );
      },
    );
  }
}
