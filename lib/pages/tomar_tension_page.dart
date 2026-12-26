import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:progress_state_button/progress_button.dart';

import '../models/paciente.dart';
import '../models/tension_data.dart';
import '../services/database_service.dart';
import '../services/ocr_service.dart';
import '../services/paciente_preference_service.dart';
import '../services/sync_service.dart';
import '../theme/app_theme.dart';
import '../utils/reading_validation.dart';
import '../widgets/paciente_banner.dart';
import 'seleccionar_paciente_page.dart';

class TomarTensionPage extends StatefulWidget {
  const TomarTensionPage({
    super.key,
    this.editingData,
    @visibleForTesting this.databaseService,
    @visibleForTesting this.ocrService,
    @visibleForTesting this.syncService,
  });

  final TensionData? editingData;
  final DatabaseService? databaseService;
  final OcrService? ocrService;
  final SyncService? syncService;

  @override
  State<TomarTensionPage> createState() => _TomarTensionPageState();
}

class _TomarTensionPageState extends State<TomarTensionPage> {
  final _sistoleController = TextEditingController();
  final _diastoleController = TextEditingController();
  final _ritmoCardiacoController = TextEditingController();
  late final DatabaseService _databaseService = widget.databaseService ?? DatabaseService();
  late final OcrService _ocrService = widget.ocrService ?? OcrService();
  late final SyncService _syncService = widget.syncService ?? SyncService.instance;
  final PacientePreferenceService _pacientePreferenceService =
      PacientePreferenceService();

  DateTime _selectedDateTime = DateTime.now();
  ButtonState _buttonState = ButtonState.idle;
  /// Evita que un doble toque guarde la lectura dos veces.
  bool _isSaving = false;

  /// Los errores de cada campo se muestran desde el primer intento de
  /// guardar, para no marcar en rojo mientras se está escribiendo.
  bool _showErrors = false;
  ReadingValidation _validation =
      ReadingValidation.of(sistole: null, diastole: null, ritmo: null);
  Paciente? _paciente;
  bool _isScanning = false;
  TensionData? _previewData;

  bool get _isEditing => widget.editingData != null;

  @override
  void initState() {
    super.initState();
    _sistoleController.addListener(_updatePreview);
    _diastoleController.addListener(_updatePreview);
    _ritmoCardiacoController.addListener(_updatePreview);

    final TensionData? editing = widget.editingData;
    if (editing != null) {
      _selectedDateTime = editing.fechaHora;
      _sistoleController.text = editing.sistole.toString();
      _diastoleController.text = editing.diastole.toString();
      _ritmoCardiacoController.text = editing.ritmoCardiaco.toString();
    }
    unawaited(_loadPaciente());
  }

  /// En una edición, el paciente es el de la lectura; si no, el activo.
  Future<Paciente> _loadPaciente() async {
    Paciente? paciente;
    for (final p in pacientesDisponibles) {
      if (p.id == widget.editingData?.pacienteId) paciente = p;
    }
    paciente ??= await _pacientePreferenceService.getPacienteActivoOrDefault();
    if (mounted) setState(() => _paciente = paciente);
    return paciente;
  }

  Future<void> _cambiarPaciente() async {
    final Paciente? elegido = await Navigator.push<Paciente>(
      context,
      MaterialPageRoute(
        builder: (context) => const SeleccionarPacientePage(esCambioDePaciente: true),
      ),
    );
    if (elegido != null && mounted) setState(() => _paciente = elegido);
  }

  @override
  void dispose() {
    _sistoleController.dispose();
    _diastoleController.dispose();
    _ritmoCardiacoController.dispose();
    _ocrService.dispose();
    super.dispose();
  }

  Future<void> _scanFromCamera() async {
    setState(() => _isScanning = true);

    try {
      final reading = await _ocrService.captureAndRecognize();
      if (!mounted) return;

      if (reading == null) {
        // El usuario cerró la cámara sin tomar foto.
        return;
      }

      // Se reemplazan los tres campos, también con vacío: conservar los de un
      // escaneo anterior mezclaría dos mediciones distintas.
      if (!reading.isEmpty) {
        _sistoleController.text = reading.sistole?.toString() ?? '';
        _diastoleController.text = reading.diastole?.toString() ?? '';
        _ritmoCardiacoController.text = reading.ritmoCardiaco?.toString() ?? '';
      }

      final String faltantes = [
        if (reading.sistole == null) 'sistólica',
        if (reading.diastole == null) 'diastólica',
        if (reading.ritmoCardiaco == null) 'pulso',
      ].join(' y ');

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            reading.isComplete
                ? 'Datos detectados. Revísalos antes de guardar.'
                : reading.isEmpty
                    ? 'No se pudo leer la pantalla. Ingresa los valores manualmente.'
                    : 'No se pudo leer: $faltantes. Escríbelo a mano y revisa el resto.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se pudo leer la foto: $e')),
      );
    } finally {
      if (mounted) setState(() => _isScanning = false);
    }
  }

  void _updatePreview() {
    final int? sistole = int.tryParse(_sistoleController.text.trim());
    final int? diastole = int.tryParse(_diastoleController.text.trim());
    final int? ritmo = int.tryParse(_ritmoCardiacoController.text.trim());

    setState(() {
      _validation = ReadingValidation.of(sistole: sistole, diastole: diastole, ritmo: ritmo);
      if (sistole != null && diastole != null && ritmo != null) {
        _previewData = TensionData(
          id: widget.editingData?.id,
          pacienteId: widget.editingData?.pacienteId,
          clientUuid: widget.editingData?.clientUuid,
          sistole: sistole,
          diastole: diastole,
          ritmoCardiaco: ritmo,
          fechaHora: _selectedDateTime,
        );
      } else {
        _previewData = null;
      }
    });
  }

  Future<void> _saveData() async {
    if (_isSaving) return;
    if (!_validation.isValid || _previewData == null) {
      setState(() => _showErrors = true);
      return;
    }

    _isSaving = true;
    if (_validation.needsConfirmation) {
      final bool confirmed = await _confirmUnusualValues(_previewData!);
      if (!mounted) return;
      if (!confirmed) {
        _isSaving = false;
        return;
      }
    }

    setState(() => _buttonState = ButtonState.loading);

    // La fecha se toma al guardar: si el usuario la cambió después de
    // escribir los valores, _previewData todavía tiene la anterior.
    final TensionData lectura = _previewData!.copyWith(fechaHora: _selectedDateTime);

    try {
      final TensionData? editing = widget.editingData;
      if (editing != null) {
        await _databaseService.updateTensionData(lectura);
        unawaited(_syncService.enqueueUpsert(
          lectura,
          fechaAnterior: editing.fechaHora,
        ));
      } else {
        // El mismo que se muestra en pantalla.
        final Paciente paciente = _paciente ?? await _loadPaciente();
        final TensionData guardada = await _databaseService.insertTensionData(
          lectura.copyWith(pacienteId: paciente.id),
        );
        unawaited(_syncService.enqueueUpsert(guardada));
      }

      if (!mounted) return;
      setState(() => _buttonState = ButtonState.success);

      if (lectura.isCrisis) {
        await _showCrisisWarning();
        if (!mounted) return;
      } else {
        await Future<void>.delayed(const Duration(seconds: 1));
        if (!mounted) return;
      }

      // Si ya se volvió atrás a mano, otro pop cerraría la pantalla de abajo.
      if (ModalRoute.of(context)?.isCurrent == false) return;

      final messenger = ScaffoldMessenger.of(context);
      Navigator.pop(context, true);
      messenger.showSnackBar(
        SnackBar(
          content: Text(_isEditing ? 'Lectura actualizada' : 'Lectura guardada exitosamente'),
        ),
      );
    } catch (e) {
      _isSaving = false;
      if (!mounted) return;
      setState(() => _buttonState = ButtonState.fail);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se pudo guardar la lectura: $e')),
      );
    }
  }

  /// Valores posibles pero muy raros: puede ser un error al escribirlos.
  Future<bool> _confirmUnusualValues(TensionData data) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('¿Los valores son correctos?'),
        content: Text(
          'Son poco habituales. Compáralos con la pantalla del tensiómetro:\n\n'
          'Sistólica: ${data.sistole}\n'
          'Diastólica: ${data.diastole}\n'
          'Pulso: ${data.ritmoCardiaco}',
          style: const TextStyle(fontSize: 18),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('CORREGIR'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('SÍ, GUARDAR'),
          ),
        ],
      ),
    );
    return confirmed ?? false;
  }

  Future<void> _showCrisisWarning() {
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        icon: const Icon(Icons.warning_amber_rounded, color: Color(0xFFB91C1C), size: 48),
        title: const Text('Presión muy alta'),
        content: const Text(
          'Esta lectura está en el rango de crisis hipertensiva (más de 180/120).\n\n'
          'Descansa 5 minutos y vuelve a medirte. Si sigue igual de alta, o si tienes '
          'dolor en el pecho, falta de aire, dolor de cabeza fuerte, visión borrosa, '
          'confusión o debilidad en un lado del cuerpo, busca atención médica de '
          'urgencia de inmediato.',
        ),
        actions: [
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFFB91C1C)),
            onPressed: () => Navigator.pop(context),
            child: const Text('ENTENDIDO'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_isEditing ? 'Editar Medición' : 'Nueva Medición'),
        actions: [
          IconButton(
            icon: _isScanning
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : const Icon(Icons.camera_alt),
            tooltip: 'Escanear tensiómetro',
            onPressed: _isScanning ? null : _scanFromCamera,
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            PacienteBanner(
              nombre: _paciente?.nombre ?? '...',
              onCambiar: _isEditing ? null : _cambiarPaciente,
            ),
            const SizedBox(height: 16),
            _buildStatusPreview(),
            const SizedBox(height: 24),
            _buildInputFields(),
            const SizedBox(height: 24),
            _buildDateTimeSelectors(),
            const SizedBox(height: 32),
            ProgressButton(
              stateWidgets: {
                ButtonState.idle: Text(
                  _isEditing ? 'GUARDAR CAMBIOS' : 'GUARDAR LECTURA',
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                ),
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
              onPressed: _saveData,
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
    final bool hasError = _previewData != null && !_validation.isValid;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: hasError
            ? Colors.red.withValues(alpha: 0.1)
            : _previewData?.statusColor.withValues(alpha: 0.1) ??
                (context.isDarkMode ? AppColors.surfaceDark : Colors.grey.shade100),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: hasError
              ? Colors.red
              : _previewData?.statusColor.withValues(alpha: 0.5) ?? context.borderColor,
          width: 2,
        ),
      ),
      child: Row(
        children: [
          Icon(
            hasError
                ? Icons.error_outline
                : (_previewData == null ? Icons.info_outline : Icons.favorite),
            color: hasError ? Colors.red : _previewData?.statusColor ?? Colors.grey,
            size: 40,
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  hasError
                      ? 'Valores inválidos'
                      : (_previewData == null ? 'Ingresa los valores' : _previewData!.statusName),
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: hasError ? Colors.red : _statusTextColor(context),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  hasError
                      ? _firstErrorText
                      : (_previewData == null
                          ? 'Completa el formulario para ver el análisis'
                          : _previewData!.isCrisis
                              ? 'Vuelve a medirte. Si sigue así, busca atención médica.'
                              : _previewData!.isLow
                                  ? 'Si tienes mareo, debilidad o desmayo, busca atención médica.'
                                  : 'Basado en las guías de la AHA'),
                  style: TextStyle(fontSize: 14, color: context.mutedTextColor),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String get _firstErrorText {
    if (_validation.sistoleError != null) return 'Sistólica: ${_validation.sistoleError}';
    if (_validation.diastoleError != null) return 'Diastólica: ${_validation.diastoleError}';
    return 'Pulso: ${_validation.ritmoError}';
  }

  /// El color de "crisis" (rojo muy oscuro) no se lee sobre fondo oscuro.
  Color _statusTextColor(BuildContext context) {
    final TensionData? preview = _previewData;
    if (preview == null) return context.mutedTextColor;
    if (preview.isCrisis && context.isDarkMode) return Colors.red.shade300;
    return preview.statusColor;
  }

  Widget _buildInputFields() {
    return Column(
      children: [
        TextField(
          controller: _sistoleController,
          decoration: InputDecoration(
            labelText: 'Presión Sistólica (Máxima)',
            errorText: _showErrors ? _validation.sistoleError : null,
            suffixText: 'mmHg',
            prefixIcon: const Icon(Icons.arrow_upward, color: AppColors.sistole),
          ),
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _diastoleController,
          decoration: InputDecoration(
            labelText: 'Presión Diastólica (Mínima)',
            errorText: _showErrors ? _validation.diastoleError : null,
            suffixText: 'mmHg',
            prefixIcon: const Icon(Icons.arrow_downward, color: AppColors.diastole),
          ),
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _ritmoCardiacoController,
          decoration: InputDecoration(
            labelText: 'Pulso (Ritmo Cardíaco)',
            errorText: _showErrors ? _validation.ritmoError : null,
            suffixText: 'ppm',
            prefixIcon: const Icon(Icons.favorite, color: AppColors.ritmo),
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
