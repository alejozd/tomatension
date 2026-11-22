import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../config/api_config.dart';
import '../config/api_secrets.dart';
import '../models/tension_data.dart';
import 'database_service.dart';

enum SyncSendResult {
  /// El servidor aceptó la operación: se borra de la cola.
  success,

  /// Error temporal (sin conexión, timeout, 5xx, 429): se reintenta luego.
  retry,

  /// El servidor la rechazó por inválida (4xx): reintentarla no sirve.
  discard,
}

/// Formato de fecha que espera el servidor (sin fracciones de segundo).
String formatFechaServidor(DateTime fecha) => fecha.toIso8601String().split('.').first;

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

  final http.Client _client;
  final DatabaseService _db;
  final String _baseUrl;
  final String _apiKey;
  final Duration _retryBaseDelay;

  Timer? _retryTimer;
  bool _isProcessing = false;
  int _retryAttempts = 0;

  Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
        if (_apiKey.isNotEmpty) 'x-api-key': _apiKey,
      };

  /// Encola el alta o la edición de una lectura y trata de enviarla ya.
  /// En una edición, [fechaAnterior] es la fecha que tenía antes de editar.
  Future<void> enqueueUpsert(TensionData data, {DateTime? fechaAnterior}) async {
    await _db.enqueueSyncOperation(SyncOperation(
      operation: SyncOperation.upsert,
      clientUuid: data.clientUuid!,
      pacienteId: data.pacienteId!,
      sistole: data.sistole,
      diastole: data.diastole,
      ritmoCardiaco: data.ritmoCardiaco,
      fechaRegistro: formatFechaServidor(data.fechaHora),
      fechaRegistroOriginal:
          fechaAnterior == null ? null : formatFechaServidor(fechaAnterior),
    ));
    _retryAttempts = 0;
    unawaited(processQueue());
  }

  /// Encola el borrado de una lectura y trata de enviarlo ya.
  Future<void> enqueueDelete(TensionData data) async {
    final String fecha = formatFechaServidor(data.fechaHora);
    await _db.enqueueSyncOperation(SyncOperation(
      operation: SyncOperation.delete,
      clientUuid: data.clientUuid!,
      pacienteId: data.pacienteId!,
      fechaRegistro: fecha,
      fechaRegistroOriginal: fecha,
    ));
    _retryAttempts = 0;
    unawaited(processQueue());
  }

  /// Envía en orden lo que haya en la cola. Si algo falla por un problema
  /// temporal, se detiene y programa un reintento con espera creciente.
  Future<void> processQueue() async {
    if (_isProcessing) return;
    _isProcessing = true;
    try {
      while (true) {
        final List<SyncOperation> pending = await _db.getPendingSyncOperations();
        if (pending.isEmpty) {
          _retryAttempts = 0;
          return;
        }

        for (final op in pending) {
          final SyncSendResult result = await send(op);
          if (result == SyncSendResult.retry) {
            _scheduleRetry();
            return;
          }
          if (result == SyncSendResult.discard) {
            debugPrint('Sincronización descartada (${op.operation} ${op.clientUuid})');
          }
          await _db.removeSyncOperation(op.id!);
        }
        _retryAttempts = 0;
      }
    } catch (e) {
      // Error de la base local (no de red): reintentar en 30 s no lo arregla.
      // La cola se vuelve a procesar al abrir la app o al guardar.
      debugPrint('Error procesando la cola de sincronización: $e');
    } finally {
      _isProcessing = false;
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
      return classifyStatus(response.statusCode, body: response.body);
    } catch (e) {
      debugPrint('Error de conexión al sincronizar: $e');
      return SyncSendResult.retry;
    }
  }

  @visibleForTesting
  static SyncSendResult classifyStatus(int statusCode, {String body = ''}) {
    if (statusCode >= 200 && statusCode < 300) return SyncSendResult.success;
    debugPrint('Error Backend ($statusCode): $body');
    if (statusCode == 408 || statusCode == 429 || statusCode >= 500) {
      return SyncSendResult.retry;
    }
    // 401/403 suelen ser una API key mal configurada: conviene reintentar
    // cuando se corrija en vez de perder la lectura.
    if (statusCode == 401 || statusCode == 403) return SyncSendResult.retry;
    return SyncSendResult.discard;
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
