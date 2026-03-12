import 'package:flutter/material.dart';

enum TensionStatus {
  normal,
  elevated,
  hypertension1,
  hypertension2,
  crisis,
}

class TensionData {
  int? id;
  int sistole;
  int diastole;
  int ritmoCardiaco;
  DateTime fechaHora;

  TensionData({
    this.id,
    required this.sistole,
    required this.diastole,
    required this.ritmoCardiaco,
    required this.fechaHora,
  });

  TensionStatus get status {
    if (sistole > 180 || diastole > 120) {
      return TensionStatus.crisis;
    } else if (sistole >= 140 || diastole >= 90) {
      return TensionStatus.hypertension2;
    } else if (sistole >= 130 || diastole >= 80) {
      return TensionStatus.hypertension1;
    } else if (sistole >= 120 && diastole < 80) {
      return TensionStatus.elevated;
    } else {
      return TensionStatus.normal;
    }
  }

  String get statusName {
    switch (status) {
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
      'sistole': sistole,
      'diastole': diastole,
      'ritmoCardiaco': ritmoCardiaco,
      'fechaHora': fechaHora.toIso8601String(),
    };
  }

  factory TensionData.fromMap(Map<String, dynamic> map) {
    final dynamic rawId = map['id'] ?? map['Id'];

    int parsedSistole = 0;
    final dynamic rawSistole = map['sistole'] ?? map['Sistole'];
    if (rawSistole is int) {
      parsedSistole = rawSistole;
    } else if (rawSistole != null) {
      parsedSistole = int.tryParse(rawSistole.toString()) ?? 0;
    }

    int parsedDiastole = 0;
    final dynamic rawDiastole = map['diastole'] ?? map['Diastole'];
    if (rawDiastole is int) {
      parsedDiastole = rawDiastole;
    } else if (rawDiastole != null) {
      parsedDiastole = int.tryParse(rawDiastole.toString()) ?? 0;
    }

    int parsedRitmoCardiaco = 0;
    final dynamic rawRitmoCardiaco = map['ritmoCardiaco'] ?? map['RitmoCardiaco'];
    if (rawRitmoCardiaco is int) {
      parsedRitmoCardiaco = rawRitmoCardiaco;
    } else if (rawRitmoCardiaco != null) {
      parsedRitmoCardiaco = int.tryParse(rawRitmoCardiaco.toString()) ?? 0;
    }

    DateTime parsedFechaHora;
    final dynamic rawFechaHora = map['fechaHora'] ?? map['FechaHora'];
    if (rawFechaHora is String) {
      try {
        parsedFechaHora = DateTime.parse(rawFechaHora);
      } catch (e) {
        parsedFechaHora = DateTime.now();
      }
    } else if (rawFechaHora is int) {
      final int netTicks = rawFechaHora;
      const int netTicksEpochDifference = 621355968000000000;
      final int dartMicroseconds = (netTicks - netTicksEpochDifference) ~/ 10;
      parsedFechaHora = DateTime.fromMicrosecondsSinceEpoch(dartMicroseconds);
    } else {
      parsedFechaHora = DateTime.now();
    }

    return TensionData(
      id: rawId as int?,
      sistole: parsedSistole,
      diastole: parsedDiastole,
      ritmoCardiaco: parsedRitmoCardiaco,
      fechaHora: parsedFechaHora,
    );
  }
}
