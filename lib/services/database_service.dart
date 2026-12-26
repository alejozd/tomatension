import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

import '../models/tension_data.dart';
import '../utils/uuid.dart';
import 'paciente_preference_service.dart';

/// Formato de fecha que espera el servidor (sin fracciones de segundo).
String formatFechaServidor(DateTime fecha) => fecha.toIso8601String().split('.').first;

/// Operación pendiente de enviar al servidor (patrón "outbox"): se guarda
/// primero en la base local y luego [SyncService] la envía y la borra.
class SyncOperation {
  const SyncOperation({
    this.id,
    required this.operation,
    required this.clientUuid,
    required this.pacienteId,
    this.sistole,
    this.diastole,
    this.ritmoCardiaco,
    this.fechaRegistro,
    this.fechaRegistroOriginal,
  });

  /// Alta o edición. En una edición, [fechaAnterior] es la fecha que tenía la
  /// lectura antes de editarla.
  factory SyncOperation.upsertOf(TensionData data, {DateTime? fechaAnterior}) => SyncOperation(
        operation: upsert,
        clientUuid: data.clientUuid!,
        pacienteId: data.pacienteId!,
        sistole: data.sistole,
        diastole: data.diastole,
        ritmoCardiaco: data.ritmoCardiaco,
        fechaRegistro: formatFechaServidor(data.fechaHora),
        fechaRegistroOriginal: fechaAnterior == null ? null : formatFechaServidor(fechaAnterior),
      );

  factory SyncOperation.deleteOf(TensionData data) => SyncOperation(
        operation: delete,
        clientUuid: data.clientUuid!,
        pacienteId: data.pacienteId!,
        fechaRegistro: formatFechaServidor(data.fechaHora),
        fechaRegistroOriginal: formatFechaServidor(data.fechaHora),
      );

  static const String upsert = 'upsert';
  static const String delete = 'delete';

  final int? id;
  final String operation;
  final String clientUuid;
  final int pacienteId;
  final int? sistole;
  final int? diastole;
  final int? ritmoCardiaco;

  /// Fecha de la lectura en el formato que espera el servidor.
  final String? fechaRegistro;

  /// Fecha que tenía la lectura la última vez que el servidor pudo verla.
  /// Sirve para que el servidor encuentre registros antiguos sin uuid.
  final String? fechaRegistroOriginal;

  Map<String, dynamic> toMap() => {
        'id': id,
        'operation': operation,
        'client_uuid': clientUuid,
        'paciente_id': pacienteId,
        'sistole': sistole,
        'diastole': diastole,
        'ritmoCardiaco': ritmoCardiaco,
        'fecha_registro': fechaRegistro,
        'fecha_registro_original': fechaRegistroOriginal,
      };

  factory SyncOperation.fromMap(Map<String, dynamic> map) => SyncOperation(
        id: map['id'] as int?,
        operation: map['operation'] as String,
        clientUuid: map['client_uuid'] as String,
        pacienteId: map['paciente_id'] as int,
        sistole: map['sistole'] as int?,
        diastole: map['diastole'] as int?,
        ritmoCardiaco: map['ritmoCardiaco'] as int?,
        fechaRegistro: map['fecha_registro'] as String?,
        fechaRegistroOriginal: map['fecha_registro_original'] as String?,
      );
}

class DatabaseService {
  static Database? _database;

  static const String databaseFileName = 'tension_data.db';
  static const int schemaVersion = 4;

  /// Solo para tests: ruta alternativa (p. ej. `inMemoryDatabasePath`).
  @visibleForTesting
  static String? databasePathOverride;

  static Future<String> databaseFilePath() async {
    final String? override = databasePathOverride;
    if (override != null) return override;
    return join(await getDatabasesPath(), databaseFileName);
  }

  Future<Database> get database async {
    return _database ??= await _initDatabase();
  }

  Future<Database> _initDatabase() async {
    return openDatabase(
      await databaseFilePath(),
      version: schemaVersion,
      // Ambos caminos usan la misma rutina idempotente. Así también funciona
      // al restaurar un backup de cualquier versión anterior (incluida la
      // base de la app Xamarin, que no trae número de versión).
      onCreate: (db, _) => _ensureSchema(db),
      onUpgrade: (db, _, __) => _ensureSchema(db),
    );
  }

  Future<void> closeDatabase() async {
    final Database? db = _database;
    _database = null;
    if (db != null && db.isOpen) {
      await db.close();
    }
  }

  // ---------------------------------------------------------------------------
  // Esquema y migraciones
  // ---------------------------------------------------------------------------

  Future<void> _ensureSchema(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS TensionData(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        sistole INTEGER,
        diastole INTEGER,
        ritmoCardiaco INTEGER,
        fechaHora TEXT,
        paciente_id INTEGER,
        client_uuid TEXT
      )
    ''');

    final Set<String> columns = (await db.rawQuery('PRAGMA table_info(TensionData)'))
        .map((c) => (c['name'] as String).toLowerCase())
        .toSet();
    if (!columns.contains('paciente_id')) {
      await db.execute('ALTER TABLE TensionData ADD COLUMN paciente_id INTEGER');
    }
    if (!columns.contains('client_uuid')) {
      await db.execute('ALTER TABLE TensionData ADD COLUMN client_uuid TEXT');
    }

    await _normalizeLegacyDates(db);
    await _assignLegacyPaciente(db);
    await _assignMissingUuids(db);

    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_tension_paciente_fecha '
      'ON TensionData(paciente_id, fechaHora)',
    );
    await db.execute(
      'CREATE UNIQUE INDEX IF NOT EXISTS idx_tension_client_uuid '
      'ON TensionData(client_uuid)',
    );

    await db.execute('''
      CREATE TABLE IF NOT EXISTS SyncQueue(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        operation TEXT NOT NULL,
        client_uuid TEXT NOT NULL,
        paciente_id INTEGER NOT NULL,
        sistole INTEGER,
        diastole INTEGER,
        ritmoCardiaco INTEGER,
        fecha_registro TEXT,
        fecha_registro_original TEXT,
        created_at TEXT NOT NULL
      )
    ''');
    final Set<String> queueColumns = (await db.rawQuery('PRAGMA table_info(SyncQueue)'))
        .map((c) => c['name'] as String)
        .toSet();
    if (!queueColumns.contains('attempts')) {
      await db.execute('ALTER TABLE SyncQueue ADD COLUMN attempts INTEGER NOT NULL DEFAULT 0');
    }
    if (!queueColumns.contains('rejected_reason')) {
      await db.execute('ALTER TABLE SyncQueue ADD COLUMN rejected_reason TEXT');
    }

    await _migrateLegacyPendingSync(db);
  }

  /// La base de Xamarin guardaba la fecha como ticks de .NET (entero). Se
  /// pasa a texto ISO para que los filtros por rango de fechas la incluyan.
  Future<void> _normalizeLegacyDates(Database db) async {
    final rows = await db.rawQuery(
      "SELECT id AS id, fechaHora AS fechaHora FROM TensionData WHERE typeof(fechaHora) = 'integer'",
    );
    for (final row in rows) {
      final DateTime fecha = TensionData.parseFecha(row['fechaHora']);
      await db.update(
        'TensionData',
        {'fechaHora': fecha.toIso8601String()},
        where: 'id = ?',
        whereArgs: [row['id']],
      );
    }
  }

  /// Las lecturas de antes de la v3 no tenían paciente: se asignan al
  /// paciente activo del dispositivo (o al primero si no hay ninguno).
  Future<void> _assignLegacyPaciente(Database db) async {
    final int pendientes = Sqflite.firstIntValue(await db.rawQuery(
          'SELECT COUNT(*) FROM TensionData WHERE paciente_id IS NULL',
        )) ??
        0;
    if (pendientes == 0) return;

    final paciente = await PacientePreferenceService().getPacienteActivoOrDefault();
    await db.rawUpdate(
      'UPDATE TensionData SET paciente_id = ? WHERE paciente_id IS NULL',
      [paciente.id],
    );
  }

  Future<void> _assignMissingUuids(Database db) async {
    final rows = await db.rawQuery(
      'SELECT id AS id FROM TensionData WHERE client_uuid IS NULL',
    );
    for (final row in rows) {
      await db.update(
        'TensionData',
        {'client_uuid': generateUuidV4()},
        where: 'id = ?',
        whereArgs: [row['id']],
      );
    }
  }

  /// Pasa la cola de la v2 (`PendingSyncTensionData`, solo altas) a la nueva
  /// `SyncQueue`, enlazando cada pendiente con su lectura local si se puede.
  Future<void> _migrateLegacyPendingSync(Database db) async {
    final tables = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type='table' AND name='PendingSyncTensionData'",
    );
    if (tables.isEmpty) return;

    final pending = await db.query('PendingSyncTensionData', orderBy: 'id ASC');
    for (final row in pending) {
      final match = await db.rawQuery(
        'SELECT client_uuid FROM TensionData '
        'WHERE substr(fechaHora, 1, 19) = ? AND sistole = ? AND diastole = ? '
        'AND ritmoCardiaco = ? LIMIT 1',
        [row['fecha_registro'], row['sistole'], row['diastole'], row['ritmoCardiaco']],
      );
      final String uuid = match.isNotEmpty
          ? match.first['client_uuid'] as String
          : generateUuidV4();

      await db.insert('SyncQueue', {
        'operation': SyncOperation.upsert,
        'client_uuid': uuid,
        'paciente_id': row['paciente_id'],
        'sistole': row['sistole'],
        'diastole': row['diastole'],
        'ritmoCardiaco': row['ritmoCardiaco'],
        'fecha_registro': row['fecha_registro'],
        // Si la v2 alcanzó a enviarla sin recibir respuesta, el servidor la
        // tiene sin uuid: con esta fecha la encuentra en vez de duplicarla.
        'fecha_registro_original': row['fecha_registro'],
        'created_at': row['created_at'] ?? DateTime.now().toIso8601String(),
      });
    }
    await db.execute('DROP TABLE PendingSyncTensionData');
  }

  // ---------------------------------------------------------------------------
  // Lecturas
  // ---------------------------------------------------------------------------

  /// Inserta la lectura (o la reemplaza si ya existe ese id, como al deshacer
  /// un borrado). Le asigna un uuid si no tiene. Devuelve la lectura guardada.
  Future<TensionData> insertTensionData(TensionData data) async {
    if (data.pacienteId == null) {
      throw ArgumentError('La lectura debe tener pacienteId');
    }
    final TensionData toSave = data.copyWith(clientUuid: data.clientUuid ?? generateUuidV4());
    final db = await database;
    final int id = await db.insert(
      'TensionData',
      toSave.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    return toSave.copyWith(id: id);
  }

  /// Guarda la lectura (nueva, editada o recuperada) y su envío pendiente en
  /// una sola transacción: o quedan los dos o ninguno, aunque Android cierre
  /// la app justo en medio.
  Future<TensionData> saveReading(TensionData data, {DateTime? fechaAnterior}) async {
    if (data.pacienteId == null) {
      throw ArgumentError('La lectura debe tener pacienteId');
    }
    final TensionData toSave = data.copyWith(clientUuid: data.clientUuid ?? generateUuidV4());
    final db = await database;
    return db.transaction((txn) async {
      final int id = await txn.insert(
        'TensionData',
        toSave.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      await _enqueue(txn, SyncOperation.upsertOf(toSave, fechaAnterior: fechaAnterior));
      return toSave.copyWith(id: id);
    });
  }

  /// Borra la lectura y deja pendiente su borrado en el servidor, en una sola
  /// transacción.
  Future<void> deleteReading(TensionData data) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('TensionData', where: 'id = ?', whereArgs: [data.id]);
      if (data.clientUuid != null && data.pacienteId != null) {
        await _enqueue(txn, SyncOperation.deleteOf(data));
      }
    });
  }

  Future<int> updateTensionData(TensionData data) async {
    final db = await database;
    return db.update(
      'TensionData',
      data.toMap(),
      where: 'id = ?',
      whereArgs: [data.id],
    );
  }

  Future<int> deleteTensionData(int id) async {
    final db = await database;
    return db.delete('TensionData', where: 'id = ?', whereArgs: [id]);
  }

  Future<List<TensionData>> getTensionDataByDateRange(
    DateTime startDate,
    DateTime endDate, {
    required int pacienteId,
  }) async {
    final db = await database;
    final DateTime startOfDay = DateTime(startDate.year, startDate.month, startDate.day);
    final DateTime endOfDay =
        DateTime(endDate.year, endDate.month, endDate.day, 23, 59, 59, 999, 999);

    final List<Map<String, dynamic>> maps = await db.query(
      'TensionData',
      where: 'paciente_id = ? AND fechaHora BETWEEN ? AND ?',
      whereArgs: [pacienteId, startOfDay.toIso8601String(), endOfDay.toIso8601String()],
      orderBy: 'fechaHora ASC',
    );
    return maps.map(TensionData.fromMap).toList();
  }

  // ---------------------------------------------------------------------------
  // Cola de sincronización
  // ---------------------------------------------------------------------------

  Future<void> enqueueSyncOperation(SyncOperation operation) async {
    final db = await database;
    await db.transaction((txn) => _enqueue(txn, operation));
  }

  /// Encola una operación. Si ya había otra pendiente para la misma lectura,
  /// la reemplaza (solo importa el último estado) conservando la fecha que
  /// el servidor conoce, porque la operación anterior nunca llegó allá.
  Future<void> _enqueue(Transaction txn, SyncOperation operation) async {
    final previous = await txn.query(
      'SyncQueue',
      where: 'client_uuid = ?',
      whereArgs: [operation.clientUuid],
      orderBy: 'id ASC',
      limit: 1,
    );
    final String? original = previous.isNotEmpty
        ? previous.first['fecha_registro_original'] as String?
        : operation.fechaRegistroOriginal;

    await txn.delete('SyncQueue', where: 'client_uuid = ?', whereArgs: [operation.clientUuid]);
    await txn.insert('SyncQueue', {
      ...operation.toMap(),
      'id': null,
      'fecha_registro_original': original,
      'created_at': DateTime.now().toIso8601String(),
    });
  }

  /// Operaciones por enviar. Las que ya han fallado van al final, para que no
  /// retrasen a las demás. No incluye las rechazadas por el servidor.
  Future<List<SyncOperation>> getPendingSyncOperations() async {
    final db = await database;
    final rows = await db.query(
      'SyncQueue',
      where: 'rejected_reason IS NULL',
      orderBy: 'attempts ASC, id ASC',
    );
    return rows.map(SyncOperation.fromMap).toList();
  }

  Future<void> markSyncFailure(int id) async {
    final db = await database;
    await db.rawUpdate('UPDATE SyncQueue SET attempts = attempts + 1 WHERE id = ?', [id]);
  }

  /// El servidor no aceptó la operación: se conserva para poder mostrarlo y
  /// reintentarla a mano, en vez de perderla.
  Future<void> markSyncRejected(int id, String reason) async {
    final db = await database;
    await db.update('SyncQueue', {'rejected_reason': reason}, where: 'id = ?', whereArgs: [id]);
  }

  Future<void> clearSyncRejections() async {
    final db = await database;
    await db.update('SyncQueue', {'rejected_reason': null});
  }

  Future<void> removeSyncOperation(int id) async {
    final db = await database;
    await db.delete('SyncQueue', where: 'id = ?', whereArgs: [id]);
  }

  Future<int> countPendingSyncOperations() => _countQueue('rejected_reason IS NULL');

  Future<int> countRejectedSyncOperations() => _countQueue('rejected_reason IS NOT NULL');

  Future<int> _countQueue(String where) async {
    final db = await database;
    return Sqflite.firstIntValue(
          await db.rawQuery('SELECT COUNT(*) FROM SyncQueue WHERE $where'),
        ) ??
        0;
  }
}
