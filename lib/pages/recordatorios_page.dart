import 'package:flutter/material.dart';

import '../services/reminder_service.dart';
import '../theme/app_theme.dart';

class RecordatoriosPage extends StatefulWidget {
  const RecordatoriosPage({super.key});

  @override
  State<RecordatoriosPage> createState() => _RecordatoriosPageState();
}

class _RecordatoriosPageState extends State<RecordatoriosPage> {
  final ReminderService _reminders = ReminderService.instance;
  List<TimeOfDay> _times = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final times = await _reminders.store.load();
    if (!mounted) return;
    setState(() {
      _times = times;
      _loading = false;
    });
  }

  Future<void> _save(List<TimeOfDay> times) async {
    try {
      await _reminders.saveAndSchedule(times);
      if (!mounted) return;
      setState(() => _times = ReminderStore.sortTimes(times));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se pudo programar el recordatorio: $e')),
      );
    }
  }

  Future<void> _addReminder() async {
    final TimeOfDay? picked = await showTimePicker(
      context: context,
      initialTime: const TimeOfDay(hour: 8, minute: 0),
      helpText: 'Hora del recordatorio',
    );
    if (picked == null || !mounted) return;

    final bool granted = await _reminders.requestPermission();
    if (!mounted) return;
    if (!granted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Activa las notificaciones de TomaTension en los ajustes del teléfono.'),
        ),
      );
      return;
    }
    await _save([..._times, picked]);
  }

  Future<void> _removeReminder(TimeOfDay time) async {
    await _save(_times.where((t) => t != time).toList());
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Recordatorios')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _addReminder,
        icon: const Icon(Icons.add_alarm),
        label: const Text('Agregar'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
              children: [
                Text(
                  'Recibirás un aviso todos los días a estas horas para registrar tu tensión.',
                  style: TextStyle(color: context.mutedTextColor),
                ),
                const SizedBox(height: 16),
                if (_times.isEmpty)
                  const Padding(
                    padding: EdgeInsets.only(top: 48),
                    child: Center(child: Text('No hay recordatorios configurados')),
                  ),
                for (final time in _times)
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.alarm),
                      title: Text(
                        time.format(context),
                        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                      ),
                      subtitle: const Text('Todos los días'),
                      trailing: IconButton(
                        icon: const Icon(Icons.delete_outline),
                        tooltip: 'Quitar recordatorio',
                        onPressed: () => _removeReminder(time),
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}
