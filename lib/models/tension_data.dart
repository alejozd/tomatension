import 'package:flutter/material.dart';

enum TensionStatus {
  low,
  normal,
  elevated,
  hypertension1,
  hypertension2,
  crisis,
}

class TensionData {
  int? id;

  /// Paciente al que pertenece la lectura (ver `pacientesDisponibles`).
  int? pacienteId;

  /// Identificador estable de la lectura, compartido con el servidor para
  /// que los reintentos no dupliquen y para poder editarla o borrarla allá.
  String? clientUuid;

  int sistole;
  int diastole;
  int ritmoCardiaco;
  DateTime fechaHora;

  TensionData({
    this.id,
    this.pacienteId,
    this.clientUuid,
    required this.sistole,
    required this.diastole,
    required this.ritmoCardiaco,
    required this.fechaHora,
  });

  TensionData copyWith({
    int? id,
    int? pacienteId,
    String? clientUuid,
    int? sistole,
    int? diastole,
    int? ritmoCardiaco,
    DateTime? fechaHora,
  }) {
    return TensionData(
      id: id ?? this.id,
      pacienteId: pacienteId ?? this.pacienteId,
      clientUuid: clientUuid ?? this.clientUuid,
      sistole: sistole ?? this.sistole,
      diastole: diastole ?? this.diastole,
      ritmoCardiaco: ritmoCardiaco ?? this.ritmoCardiaco,
      fechaHora: fechaHora ?? this.fechaHora,
    );
  }

  TensionStatus get status {
    if (sistole > 180 || diastole > 120) {
      return TensionStatus.crisis;
    } else if (sistole < 90) {
      return TensionStatus.low;
    } else if (sistole >= 140 || diastole >= 90) {
      return TensionStatus.hypertension2;
    } else if (sistole >= 130 || diastole >= 80) {
      return TensionStatus.hypertension1;
    } else if (sistole >= 120 && diastole < 80) {
      return TensionStatus.elevated;
    } else if (diastole < 60) {
      return TensionStatus.low;
    } else {
      return TensionStatus.normal;
    }
  }

  bool get isLow => status == TensionStatus.low;

  bool get isCrisis => status == TensionStatus.crisis;

  String get statusName {
    switch (status) {
      case TensionStatus.low:
        return 'Presión baja';
      case TensionStatus.normal:
        return 'Normal';
      case TensionStatus.elevated:
        return 'Elevada';
      case TensionStatus.hypertension1:
        return 'Hipertensión Nivel 1';
      case TensionStatus.hypertension2:
        return 'Hipertensión Nivel 2';
      case TensionStatus.crisis:
        return 'Crisis de Hipertensión';
    }
  }

  Color get statusColor {
    switch (status) {
      case TensionStatus.low:
        return const Color(0xFF0284C7); // Sky 600
      case TensionStatus.normal:
        return const Color(0xFF10B981); // Emerald 500
      case TensionStatus.elevated:
        return const Color(0xFFFBBF24); // Amber 400
      case TensionStatus.hypertension1:
        return const Color(0xFFF97316); // Orange 500
      case TensionStatus.hypertension2:
        return const Color(0xFFEF4444); // Red 500
      case TensionStatus.crisis:
        return const Color(0xFF7F1D1D); // Red 900
    }
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'paciente_id': pacienteId,
      'client_uuid': clientUuid,
      'sistole': sistole,
      'diastole': diastole,
      'ritmoCardiaco': ritmoCardiaco,
      'fechaHora': fechaHora.toIso8601String(),
    };
  }

  /// Acepta tanto las columnas de esta app como las de la base de datos
  /// heredada de la versión Xamarin (nombres con mayúscula y fechas en ticks
  /// de .NET).
  factory TensionData.fromMap(Map<String, dynamic> map) {
    return TensionData(
      id: _toIntOrNull(map['id'] ?? map['Id']),
      pacienteId: _toIntOrNull(map['paciente_id']),
      clientUuid: map['client_uuid'] as String?,
      sistole: _toIntOrNull(map['sistole'] ?? map['Sistole']) ?? 0,
      diastole: _toIntOrNull(map['diastole'] ?? map['Diastole']) ?? 0,
      ritmoCardiaco:
          _toIntOrNull(map['ritmoCardiaco'] ?? map['RitmoCardiaco']) ?? 0,
      fechaHora: parseFecha(map['fechaHora'] ?? map['FechaHora']),
    );
  }

  /// Convierte la fecha guardada (texto ISO 8601 o ticks de .NET) a
  /// [DateTime]. Si no se puede interpretar, usa la fecha actual.
  static DateTime parseFecha(dynamic raw) {
    if (raw is String) {
      return DateTime.tryParse(raw) ?? DateTime.now();
    }
    if (raw is int) {
      const int netTicksEpochDifference = 621355968000000000;
      return DateTime.fromMicrosecondsSinceEpoch(
        (raw - netTicksEpochDifference) ~/ 10,
      );
    }
    return DateTime.now();
  }

  static int? _toIntOrNull(dynamic raw) {
    if (raw == null) return null;
    if (raw is int) return raw;
    return int.tryParse(raw.toString());
  }
}
