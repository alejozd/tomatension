import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:tomatension/models/tension_data.dart';
import 'package:tomatension/services/reminder_service.dart';
import 'package:tomatension/services/sync_service.dart';
import 'package:tomatension/utils/uuid.dart';

/// Mismo instante como DateTime local del sistema (TZDateTime.toLocal usa
/// tz.local, que en tests es UTC).
DateTime _asLocal(tz.TZDateTime value) =>
    DateTime.fromMillisecondsSinceEpoch(value.millisecondsSinceEpoch);

void main() {
  test('generateUuidV4 produce UUIDs v4 válidos y distintos', () {
    final regex = RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$');
    final uuids = List.generate(50, (_) => generateUuidV4());
    expect(uuids.every(regex.hasMatch), isTrue);
    expect(uuids.toSet(), hasLength(50));
  });

  test('formatFechaServidor quita las fracciones de segundo', () {
    expect(formatFechaServidor(DateTime(2026, 1, 2, 3, 4, 5, 678)), '2026-01-02T03:04:05');
  });

  test('isCrisis por encima de 180/120', () {
    TensionData d(int s, int di) =>
        TensionData(sistole: s, diastole: di, ritmoCardiaco: 70, fechaHora: DateTime(2026));
    expect(d(181, 90).isCrisis, isTrue);
    expect(d(150, 121).isCrisis, isTrue);
    expect(d(180, 120).isCrisis, isFalse);
  });

  group('ReminderStore', () {
    test('formatea y lee horas', () {
      expect(ReminderStore.formatTime(const TimeOfDay(hour: 7, minute: 5)), '07:05');
      expect(ReminderStore.parseTime('21:30'), const TimeOfDay(hour: 21, minute: 30));
      expect(ReminderStore.parseTime('25:00'), isNull);
      expect(ReminderStore.parseTime('abc'), isNull);
    });

    test('ordena y quita duplicados', () {
      final sorted = ReminderStore.sortTimes(const [
        TimeOfDay(hour: 20, minute: 0),
        TimeOfDay(hour: 8, minute: 0),
        TimeOfDay(hour: 20, minute: 0),
      ]);
      expect(sorted, const [TimeOfDay(hour: 8, minute: 0), TimeOfDay(hour: 20, minute: 0)]);
    });
  });

  group('ReminderService.nextInstanceOf', () {
    test('si la hora ya pasó hoy, programa para mañana', () {
      final now = DateTime(2026, 5, 10, 9, 0);
      final next = ReminderService.nextInstanceOf(const TimeOfDay(hour: 8, minute: 0), now);
      expect(next.location, tz.UTC);
      expect(_asLocal(next), DateTime(2026, 5, 11, 8, 0));
    });

    test('si la hora todavía no llega, programa para hoy', () {
      final now = DateTime(2026, 5, 10, 7, 0);
      final next = ReminderService.nextInstanceOf(const TimeOfDay(hour: 8, minute: 0), now);
      expect(_asLocal(next), DateTime(2026, 5, 10, 8, 0));
    });
  });
}
