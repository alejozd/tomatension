import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../config/api_config.dart';
import '../config/api_secrets.dart';
import '../models/tension_data.dart';
import 'database_service.dart';

export 'database_service.dart' show formatFechaServidor;

enum SyncSendResult {
  /// El servidor aceptó la operación: se borra de la cola.
  success,

  /// Falló esta operación, pero puede funcionar luego: se sigue con las demás.
  retry,

  /// No hay conexión o el servidor no está disponible: no vale la pena
  /// intentar las demás ahora.
  unavailable,

  /// El servidor la rechazó por inválida (4xx): queda marcada, sin
  /// reintentarla sola.
  rejected,
}

/// Cuántas lecturas faltan por llegar al servidor.
class SyncStatus {
  const SyncStatus({this.pending = 0, this.rejected = 0});

  final int pending;
  final int rejected;

  bool get isSynced => pending == 0 && rejected == 0;
}

/// Envía al servidor las altas, ediciones y borrados de lecturas.
///
/// Todo pasa primero por la cola local ([DatabaseService.enqueueSyncOperation])
/// y luego se procesa en orden, así nada se pierde si no hay conexión.
class SyncService {
  SyncService({
    http.Client? client,
    DatabaseService? databaseService,
    String baseUrl = tomaTensionApiBaseUrl,
    String apiKey = tomaTensionApiKey,
    Duration retryBaseDelay = const Duration(seconds: 30),
  })  : _client = client ?? http.Client(),
        _db = databaseService ?? DatabaseService(),
        _baseUrl = baseUrl,
        _apiKey = apiKey,
        _retryBaseDelay = retryBaseDelay;

  static final SyncService instance = SyncService();

  static const int maxRetryAttempts = 5;

  /// Tantos fallos seguidos indican un problema general, no de una lectura.
  static const int _maxConsecutiveFailures = 5;

  final http.Client _client;
  final DatabaseService _db;
  final String _baseUrl;
  final String _apiKey;
  final Duration _retryBaseDelay;

  Timer? _retryTimer;
  bool _isProcessing = false;
  int _retryAttempts = 0;
  String _lastError = '';

  Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
        if (_apiKey.isNotEmpty) 'x-api-key': _apiKey,
      };

  /// Estado de la cola, para mostrarlo en pantalla. `null` si aún no se sabe.
  final ValueNotifier<SyncStatus?> status = ValueNotifier<SyncStatus?>(null);

  /// Guarda la lectura junto con su envío pendiente y trata de enviarla ya,
  /// sin esperar a la red. Ver [DatabaseService.saveReading].
  Future<TensionData> saveReading(TensionData data, {DateTime? fechaAnterior}) async {
    final TensionData saved = await _db.saveReading(data, fechaAnterior: fechaAnterior);
    unawaited(resume());
    return saved;
  }

  /// Borra la lectura aquí y deja pendiente su borrado en el servidor.
  Future<void> deleteReading(TensionData data) async {
    await _db.deleteReading(data);
    unawaited(resume());
  }

  /// Vuelve a intentar los envíos con el contador de reintentos en cero (al
  /// abrir la app, al volver a ella o al cambiar una lectura).
  Future<void> resume() {
    _retryAttempts = 0;
    return processQueue();
  }

  /// Reintento pedido a mano: incluye lo que el servidor había rechazado.
  Future<void> retryAll() async {
    await _db.clearSyncRejections();
    await resume();
  }

  /// Envía lo que haya en la cola. Hay como máximo una operación por lectura,
  /// así que son independientes: si una falla se sigue con las demás y se
  /// programa un reintento con espera creciente.
  Future<void> processQueue() async {
    if (_isProcessing) return;
    _isProcessing = true;
    try {
      await _refreshStatus();
      final Set<int> tried = {};
      int consecutiveFailures = 0;
      bool failed = false;

      sending:
      while (true) {
        // Se vuelve a leer la cola por si se agregó algo mientras se enviaba.
        final List<SyncOperation> pending = (await _db.getPendingSyncOperations())
            .where((op) => !tried.contains(op.id))
            .toList();
        if (pending.isEmpty) break;

        for (final op in pending) {
          tried.add(op.id!);
          switch (await send(op)) {
            case SyncSendResult.success:
              await _db.removeSyncOperation(op.id!);
              consecutiveFailures = 0;
            case SyncSendResult.rejected:
              await _db.markSyncRejected(op.id!, _lastError);
              consecutiveFailures = 0;
            case SyncSendResult.retry:
              await _db.markSyncFailure(op.id!);
              failed = true;
              if (++consecutiveFailures >= _maxConsecutiveFailures) break sending;
            case SyncSendResult.unavailable:
              failed = true;
              break sending;
          }
        }
      }

      if (failed) {
        _scheduleRetry();
      } else {
        _retryAttempts = 0;
      }
    } catch (e) {
      // Error de la base local (no de red): reintentar en 30 s no lo arregla.
      // La cola se vuelve a procesar al abrir la app o al guardar.
      debugPrint('Error procesando la cola de sincronización: $e');
    } finally {
      _isProcessing = false;
      await _refreshStatus();
    }
  }

  Future<void> _refreshStatus() async {
    try {
      status.value = SyncStatus(
        pending: await _db.countPendingSyncOperations(),
        rejected: await _db.countRejectedSyncOperations(),
      );
    } catch (e) {
      debugPrint('No se pudo leer el estado de la sincronización: $e');
    }
  }

  @visibleForTesting
  Future<SyncSendResult> send(SyncOperation op) async {
    try {
      final http.Response response;
      if (op.operation == SyncOperation.delete) {
        final uri = Uri.parse('$_baseUrl/toma-tension/sync/${op.clientUuid}').replace(
          queryParameters: {
            'paciente_id': op.pacienteId.toString(),
            if (op.fechaRegistroOriginal != null) 'fecha_registro': op.fechaRegistroOriginal!,
          },
        );
        response = await _client.delete(uri, headers: _headers).timeout(const Duration(seconds: 10));
      } else {
        response = await _client
            .post(
              Uri.parse('$_baseUrl/toma-tension/sync'),
              headers: _headers,
              body: jsonEncode({
                'client_uuid': op.clientUuid,
                'paciente_id': op.pacienteId,
                'sistole': op.sistole,
                'diastole': op.diastole,
                'ritmoCardiaco': op.ritmoCardiaco,
                'fecha_registro': op.fechaRegistro,
                if (op.fechaRegistroOriginal != null)
                  'fecha_registro_original': op.fechaRegistroOriginal,
              }),
            )
            .timeout(const Duration(seconds: 10));
      }
      _lastError = 'HTTP ${response.statusCode}';
      return classifyStatus(response.statusCode, body: response.body);
    } catch (e) {
      debugPrint('Error de conexión al sincronizar: $e');
      return SyncSendResult.unavailable;
    }
  }

  @visibleForTesting
  static SyncSendResult classifyStatus(int statusCode, {String body = ''}) {
    if (statusCode >= 200 && statusCode < 300) return SyncSendResult.success;
    debugPrint('Error Backend ($statusCode): $body');
    if (const {429, 502, 503, 504}.contains(statusCode)) return SyncSendResult.unavailable;
    if (statusCode == 408 || statusCode >= 500) {
      return SyncSendResult.retry;
    }
    // 401/403 suelen ser una API key mal configurada: conviene reintentar
    // cuando se corrija en vez de perder la lectura.
    if (statusCode == 401 || statusCode == 403) return SyncSendResult.retry;
    return SyncSendResult.rejected;
  }

  void _scheduleRetry() {
    if (_retryAttempts >= maxRetryAttempts) {
      debugPrint(
        'Se alcanzó el límite de $maxRetryAttempts reintentos automáticos. '
        'Se reanudará al abrir la app o al guardar otra lectura.',
      );
      return;
    }
    final Duration delay = _retryBaseDelay * pow(2, _retryAttempts).toInt();
    _retryAttempts++;
    _retryTimer?.cancel();
    _retryTimer = Timer(delay, () => unawaited(processQueue()));
  }

  void dispose() {
    _retryTimer?.cancel();
    _retryTimer = null;
  }
}
