import 'package:flutter_test/flutter_test.dart';
import 'package:tomatension/models/tension_data.dart';
import 'package:flutter/material.dart';

void main() {
  group('TensionData AHA Categorization', () {
    test('Normal blood pressure', () {
      final data = TensionData(sistole: 110, diastole: 70, ritmoCardiaco: 70, fechaHora: DateTime.now());
      expect(data.status, TensionStatus.normal);
      expect(data.statusName, 'Normal');
      expect(data.statusColor, const Color(0xFF10B981));
    });

    test('Elevated blood pressure', () {
      final data = TensionData(sistole: 125, diastole: 75, ritmoCardiaco: 70, fechaHora: DateTime.now());
      expect(data.status, TensionStatus.elevated);
      expect(data.statusName, 'Elevada');
    });

    test('Hypertension Stage 1', () {
      final data = TensionData(sistole: 135, diastole: 85, ritmoCardiaco: 70, fechaHora: DateTime.now());
      expect(data.status, TensionStatus.hypertension1);
      expect(data.statusName, 'Hipertensión Nivel 1');
    });

    test('Hypertension Stage 2 (Systolic)', () {
      final data = TensionData(sistole: 145, diastole: 85, ritmoCardiaco: 70, fechaHora: DateTime.now());
      expect(data.status, TensionStatus.hypertension2);
    });

    test('Hypertension Stage 2 (Diastolic)', () {
      final data = TensionData(sistole: 120, diastole: 95, ritmoCardiaco: 70, fechaHora: DateTime.now());
      expect(data.status, TensionStatus.hypertension2);
    });

    test('Hypertensive Crisis (Systolic)', () {
      final data = TensionData(sistole: 185, diastole: 110, ritmoCardiaco: 70, fechaHora: DateTime.now());
      expect(data.status, TensionStatus.crisis);
      expect(data.statusName, 'Crisis de Hipertensión');
    });

    test('Hypertensive Crisis (Diastolic)', () {
      final data = TensionData(sistole: 160, diastole: 125, ritmoCardiaco: 70, fechaHora: DateTime.now());
      expect(data.status, TensionStatus.crisis);
    });

    test('Presión baja: sistólica < 90 o diastólica < 60', () {
      TensionStatus estado(int sis, int dia) =>
          TensionData(sistole: sis, diastole: dia, ritmoCardiaco: 70, fechaHora: DateTime(2026))
              .status;

      expect(estado(75, 45), TensionStatus.low);
      expect(estado(89, 70), TensionStatus.low);
      expect(estado(110, 59), TensionStatus.low);
      expect(estado(90, 60), TensionStatus.normal);
      // Una sistólica alta manda sobre una diastólica baja.
      expect(estado(125, 55), TensionStatus.elevated);
      expect(estado(150, 55), TensionStatus.hypertension2);
    });
  });
}
