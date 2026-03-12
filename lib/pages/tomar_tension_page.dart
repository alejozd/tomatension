import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:progress_state_button/progress_button.dart';

import '../models/tension_data.dart';
import '../services/database_service.dart';
import '../main.dart';

class TomarTensionPage extends StatefulWidget {
  const TomarTensionPage({super.key});

  @override
  State<TomarTensionPage> createState() => _TomarTensionPageState();
}

class _TomarTensionPageState extends State<TomarTensionPage> {
  final _sistoleController = TextEditingController();
  final _diastoleController = TextEditingController();
  final _ritmoCardiacoController = TextEditingController();
  final DatabaseService _databaseService = DatabaseService();

  DateTime _selectedDateTime = DateTime.now();
  ButtonState _buttonState = ButtonState.idle;
  bool _isFormValid = false;
  TensionData? _previewData;

  @override
  void initState() {
    super.initState();
    _sistoleController.addListener(_updatePreview);
    _diastoleController.addListener(_updatePreview);
    _ritmoCardiacoController.addListener(_updatePreview);
  }

  @override
  void dispose() {
    _sistoleController.dispose();
    _diastoleController.dispose();
    _ritmoCardiacoController.dispose();
    super.dispose();
  }

  void _updatePreview() {
    final int? sistole = int.tryParse(_sistoleController.text.trim());
    final int? diastole = int.tryParse(_diastoleController.text.trim());
    final int? ritmo = int.tryParse(_ritmoCardiacoController.text.trim());

    setState(() {
      if (sistole != null && diastole != null && ritmo != null) {
        _previewData = TensionData(
          sistole: sistole,
          diastole: diastole,
          ritmoCardiaco: ritmo,
          fechaHora: _selectedDateTime,
        );
        _isFormValid = sistole >= 60 && sistole <= 260 &&
                       diastole >= 40 && diastole <= 180 &&
                       ritmo >= 30 && ritmo <= 220;
      } else {
        _previewData = null;
        _isFormValid = false;
      }
    });
  }

  Future<void> _saveData() async {
    if (!_isFormValid || _previewData == null) return;

    setState(() => _buttonState = ButtonState.loading);

    try {
      await _databaseService.insertTensionData(_previewData!);
      unawaited(_databaseService.syncTensionDataWithRetry(_previewData!));

      setState(() => _buttonState = ButtonState.success);

      Future.delayed(const Duration(seconds: 1), () {
        if (mounted) {
          Navigator.pop(context);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Lectura guardada exitosamente')),
          );
        }
      });
    } catch (e) {
      setState(() => _buttonState = ButtonState.fail);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Nueva Medición')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            _buildStatusPreview(),
            const SizedBox(height: 24),
            _buildInputFields(),
            const SizedBox(height: 24),
            _buildDateTimeSelectors(),
            const SizedBox(height: 32),
            ProgressButton(
              stateWidgets: {
                ButtonState.idle: const Text('GUARDAR LECTURA', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                ButtonState.loading: const CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                ButtonState.success: const Icon(Icons.check, color: Colors.white),
                ButtonState.fail: const Text('ERROR', style: TextStyle(color: Colors.white)),
              },
              stateColors: {
                ButtonState.idle: Colors.indigo,
                ButtonState.loading: Colors.indigo.shade300,
                ButtonState.success: Colors.green,
                ButtonState.fail: Colors.red,
              },
              onPressed: _isFormValid ? _saveData : null,
              state: _buttonState,
              minWidth: double.infinity,
              maxWidth: double.infinity,
              height: 56,
              radius: 16,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusPreview() {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: _previewData?.statusColor.withOpacity(0.1) ?? Colors.grey.shade100,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _previewData?.statusColor.withOpacity(0.5) ?? Colors.grey.shade300, width: 2),
      ),
      child: Row(
        children: [
          Icon(
            _previewData == null ? Icons.info_outline : Icons.favorite,
            color: _previewData?.statusColor ?? Colors.grey,
            size: 40,
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _previewData == null ? 'Ingresa los valores' : _previewData!.statusName,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: _previewData?.statusColor ?? Colors.grey.shade700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _previewData == null
                    ? 'Completa el formulario para ver el análisis'
                    : 'Basado en las guías de la AHA',
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInputFields() {
    return Column(
      children: [
        TextField(
          controller: _sistoleController,
          decoration: const InputDecoration(
            labelText: 'Presión Sistólica (Máxima)',
            suffixText: 'mmHg',
            prefixIcon: Icon(Icons.arrow_upward, color: AppColors.sistole),
          ),
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _diastoleController,
          decoration: const InputDecoration(
            labelText: 'Presión Diastólica (Mínima)',
            suffixText: 'mmHg',
            prefixIcon: Icon(Icons.arrow_downward, color: AppColors.diastole),
          ),
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _ritmoCardiacoController,
          decoration: const InputDecoration(
            labelText: 'Pulso (Ritmo Cardíaco)',
            suffixText: 'ppm',
            prefixIcon: Icon(Icons.favorite, color: AppColors.ritmo),
          ),
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        ),
      ],
    );
  }

  Widget _buildDateTimeSelectors() {
    return Row(
      children: [
        Expanded(
          child: OutlinedButton.icon(
            onPressed: () async {
              final date = await showDatePicker(context: context, initialDate: _selectedDateTime, firstDate: DateTime(2000), lastDate: DateTime.now());
              if (date != null) setState(() => _selectedDateTime = DateTime(date.year, date.month, date.day, _selectedDateTime.hour, _selectedDateTime.minute));
            },
            icon: const Icon(Icons.calendar_today),
            label: Text(DateFormat('dd/MM/yy').format(_selectedDateTime)),
            style: OutlinedButton.styleFrom(padding: const EdgeInsets.all(16), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: OutlinedButton.icon(
            onPressed: () async {
              final time = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(_selectedDateTime));
              if (time != null) setState(() => _selectedDateTime = DateTime(_selectedDateTime.year, _selectedDateTime.month, _selectedDateTime.day, time.hour, time.minute));
            },
            icon: const Icon(Icons.access_time),
            label: Text(DateFormat('HH:mm').format(_selectedDateTime)),
            style: OutlinedButton.styleFrom(padding: const EdgeInsets.all(16), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
          ),
        ),
      ],
    );
  }
}
