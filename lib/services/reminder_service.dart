import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

/// Horas del día guardadas localmente para recordar tomarse la tensión.
class ReminderStore {
  static const String _key = 'recordatorios_horas';

  Future<List<TimeOfDay>> load() async {
    final prefs = await SharedPreferences.getInstance();
    final List<String> raw = prefs.getStringList(_key) ?? const [];
    final List<TimeOfDay> times = raw.map(parseTime).whereType<TimeOfDay>().toList();
    return sortTimes(times);
  }

  Future<void> save(List<TimeOfDay> times) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_key, sortTimes(times).map(formatTime).toList());
  }

  static String formatTime(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  static TimeOfDay? parseTime(String value) {
    final parts = value.split(':');
    if (parts.length != 2) return null;
    final int? h = int.tryParse(parts[0]);
    final int? m = int.tryParse(parts[1]);
    if (h == null || m == null || h < 0 || h > 23 || m < 0 || m > 59) return null;
    return TimeOfDay(hour: h, minute: m);
  }

  static List<TimeOfDay> sortTimes(List<TimeOfDay> times) {
    final unique = <String, TimeOfDay>{for (final t in times) formatTime(t): t};
    return unique.values.toList()
      ..sort((a, b) => (a.hour * 60 + a.minute).compareTo(b.hour * 60 + b.minute));
  }
}

/// Programa notificaciones diarias con `flutter_local_notifications`.
class ReminderService {
  ReminderService._();

  static final ReminderService instance = ReminderService._();

  static const int _firstNotificationId = 1000;
  static const int _maxReminders = 10;

  final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  final ReminderStore store = ReminderStore();
  bool _initialized = false;

  Future<void> _init() async {
    if (_initialized) return;
    tzdata.initializeTimeZones();
    await _plugin.initialize(
      const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/launcher_icon'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
    );
    _initialized = true;
  }

  /// Pide permiso para mostrar notificaciones. Devuelve si fue concedido.
  Future<bool> requestPermission() async {
    await _init();
    if (defaultTargetPlatform == TargetPlatform.android) {
      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      return await android?.requestNotificationsPermission() ?? true;
    }
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      final ios = _plugin
          .resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();
      return await ios?.requestPermissions(alert: true, badge: true, sound: true) ?? false;
    }
    return true;
  }

  /// Guarda las horas y reprograma todas las notificaciones.
  Future<void> saveAndSchedule(List<TimeOfDay> times) async {
    await store.save(times);
    await rescheduleSaved();
  }

  /// Vuelve a programar las horas guardadas (se llama al abrir la app).
  Future<void> rescheduleSaved() async {
    if (!_isSupportedPlatform) return;
    await _init();
    final List<TimeOfDay> times = await store.load();

    for (int i = 0; i < _maxReminders; i++) {
      await _plugin.cancel(_firstNotificationId + i);
    }

    for (int i = 0; i < times.length && i < _maxReminders; i++) {
      await _plugin.zonedSchedule(
        _firstNotificationId + i,
        'Hora de tomarse la tensión',
        'Registra tu medición de las ${ReminderStore.formatTime(times[i])} en TomaTension.',
        nextInstanceOf(times[i], DateTime.now()),
        const NotificationDetails(
          android: AndroidNotificationDetails(
            'recordatorios_tension',
            'Recordatorios de tensión',
            channelDescription: 'Avisos diarios para registrar la tensión arterial',
            importance: Importance.high,
            priority: Priority.high,
          ),
          iOS: DarwinNotificationDetails(),
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        matchDateTimeComponents: DateTimeComponents.time,
      );
    }
  }

  bool get _isSupportedPlatform =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  /// Próxima vez que el reloj marque [time], expresada en UTC.
  ///
  /// Se usa UTC para no depender de un paquete que detecte la zona horaria
  /// del teléfono; la repetición diaria queda a la misma hora UTC, lo que es
  /// exacto en zonas sin horario de verano (como Colombia).
  @visibleForTesting
  static tz.TZDateTime nextInstanceOf(TimeOfDay time, DateTime now) {
    DateTime local = DateTime(now.year, now.month, now.day, time.hour, time.minute);
    if (!local.isAfter(now)) {
      local = local.add(const Duration(days: 1));
    }
    return tz.TZDateTime.from(local, tz.UTC);
  }
}
