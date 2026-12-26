import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tomatension/models/tension_data.dart';
import 'package:tomatension/services/database_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  final service = DatabaseService();
  late Directory tempDir;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    tempDir = Directory.systemTemp.createTempSync('tomatension_db_test');
    DatabaseService.databasePathOverride = p.join(tempDir.path, 'tension_data.db');
  });

  tearDown(() async {
    await service.closeDatabase();
    DatabaseService.databasePathOverride = null;
    tempDir.deleteSync(recursive: true);
  });

  TensionData lectura(int pacienteId, DateTime fecha, {int sistole = 120}) => TensionData(
        pacienteId: pacienteId,
        sistole: sistole,
        diastole: 80,
        ritmoCardiaco: 70,
        fechaHora: fecha,
      );

  group('lecturas', () {
    test('insertar asigna id y uuid', () async {
      final guardada = await service.insertTensionData(lectura(1, DateTime(2026, 5, 1, 8)));

      expect(guardada.id, isNotNull);
      expect(guardada.clientUuid, matches(RegExp(r'^[0-9a-f-]{36}$')));
    });

    test('insertar sin paciente falla', () async {
      expect(
        () => service.insertTensionData(TensionData(
          sistole: 120,
          diastole: 80,
          ritmoCardiaco: 70,
          fechaHora: DateTime.now(),
        )),
        throwsArgumentError,
      );
    });

    test('el rango de fechas filtra por paciente e incluye todo el último día', () async {
      await service.insertTensionData(lectura(1, DateTime(2026, 5, 1, 8)));
      await service.insertTensionData(lectura(1, DateTime(2026, 5, 3, 23, 59)));
      await service.insertTensionData(lectura(1, DateTime(2026, 5, 4, 0, 1)));
      await service.insertTensionData(lectura(2, DateTime(2026, 5, 2, 9)));

      final paciente1 = await service.getTensionDataByDateRange(
        DateTime(2026, 5, 1),
        DateTime(2026, 5, 3),
        pacienteId: 1,
      );
      final paciente2 = await service.getTensionDataByDateRange(
        DateTime(2026, 5, 1),
        DateTime(2026, 5, 3),
        pacienteId: 2,
      );

      expect(paciente1.map((d) => d.fechaHora.day), [1, 3]);
      expect(paciente2, hasLength(1));
    });

    test('reinsertar una lectura borrada conserva id y uuid (deshacer)', () async {
      final guardada = await service.insertTensionData(lectura(1, DateTime(2026, 5, 1, 8)));
      await service.deleteTensionData(guardada.id!);

      final restaurada = await service.insertTensionData(guardada);

      expect(restaurada.id, guardada.id);
      expect(restaurada.clientUuid, guardada.clientUuid);
    });
  });

  group('lectura y envío en una sola transacción', () {
    test('guardar y borrar dejan su operación pendiente', () async {
      final guardada = await service.saveReading(lectura(1, DateTime(2026, 5, 1, 8)));
      var cola = await service.getPendingSyncOperations();
      expect(cola.single.operation, SyncOperation.upsert);
      expect(cola.single.clientUuid, guardada.clientUuid);

      await service.deleteReading(guardada);
      cola = await service.getPendingSyncOperations();
      expect(cola.single.operation, SyncOperation.delete);
      expect(
        await service.getTensionDataByDateRange(DateTime(2026, 5), DateTime(2026, 5, 2),
            pacienteId: 1),
        isEmpty,
      );
    });

    test('editar conserva el id y manda la fecha anterior', () async {
      final antes = await service.insertTensionData(lectura(1, DateTime(2026, 5, 1, 8)));
      final despues = await service.saveReading(
        antes.copyWith(sistole: 131, fechaHora: DateTime(2026, 5, 1, 9)),
        fechaAnterior: antes.fechaHora,
      );

      expect(despues.id, antes.id);
      final op = (await service.getPendingSyncOperations()).single;
      expect(op.sistole, 131);
      expect(op.fechaRegistroOriginal, '2026-05-01T08:00:00');
    });

    test('si falla la cola, tampoco se guarda ni se borra la lectura', () async {
      final guardada = await service.insertTensionData(lectura(1, DateTime(2026, 5, 1, 8)));
      final db = await service.database;
      await db.execute('DROP TABLE SyncQueue');

      await expectLater(
        service.saveReading(lectura(1, DateTime(2026, 5, 1, 10))),
        throwsA(isA<DatabaseException>()),
      );
      await expectLater(service.deleteReading(guardada), throwsA(isA<DatabaseException>()));

      final quedan = await service.getTensionDataByDateRange(
        DateTime(2026, 5),
        DateTime(2026, 5, 2),
        pacienteId: 1,
      );
      expect(quedan.single.id, guardada.id);
    });
  });

  group('cola de sincronización', () {
    test('una operación nueva para la misma lectura reemplaza a la anterior', () async {
      await service.enqueueSyncOperation(const SyncOperation(
        operation: SyncOperation.upsert,
        clientUuid: 'uuid-1',
        pacienteId: 1,
        sistole: 120,
        diastole: 80,
        ritmoCardiaco: 70,
        fechaRegistro: '2026-05-01T08:00:00',
        fechaRegistroOriginal: '2026-05-01T07:00:00',
      ));
      await service.enqueueSyncOperation(const SyncOperation(
        operation: SyncOperation.delete,
        clientUuid: 'uuid-1',
        pacienteId: 1,
        fechaRegistro: '2026-05-01T08:00:00',
        fechaRegistroOriginal: '2026-05-01T08:00:00',
      ));

      final pending = await service.getPendingSyncOperations();
      expect(pending, hasLength(1));
      expect(pending.single.operation, SyncOperation.delete);
      // Conserva la fecha que conoce el servidor (la primera operación no llegó).
      expect(pending.single.fechaRegistroOriginal, '2026-05-01T07:00:00');
    });
  });

  group('migraciones', () {
    test('desde la v3: conserva la cola y agrega las columnas nuevas', () async {
      final v3 = await openDatabase(DatabaseService.databasePathOverride!, version: 3,
          onCreate: (db, _) async {
        await db.execute(
          'CREATE TABLE TensionData(id INTEGER PRIMARY KEY AUTOINCREMENT, sistole INTEGER, '
          'diastole INTEGER, ritmoCardiaco INTEGER, fechaHora TEXT, paciente_id INTEGER, '
          'client_uuid TEXT)',
        );
        await db.execute(
          'CREATE TABLE SyncQueue(id INTEGER PRIMARY KEY AUTOINCREMENT, operation TEXT NOT NULL, '
          'client_uuid TEXT NOT NULL, paciente_id INTEGER NOT NULL, sistole INTEGER, '
          'diastole INTEGER, ritmoCardiaco INTEGER, fecha_registro TEXT, '
          'fecha_registro_original TEXT, created_at TEXT NOT NULL)',
        );
      });
      await v3.insert('SyncQueue', {
        'operation': 'delete',
        'client_uuid': 'uuid-v3',
        'paciente_id': 1,
        'created_at': '2026-05-01T08:00:00',
      });
      await v3.close();

      final op = (await service.getPendingSyncOperations()).single;
      expect(op.clientUuid, 'uuid-v3');
      await service.markSyncRejected(op.id!, 'HTTP 400');
      expect(await service.countPendingSyncOperations(), 0);
      expect(await service.countRejectedSyncOperations(), 1);
    });

    test('desde la v2: asigna paciente activo, uuid y mueve la cola vieja', () async {
      SharedPreferences.setMockInitialValues({'paciente_id_activo': 2});
      final path = DatabaseService.databasePathOverride!;

      final v2 = await openDatabase(path, version: 2, onCreate: (db, _) async {
        await db.execute(
          'CREATE TABLE TensionData(id INTEGER PRIMARY KEY AUTOINCREMENT, sistole INTEGER, '
          'diastole INTEGER, ritmoCardiaco INTEGER, fechaHora TEXT)',
        );
        await db.execute(
          'CREATE TABLE PendingSyncTensionData(id INTEGER PRIMARY KEY AUTOINCREMENT, '
          'paciente_id INTEGER NOT NULL, sistole INTEGER NOT NULL, diastole INTEGER NOT NULL, '
          'ritmoCardiaco INTEGER NOT NULL, fecha_registro TEXT NOT NULL, created_at TEXT NOT NULL)',
        );
      });
      await v2.insert('TensionData', {
        'sistole': 130,
        'diastole': 85,
        'ritmoCardiaco': 72,
        'fechaHora': '2026-04-10T07:30:00.000',
      });
      await v2.insert('PendingSyncTensionData', {
        'paciente_id': 2,
        'sistole': 130,
        'diastole': 85,
        'ritmoCardiaco': 72,
        'fecha_registro': '2026-04-10T07:30:00',
        'created_at': '2026-04-10T07:31:00',
      });
      await v2.close();

      final data = await service.getTensionDataByDateRange(
        DateTime(2026, 4, 1),
        DateTime(2026, 4, 30),
        pacienteId: 2,
      );
      expect(data, hasLength(1));
      expect(data.single.clientUuid, isNotNull);

      final pending = await service.getPendingSyncOperations();
      expect(pending.single.clientUuid, data.single.clientUuid);
      expect(pending.single.fechaRegistroOriginal, '2026-04-10T07:30:00');

      final db = await service.database;
      final oldTable = await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE name='PendingSyncTensionData'",
      );
      expect(oldTable, isEmpty);
    });

    test('backup de la app Xamarin: columnas con mayúscula y fechas en ticks', () async {
      final path = DatabaseService.databasePathOverride!;
      final xamarin = await openDatabase(path);
      await xamarin.execute(
        'CREATE TABLE TensionData(Id INTEGER PRIMARY KEY AUTOINCREMENT, Sistole INTEGER, '
        'Diastole INTEGER, RitmoCardiaco INTEGER, FechaHora INTEGER)',
      );
      final DateTime fecha = DateTime(2024, 3, 15, 9, 45);
      const int netEpochTicks = 621355968000000000;
      await xamarin.insert('TensionData', {
        'Sistole': 140,
        'Diastole': 90,
        'RitmoCardiaco': 80,
        'FechaHora': fecha.microsecondsSinceEpoch * 10 + netEpochTicks,
      });
      await xamarin.close();

      final data = await service.getTensionDataByDateRange(
        DateTime(2024, 3, 1),
        DateTime(2024, 3, 31),
        pacienteId: 1,
      );

      expect(data, hasLength(1));
      expect(data.single.sistole, 140);
      expect(data.single.fechaHora, fecha);
    });
  });
}
