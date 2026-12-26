import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tomatension/models/tension_data.dart';
import 'package:tomatension/services/database_service.dart';
import 'package:tomatension/services/sync_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  final db = DatabaseService();
  late Directory tempDir;
  late List<http.Request> requests;
  SyncService? sync;

  SyncService buildSync(int Function(http.Request) statusFor) {
    final client = MockClient((request) async {
      requests.add(request);
      return http.Response('{}', statusFor(request));
    });
    return sync = SyncService(
      client: client,
      databaseService: db,
      baseUrl: 'https://api.test/api',
      apiKey: 'clave',
    );
  }

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    requests = [];
    tempDir = Directory.systemTemp.createTempSync('tomatension_sync_test');
    DatabaseService.databasePathOverride = p.join(tempDir.path, 'tension_data.db');
  });

  tearDown(() async {
    sync?.dispose();
    await db.closeDatabase();
    DatabaseService.databasePathOverride = null;
    tempDir.deleteSync(recursive: true);
  });

  Future<TensionData> guardar() => db.insertTensionData(TensionData(
        pacienteId: 2,
        sistole: 125,
        diastole: 82,
        ritmoCardiaco: 70,
        fechaHora: DateTime(2026, 6, 1, 8, 15, 30, 123),
      ));

  test('un alta se envía con client_uuid y sale de la cola', () async {
    final service = buildSync((_) => 201);
    final lectura = await guardar();

    await db.enqueueSyncOperation(SyncOperation(
      operation: SyncOperation.upsert,
      clientUuid: lectura.clientUuid!,
      pacienteId: 2,
      sistole: 125,
      diastole: 82,
      ritmoCardiaco: 70,
      fechaRegistro: formatFechaServidor(lectura.fechaHora),
    ));
    await service.processQueue();

    expect(requests, hasLength(1));
    final request = requests.single;
    expect(request.method, 'POST');
    expect(request.url.toString(), 'https://api.test/api/toma-tension/sync');
    expect(request.headers['x-api-key'], 'clave');
    final body = jsonDecode(request.body) as Map<String, dynamic>;
    expect(body['client_uuid'], lectura.clientUuid);
    expect(body['paciente_id'], 2);
    expect(body['fecha_registro'], '2026-06-01T08:15:30');
    expect(await db.countPendingSyncOperations(), 0);
  });

  test('un error del servidor deja la operación en la cola', () async {
    final service = buildSync((_) => 503);
    final lectura = await guardar();

    await db.enqueueSyncOperation(SyncOperation(
      operation: SyncOperation.upsert,
      clientUuid: lectura.clientUuid!,
      pacienteId: 2,
      sistole: 125,
      diastole: 82,
      ritmoCardiaco: 70,
      fechaRegistro: formatFechaServidor(lectura.fechaHora),
    ));
    await service.processQueue();

    expect(await db.countPendingSyncOperations(), 1);
  });

  test('un rechazo (400) no se pierde: queda marcado y se puede reintentar', () async {
    int respuesta = 400;
    final service = buildSync((_) => respuesta);
    await db.enqueueSyncOperation(const SyncOperation(
      operation: SyncOperation.upsert,
      clientUuid: 'uuid-x',
      pacienteId: 2,
      sistole: 125,
      diastole: 82,
      ritmoCardiaco: 70,
      fechaRegistro: '2026-06-01T08:15:30',
    ));
    await service.processQueue();

    expect(await db.countPendingSyncOperations(), 0);
    expect(await db.countRejectedSyncOperations(), 1);
    expect(service.status.value!.rejected, 1);

    await service.processQueue();
    expect(requests, hasLength(1), reason: 'no se reintenta solo');

    respuesta = 201;
    await service.retryAll();
    expect(service.status.value!.isSynced, isTrue);
  });

  test('una operación que siempre falla no bloquea a las demás', () async {
    final service = buildSync((r) => r.body.contains('"uuid-malo"') ? 500 : 201);
    for (final uuid in ['uuid-malo', 'uuid-2', 'uuid-3']) {
      await db.enqueueSyncOperation(SyncOperation(
        operation: SyncOperation.upsert,
        clientUuid: uuid,
        pacienteId: 1,
        sistole: 120,
        diastole: 80,
        ritmoCardiaco: 70,
        fechaRegistro: '2026-06-01T08:15:30',
      ));
    }
    await service.processQueue();

    expect(requests, hasLength(3));
    expect((await db.getPendingSyncOperations()).single.clientUuid, 'uuid-malo');
    expect(service.status.value!.pending, 1);
  });

  test('sin servidor no se intenta toda la cola', () async {
    final service = buildSync((_) => 503);
    await guardar();
    for (final uuid in ['uuid-1', 'uuid-2']) {
      await db.enqueueSyncOperation(SyncOperation(
          operation: SyncOperation.delete, clientUuid: uuid, pacienteId: 1));
    }
    await service.processQueue();

    expect(requests, hasLength(1));
    expect(await db.countPendingSyncOperations(), 2);
  });

  test('lo guardado mientras se envía otra lectura también sale', () async {
    bool agregada = false;
    final lento = SyncService(
      databaseService: db,
      baseUrl: 'https://api.test/api',
      client: MockClient((request) async {
        requests.add(request);
        if (!agregada) {
          agregada = true;
          await db.saveReading(TensionData(
            pacienteId: 1,
            sistole: 118,
            diastole: 76,
            ritmoCardiaco: 65,
            fechaHora: DateTime(2026, 6, 2, 8),
          ));
        }
        return http.Response('{}', 201);
      }),
    );
    addTearDown(lento.dispose);
    await db.saveReading(await guardar());
    await lento.processQueue();

    expect(requests, hasLength(2));
    expect(await db.countPendingSyncOperations(), 0);
  });

  test('un borrado usa DELETE con el uuid y la fecha para registros viejos', () async {
    final service = buildSync((_) => 200);
    final lectura = await guardar();

    await db.enqueueSyncOperation(SyncOperation(
      operation: SyncOperation.delete,
      clientUuid: lectura.clientUuid!,
      pacienteId: 2,
      fechaRegistro: formatFechaServidor(lectura.fechaHora),
      fechaRegistroOriginal: formatFechaServidor(lectura.fechaHora),
    ));
    await service.processQueue();

    final request = requests.single;
    expect(request.method, 'DELETE');
    expect(request.url.path, '/api/toma-tension/sync/${lectura.clientUuid}');
    expect(request.url.queryParameters, {
      'paciente_id': '2',
      'fecha_registro': '2026-06-01T08:15:30',
    });
  });

  test('clasificación de respuestas', () {
    expect(SyncService.classifyStatus(201), SyncSendResult.success);
    expect(SyncService.classifyStatus(500), SyncSendResult.retry);
    expect(SyncService.classifyStatus(429), SyncSendResult.unavailable);
    expect(SyncService.classifyStatus(401), SyncSendResult.retry);
    expect(SyncService.classifyStatus(404), SyncSendResult.rejected);
  });
}
