import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:progress_state_button/progress_button.dart';

import '../models/paciente.dart';
import '../models/tension_data.dart';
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
    @visibleForTesting this.syncService,
  });

  final TensionData? editingData;
  final SyncService? syncService;

  @override
  State<TomarTensionPage> createState() => _TomarTensionPageState();
}

class _TomarTensionPageState extends State<TomarTensionPage> {
  final _sistoleController = TextEditingController();
  final _diastoleController = TextEditingController();
  final _ritmoCardiacoController = TextEditingController();
  late final SyncService _syncService = widget.syncService ?? SyncService.instance;
  final PacientePreferenceService _pacientePreferenceService =
      PacientePreferenceService();

  /// Fecha elegida a mano. `null` = la del momento de guardar, para que un
  /// formulario abierto hace rato no guarde una hora vieja.
  DateTime? _pickedDateTime;
  ButtonState _buttonState = ButtonState.idle;
  /// Evita que un doble toque guarde la lectura dos veces.
  bool _isSaving = false;

  /// Los errores de cada campo se muestran desde el primer intento de
  /// guardar, para no marcar en rojo mientras se está escribiendo.
  bool _showErrors = false;
  ReadingValidation _validation =
      ReadingValidation.of(sistole: null, diastole: null, ritmo: null);
  Paciente? _paciente;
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
      _pickedDateTime = editing.fechaHora;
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
    super.dispose();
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
          fechaHora: _pickedDateTime ?? DateTime.now(),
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
    final TensionData lectura = _previewData!.copyWith(fechaHora: _pickedDateTime ?? DateTime.now());

    try {
      final TensionData? editing = widget.editingData;
      if (editing != null) {
        await _syncService.saveReading(lectura, fechaAnterior: editing.fechaHora);
      } else {
        // El mismo que se muestra en pantalla.
        final Paciente paciente = _paciente ?? await _loadPaciente();
        await _syncService.saveReading(lectura.copyWith(pacienteId: paciente.id));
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
        _numberField(
          controller: _sistoleController,
          label: 'Presión Sistólica (Máxima)',
          unit: 'mmHg',
          icon: const Icon(Icons.arrow_upward, color: AppColors.sistole),
          error: _validation.sistoleError,
        ),
        const SizedBox(height: 16),
        _numberField(
          controller: _diastoleController,
          label: 'Presión Diastólica (Mínima)',
          unit: 'mmHg',
          icon: const Icon(Icons.arrow_downward, color: AppColors.diastole),
          error: _validation.diastoleError,
        ),
        const SizedBox(height: 16),
        _numberField(
          controller: _ritmoCardiacoController,
          label: 'Pulso (Ritmo Cardíaco)',
          unit: 'ppm',
          icon: const Icon(Icons.favorite, color: AppColors.ritmo),
          error: _validation.ritmoError,
          isLast: true,
        ),
      ],
    );
  }

  Widget _numberField({
    required TextEditingController controller,
    required String label,
    required String unit,
    required Icon icon,
    required String? error,
    bool isLast = false,
  }) {
    int previousLength = controller.text.length;
    return TextField(
      controller: controller,
      style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
      decoration: InputDecoration(
        labelText: label,
        errorText: _showErrors ? error : null,
        errorStyle: const TextStyle(fontSize: 15),
        suffixText: unit,
        prefixIcon: icon,
      ),
      keyboardType: TextInputType.number,
      textInputAction: isLast ? TextInputAction.done : TextInputAction.next,
      inputFormatters: [
        FilteringTextInputFormatter.digitsOnly,
        LengthLimitingTextInputFormatter(3),
      ],
      onChanged: (text) {
        // Pasa solo al siguiente campo (o cierra el teclado en el último),
        // pero no al borrar.
        final bool isTyping = text.length > previousLength;
        previousLength = text.length;
        if (!isTyping || !isCompleteNumber(text)) return;
        if (isLast) {
          FocusScope.of(context).unfocus();
        } else {
          FocusScope.of(context).nextFocus();
        }
      },
    );
  }

  Future<void> _pickDate() async {
    final DateTime now = DateTime.now();
    final DateTime base = _pickedDateTime ?? now;
    final DateTime? date = await showDatePicker(
      context: context,
      initialDate: base.isAfter(now) ? now : base,
      firstDate: DateTime(2000),
      lastDate: now,
    );
    if (date == null || !mounted) return;
    _setPickedDateTime(DateTime(date.year, date.month, date.day, base.hour, base.minute));
  }

  Future<void> _pickTime() async {
    final DateTime base = _pickedDateTime ?? DateTime.now();
    final TimeOfDay? time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(base),
    );
    if (time == null || !mounted) return;
    _setPickedDateTime(DateTime(base.year, base.month, base.day, time.hour, time.minute));
  }

  void _setPickedDateTime(DateTime picked) {
    if (picked.isAfter(DateTime.now())) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('La fecha y la hora no pueden ser futuras.')),
      );
      return;
    }
    setState(() => _pickedDateTime = picked);
  }

  Widget _buildDateTimeSelectors() {
    final DateTime? picked = _pickedDateTime;
    return Row(
      children: [
        Expanded(
          child: _dateTimeButton(
            icon: Icons.calendar_today,
            label: picked == null ? 'Hoy' : DateFormat('dd/MM/yy').format(picked),
            onPressed: _pickDate,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _dateTimeButton(
            icon: Icons.access_time,
            label: picked == null ? 'Ahora' : DateFormat('HH:mm').format(picked),
            onPressed: _pickTime,
          ),
        ),
      ],
    );
  }

  Widget _dateTimeButton({
    required IconData icon,
    required String label,
    required VoidCallback onPressed,
  }) {
    return OutlinedButton.icon(
      onPressed: onPressed,
      icon: Icon(icon),
      label: Text(label, style: const TextStyle(fontSize: 16)),
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.all(16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }
}
