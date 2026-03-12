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
  });
}
