import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:progress_state_button/progress_button.dart';

import '../models/tension_data.dart';
import '../services/database_service.dart';
import '../services/paciente_preference_service.dart';
import '../services/sync_service.dart';
import '../theme/app_theme.dart';
import '../widgets/paciente_banner.dart';
import 'tomar_tension_page.dart';

class VerDatosPage extends StatefulWidget {
  const VerDatosPage({super.key});

  @override
  State<VerDatosPage> createState() => _VerDatosPageState();
}

class _VerDatosPageState extends State<VerDatosPage> {
  final DatabaseService _databaseService = DatabaseService();
  final PacientePreferenceService _pacientePreferenceService = PacientePreferenceService();

  /// Lecturas del rango, de la más reciente a la más antigua. `null` mientras
  /// se cargan por primera vez.
  List<TensionData>? _items;
  bool _hasError = false;

  DateTime _startDate = DateTime.now().subtract(const Duration(days: 30));
  DateTime _endDate = DateTime.now();
  ButtonState _filterButtonState = ButtonState.idle;

  @override
  void initState() {
    super.initState();
    _filterData();
  }

  Future<void> _selectStartDate(BuildContext context) async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _startDate,
      firstDate: DateTime(2000),
      lastDate: DateTime.now(),
    );

    if (picked != null) {
      setState(() {
        _startDate = picked;
        if (_startDate.isAfter(_endDate)) {
          _endDate = _startDate;
        }
      });
    }
  }

  Future<void> _selectEndDate(BuildContext context) async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _endDate,
      firstDate: _startDate,
      lastDate: DateTime.now(),
    );

    if (picked != null) {
      setState(() => _endDate = picked);
    }
  }

  void _applyQuickRange(int days) {
    setState(() {
      _endDate = DateTime.now();
      _startDate = _endDate.subtract(Duration(days: days));
    });
    _filterData();
  }

  Future<void> _filterData() async {
    setState(() => _filterButtonState = ButtonState.loading);

    try {
      final paciente = await _pacientePreferenceService.getPacienteActivoOrDefault();
      final data = await _databaseService.getTensionDataByDateRange(
        _startDate,
        _endDate,
        pacienteId: paciente.id,
      );
      if (!mounted) return;
      setState(() {
        _items = data.reversed.toList();
        _hasError = false;
        _filterButtonState = ButtonState.success;
      });
      Future.delayed(const Duration(seconds: 1), () {
        if (mounted) setState(() => _filterButtonState = ButtonState.idle);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _hasError = true;
        _filterButtonState = ButtonState.fail;
      });
    }
  }

  /// Borra al instante y ofrece "Deshacer" (en vez de un diálogo de
  /// confirmación que interrumpe cada vez).
  Future<void> _deleteReading(TensionData data) async {
    setState(() => _items?.removeWhere((item) => item.id == data.id));

    final messenger = ScaffoldMessenger.of(context);
    try {
      if (data.id != null) {
        await _databaseService.deleteTensionData(data.id!);
      }
      if (data.clientUuid != null && data.pacienteId != null) {
        unawaited(SyncService.instance.enqueueDelete(data));
      }
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('No se pudo eliminar: $e')));
      unawaited(_filterData());
      return;
    }

    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: const Text('Registro eliminado'),
        duration: const Duration(seconds: 5),
        action: SnackBarAction(label: 'DESHACER', onPressed: () => _undoDelete(data)),
      ),
    );
  }

  Future<void> _undoDelete(TensionData data) async {
    try {
      // Se reinserta con el mismo id y uuid; la cola reemplaza el borrado
      // pendiente por un alta, o la vuelve a crear en el servidor.
      final TensionData restored = await _databaseService.insertTensionData(data);
      unawaited(SyncService.instance.enqueueUpsert(restored));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('No se pudo restaurar la lectura: $e')),
        );
      }
    } finally {
      unawaited(_filterData());
    }
  }

  Future<void> _editReading(TensionData data) async {
    final bool? updated = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (context) => TomarTensionPage(editingData: data)),
    );
    if (updated == true) {
      unawaited(_filterData());
    }
  }

  Widget _buildReadingCard(TensionData data) {
    return Dismissible(
      key: ValueKey(data.clientUuid ?? data.id),
      direction: DismissDirection.endToStart,
      onDismissed: (_) => _deleteReading(data),
      background: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.symmetric(horizontal: 24),
        alignment: Alignment.centerRight,
        decoration: BoxDecoration(
          color: Colors.red.shade400,
          borderRadius: BorderRadius.circular(12),
        ),
        child: const Icon(Icons.delete, color: Colors.white),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _editReading(data),
        child: Card(
          margin: const EdgeInsets.only(bottom: 12),
          clipBehavior: Clip.antiAlias,
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(width: 8, color: data.statusColor),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              DateFormat('dd MMM yyyy · HH:mm').format(data.fechaHora),
                              style: TextStyle(
                                color: context.mutedTextColor,
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: data.statusColor.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                data.statusName,
                                style: TextStyle(
                                  color: data.isCrisis && context.isDarkMode
                                      ? Colors.red.shade300
                                      : data.statusColor,
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceAround,
                          children: [
                            _valueItem('SÍSTOLE', data.sistole.toString(), AppColors.sistole),
                            _valueItem('DIÁSTOLE', data.diastole.toString(), AppColors.diastole),
                            _valueItem('PULSO', data.ritmoCardiaco.toString(), AppColors.ritmo),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _valueItem(String label, String value, Color color) {
    return Column(
      children: [
        Text(
          label,
          style: TextStyle(fontSize: 10, color: context.mutedTextColor, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 4),
        Text(value, style: TextStyle(fontSize: 22, color: color, fontWeight: FontWeight.bold)),
      ],
    );
  }

  Widget _buildList() {
    final List<TensionData>? items = _items;
    if (items == null) {
      return _hasError
          ? const Center(child: Text('Error al cargar datos'))
          : const Center(child: CircularProgressIndicator());
    }

    if (items.isEmpty) {
      return RefreshIndicator(
        onRefresh: _filterData,
        child: ListView(
          children: const [
            SizedBox(height: 120),
            Center(child: Text('No hay registros en este periodo')),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _filterData,
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: items.length,
        itemBuilder: (context, index) => _buildReadingCard(items[index]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Historial de Lecturas')),
      body: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            color: context.isDarkMode ? AppColors.surfaceDark : Colors.indigo.shade50,
            child: Column(
              children: [
                const PacienteActivoBanner(),
                const SizedBox(height: 12),
                Row(
                  children: [
                    _dateBox('Desde', _startDate, () => _selectStartDate(context)),
                    const SizedBox(width: 8),
                    _dateBox('Hasta', _endDate, () => _selectEndDate(context)),
                    const SizedBox(width: 8),
                    ProgressButton(
                      stateWidgets: {
                        ButtonState.idle: const Icon(Icons.search, color: Colors.white),
                        ButtonState.loading:
                            const CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                        ButtonState.success: const Icon(Icons.check, color: Colors.white),
                        ButtonState.fail: const Icon(Icons.close, color: Colors.white),
                      },
                      stateColors: {
                        ButtonState.idle: Colors.indigo,
                        ButtonState.loading: Colors.indigo.shade300,
                        ButtonState.success: Colors.green,
                        ButtonState.fail: Colors.red,
                      },
                      onPressed: _filterData,
                      state: _filterButtonState,
                      minWidth: 50,
                      maxWidth: 50,
                      height: 50,
                      radius: 12,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [7, 30, 90]
                      .map((days) => Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: ActionChip(
                              label: Text('$days días'),
                              onPressed: () => _applyQuickRange(days),
                              backgroundColor: context.surfaceColor,
                            ),
                          ))
                      .toList(),
                ),
              ],
            ),
          ),
          Expanded(child: _buildList()),
        ],
      ),
    );
  }

  Widget _dateBox(String label, DateTime date, VoidCallback onTap) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: context.surfaceColor,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: context.isDarkMode ? AppColors.borderDark : Colors.indigo.shade100,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: TextStyle(fontSize: 10, color: context.mutedTextColor)),
              const SizedBox(height: 4),
              Text(
                DateFormat('dd/MM/yyyy').format(date),
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
