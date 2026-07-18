import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:progress_state_button/progress_button.dart';

import '../models/tension_data.dart';
import '../services/database_service.dart';
import '../main.dart';
import 'tomar_tension_page.dart';

class VerDatosPage extends StatefulWidget {
  const VerDatosPage({super.key});

  @override
  State<VerDatosPage> createState() => _VerDatosPageState();
}

class _VerDatosPageState extends State<VerDatosPage> {
  final DatabaseService _databaseService = DatabaseService();
  late Future<List<TensionData>> _tensionDataList;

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
      setState(() {
        _endDate = picked;
      });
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
    setState(() {
      _filterButtonState = ButtonState.loading;
      _tensionDataList = _databaseService.getTensionDataByDateRange(_startDate, _endDate);
    });

    try {
      await _tensionDataList;
      if (mounted) {
        setState(() {
          _filterButtonState = ButtonState.success;
        });
        Future.delayed(const Duration(seconds: 1), () {
          if (mounted) setState(() => _filterButtonState = ButtonState.idle);
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _filterButtonState = ButtonState.fail;
        });
      }
    }
  }

  Future<bool> _confirmDelete() async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Eliminar lectura'),
        content: const Text('¿Seguro que deseas eliminar este registro? Esta acción no se puede deshacer.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('CANCELAR')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('ELIMINAR'),
          ),
        ],
      ),
    );
    return confirmed ?? false;
  }

  Future<void> _deleteReading(TensionData data) async {
    if (data.id != null) {
      await _databaseService.deleteTensionData(data.id!);
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Registro eliminado')),
      );
    }
    _filterData();
  }

  Future<void> _editReading(TensionData data) async {
    final bool? updated = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (context) => TomarTensionPage(editingData: data)),
    );
    if (updated == true) {
      _filterData();
    }
  }

  Widget _buildReadingCard(TensionData data) {
    return Dismissible(
      key: ValueKey(data.id),
      direction: DismissDirection.endToStart,
      confirmDismiss: (_) => _confirmDelete(),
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
                Container(
                  width: 8,
                  color: data.statusColor,
                ),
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
                              style: TextStyle(color: Colors.grey.shade600, fontSize: 12, fontWeight: FontWeight.w500),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: data.statusColor.withOpacity(0.1),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                data.statusName,
                                style: TextStyle(color: data.statusColor, fontSize: 10, fontWeight: FontWeight.bold),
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
        Text(label, style: const TextStyle(fontSize: 10, color: Colors.grey, fontWeight: FontWeight.bold)),
        const SizedBox(height: 4),
        Text(value, style: TextStyle(fontSize: 22, color: color, fontWeight: FontWeight.bold)),
      ],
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
            color: Colors.indigo.shade50,
            child: Column(
              children: [
                Row(
                  children: [
                    _dateBox('Desde', _startDate, () => _selectStartDate(context)),
                    const SizedBox(width: 8),
                    _dateBox('Hasta', _endDate, () => _selectEndDate(context)),
                    const SizedBox(width: 8),
                    ProgressButton(
                      stateWidgets: {
                        ButtonState.idle: const Icon(Icons.search, color: Colors.white),
                        ButtonState.loading: const CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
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
                  children: [7, 30, 90].map((days) => Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: ActionChip(
                      label: Text('$days días'),
                      onPressed: () => _applyQuickRange(days),
                      backgroundColor: Colors.white,
                    ),
                  )).toList(),
                ),
              ],
            ),
          ),
          Expanded(
            child: FutureBuilder<List<TensionData>>(
              future: _tensionDataList,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
                if (snapshot.hasError) return const Center(child: Text('Error al cargar datos'));
                final items = snapshot.data?.reversed.toList() ?? [];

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
              },
            ),
          ),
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
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.indigo.shade100),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: const TextStyle(fontSize: 10, color: Colors.grey)),
              const SizedBox(height: 4),
              Text(DateFormat('dd/MM/yyyy').format(date), style: const TextStyle(fontWeight: FontWeight.bold)),
            ],
          ),
        ),
      ),
    );
  }
}
