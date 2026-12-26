import 'dart:math';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/tension_data.dart';
import '../services/database_service.dart';
import '../services/paciente_preference_service.dart';
import '../theme/app_theme.dart';
import '../widgets/paciente_banner.dart';

/// Resumen de una métrica en el rango elegido.
class MetricSummary {
  const MetricSummary({required this.average, required this.minimum, required this.maximum});

  final int average;
  final int minimum;
  final int maximum;

  static MetricSummary? of(List<TensionData> data, int Function(TensionData) selector) {
    if (data.isEmpty) return null;
    final values = data.map(selector).toList();
    final int total = values.fold(0, (a, b) => a + b);
    return MetricSummary(
      average: (total / values.length).round(),
      minimum: values.reduce(min),
      maximum: values.reduce(max),
    );
  }
}

class VerGraficoPage extends StatefulWidget {
  const VerGraficoPage({super.key});

  @override
  State<VerGraficoPage> createState() => _VerGraficoPageState();
}

class _VerGraficoPageState extends State<VerGraficoPage> {
  final DatabaseService _dbService = DatabaseService();
  final PacientePreferenceService _pacientePreferenceService = PacientePreferenceService();

  List<TensionData> _tensionData = [];
  DateTime _selectedStartDate = DateTime.now().subtract(const Duration(days: 30));
  DateTime _selectedEndDate = DateTime.now();

  bool _isLoading = false;
  String? _errorMessage;
  int _selectedQuickRange = 30;

  bool _showSistole = true;
  bool _showDiastole = true;
  bool _showRitmo = true;

  @override
  void initState() {
    super.initState();
    _fetchData();
  }

  Future<void> _fetchData() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final paciente = await _pacientePreferenceService.getPacienteActivoOrDefault();
      final data = await _dbService.getTensionDataByDateRange(
        _selectedStartDate,
        _selectedEndDate,
        pacienteId: paciente.id,
      );
      if (!mounted) return;
      setState(() => _tensionData = data);
    } catch (e) {
      if (!mounted) return;
      setState(() => _errorMessage = 'Error al cargar los datos.');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _applyQuickRange(int days) {
    setState(() {
      _selectedQuickRange = days;
      _selectedEndDate = DateTime.now();
      _selectedStartDate = _selectedEndDate.subtract(Duration(days: days));
    });
    _fetchData();
  }

  // --- Eje X en tiempo real: horas desde la primera lectura. ---------------

  DateTime get _firstDate => _tensionData.first.fechaHora;

  double _xOf(TensionData item) =>
      item.fechaHora.difference(_firstDate).inMinutes / 60.0;

  double get _spanHours => _tensionData.isEmpty ? 0 : _xOf(_tensionData.last);

  /// Separación entre etiquetas del eje X, en días enteros, para que no se
  /// amontonen (unas 6 etiquetas por pantalla).
  double get _labelIntervalHours {
    final int days = max(1, (_spanHours / 24 / 6).ceil());
    return days * 24.0;
  }

  double _calculateChartWidth() {
    final double baseWidth = MediaQuery.of(context).size.width - 64;
    final double spanDays = _spanHours / 24;
    return max(baseWidth, spanDays * 24);
  }

  Widget _buildFilterToggle(String label, Color color, bool value, ValueChanged<bool> onChanged) {
    return FilterChip(
      label: Text(
        label,
        style: TextStyle(color: value ? Colors.white : color, fontWeight: FontWeight.bold),
      ),
      selected: value,
      onSelected: onChanged,
      selectedColor: color,
      checkmarkColor: Colors.white,
      backgroundColor: color.withValues(alpha: 0.1),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      side: BorderSide(color: color),
    );
  }

  LineChartBarData _lineData(List<FlSpot> spots, Color color, bool show) {
    return LineChartBarData(
      spots: show ? spots : [],
      isCurved: true,
      curveSmoothness: 0.2,
      preventCurveOverShooting: true,
      color: color,
      barWidth: 3,
      isStrokeCapRound: true,
      dotData: FlDotData(
        show: true,
        getDotPainter: (spot, percent, barData, index) => FlDotCirclePainter(
          radius: 4,
          color: context.surfaceColor,
          strokeWidth: 2,
          strokeColor: color,
        ),
      ),
      belowBarData: BarAreaData(
        show: show,
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [color.withValues(alpha: 0.25), color.withValues(alpha: 0.01)],
        ),
      ),
    );
  }

  LineChartData _buildChartData() {
    final sistoleSpots = <FlSpot>[];
    final diastoleSpots = <FlSpot>[];
    final ritmoSpots = <FlSpot>[];

    for (final item in _tensionData) {
      final double x = _xOf(item);
      sistoleSpots.add(FlSpot(x, item.sistole.toDouble()));
      diastoleSpots.add(FlSpot(x, item.diastole.toDouble()));
      ritmoSpots.add(FlSpot(x, item.ritmoCardiaco.toDouble()));
    }

    final allValues = _tensionData
        .expand((item) => [item.sistole, item.diastole, item.ritmoCardiaco])
        .toList();
    final double minY = (allValues.reduce(min) - 10).clamp(0, 260).toDouble();
    final double maxY = (allValues.reduce(max) + 10).clamp(minY + 20, 260).toDouble();

    // Margen a los lados para que el primer y el último punto no queden
    // pegados al borde; con una sola lectura el rango no puede ser cero.
    final double padding = max(6, _spanHours * 0.03);
    final Color gridColor = Colors.grey.withValues(alpha: 0.15);
    const TextStyle axisStyle = TextStyle(fontSize: 10, color: Colors.grey);

    return LineChartData(
      minX: -padding,
      maxX: _spanHours + padding,
      minY: minY,
      maxY: maxY,
      gridData: FlGridData(
        show: true,
        drawVerticalLine: true,
        horizontalInterval: 20,
        verticalInterval: _labelIntervalHours,
        getDrawingHorizontalLine: (value) => FlLine(color: gridColor, strokeWidth: 1),
        getDrawingVerticalLine: (value) => FlLine(color: gridColor, strokeWidth: 1),
      ),
      titlesData: FlTitlesData(
        leftTitles: AxisTitles(
          sideTitles: SideTitles(
            showTitles: true,
            reservedSize: 44,
            interval: 20,
            minIncluded: false,
            maxIncluded: false,
            getTitlesWidget: (value, meta) => SideTitleWidget(
              meta: meta,
              child: Text(value.toInt().toString(), style: axisStyle),
            ),
          ),
        ),
        bottomTitles: AxisTitles(
          sideTitles: SideTitles(
            showTitles: true,
            interval: _labelIntervalHours,
            reservedSize: 28,
            getTitlesWidget: (value, meta) {
              if (value < 0 || value > _spanHours) return const SizedBox.shrink();
              final DateTime date = _firstDate.add(Duration(minutes: (value * 60).round()));
              return Padding(
                padding: const EdgeInsets.only(top: 8.0),
                child: Text(DateFormat('dd/MM').format(date), style: axisStyle),
              );
            },
          ),
        ),
        topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
        rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
      ),
      extraLinesData: ExtraLinesData(
        horizontalLines: [
          HorizontalLine(
            y: 120,
            color: Colors.orange.withValues(alpha: 0.6),
            strokeWidth: 1,
            dashArray: [5, 5],
            label: HorizontalLineLabel(show: true, labelResolver: (_) => '120'),
          ),
          HorizontalLine(
            y: 80,
            color: Colors.green.withValues(alpha: 0.6),
            strokeWidth: 1,
            dashArray: [5, 5],
            label: HorizontalLineLabel(show: true, labelResolver: (_) => '80'),
          ),
        ],
      ),
      lineTouchData: LineTouchData(
        touchTooltipData: LineTouchTooltipData(
          getTooltipColor: (_) => Colors.indigo.withValues(alpha: 0.9),
          fitInsideHorizontally: true,
          fitInsideVertically: true,
          getTooltipItems: (touchedSpots) {
            return touchedSpots.map((spot) {
              final item = _tensionData[spot.spotIndex];
              const labels = ['Sístole', 'Diástole', 'Pulso'];
              final bool isFirst = spot == touchedSpots.first;
              final String header = isFirst
                  ? '${DateFormat('dd/MM HH:mm').format(item.fechaHora)}\n'
                  : '';
              final String footer = spot == touchedSpots.last ? '\n${item.statusName}' : '';
              return LineTooltipItem(
                '$header${labels[spot.barIndex]}: ${spot.y.toInt()}$footer',
                const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
              );
            }).toList();
          },
        ),
      ),
      lineBarsData: [
        _lineData(sistoleSpots, AppColors.sistole, _showSistole),
        _lineData(diastoleSpots, AppColors.diastole, _showDiastole),
        _lineData(ritmoSpots, AppColors.ritmo, _showRitmo),
      ],
      borderData: FlBorderData(show: false),
    );
  }

  Widget _buildChart() {
    if (_errorMessage != null) {
      return Center(child: Text(_errorMessage!));
    }
    if (_tensionData.isEmpty) {
      return const Center(child: Text('No hay datos para mostrar'));
    }
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      reverse: true, // Arranca mostrando lo más reciente.
      child: SizedBox(
        width: _calculateChartWidth(),
        child: LineChart(_buildChartData()),
      ),
    );
  }

  Widget _referenceLegend() {
    Widget item(Color color, String text) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(width: 18, height: 2, color: color),
            const SizedBox(width: 6),
            Flexible(
              child: Text(text, style: TextStyle(fontSize: 11, color: context.mutedTextColor)),
            ),
          ],
        );

    return Wrap(
      spacing: 16,
      runSpacing: 4,
      children: [
        item(Colors.orange, '120: límite normal de la sístole'),
        item(Colors.green, '80: límite normal de la diástole'),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final morning = _tensionData.where((d) => d.fechaHora.hour < 12).toList();
    final evening = _tensionData.where((d) => d.fechaHora.hour >= 12).toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Análisis de Tensión')),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                const PacienteActivoBanner(),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  children: [
                    _buildFilterToggle('Sístole', AppColors.sistole, _showSistole,
                        (v) => setState(() => _showSistole = v)),
                    _buildFilterToggle('Diástole', AppColors.diastole, _showDiastole,
                        (v) => setState(() => _showDiastole = v)),
                    _buildFilterToggle('Pulso', AppColors.ritmo, _showRitmo,
                        (v) => setState(() => _showRitmo = v)),
                  ],
                ),
                const SizedBox(height: 16),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Evolución Temporal',
                          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 24),
                        SizedBox(height: 300, child: _buildChart()),
                        const SizedBox(height: 12),
                        _referenceLegend(),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    _metricCard('Sístole', MetricSummary.of(_tensionData, (i) => i.sistole),
                        AppColors.sistole),
                    _metricCard('Diástole', MetricSummary.of(_tensionData, (i) => i.diastole),
                        AppColors.diastole),
                    _metricCard('Pulso', MetricSummary.of(_tensionData, (i) => i.ritmoCardiaco),
                        AppColors.ritmo),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    _periodCard('Mañana', '00:00 – 11:59', morning),
                    _periodCard('Tarde / noche', '12:00 – 23:59', evening),
                  ],
                ),
                const SizedBox(height: 16),
                _buildRangeSelector(),
              ],
            ),
    );
  }

  Widget _metricCard(String label, MetricSummary? summary, Color color) {
    return Expanded(
      child: Card(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 4),
          child: Column(
            children: [
              Text(label, style: TextStyle(color: color, fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              Text(
                summary?.average.toString() ?? '-',
                style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
              ),
              Text('Promedio', style: TextStyle(fontSize: 10, color: context.mutedTextColor)),
              const SizedBox(height: 6),
              Text(
                summary == null ? '' : '${summary.minimum} – ${summary.maximum}',
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
              ),
              Text('Mín – Máx', style: TextStyle(fontSize: 10, color: context.mutedTextColor)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _periodCard(String title, String hours, List<TensionData> data) {
    final sis = MetricSummary.of(data, (i) => i.sistole);
    final dia = MetricSummary.of(data, (i) => i.diastole);
    return Expanded(
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
              Text(hours, style: TextStyle(fontSize: 10, color: context.mutedTextColor)),
              const SizedBox(height: 8),
              Text(
                sis == null || dia == null ? '-' : '${sis.average}/${dia.average}',
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              ),
              Text(
                '${data.length} ${data.length == 1 ? 'lectura' : 'lecturas'}',
                style: TextStyle(fontSize: 10, color: context.mutedTextColor),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRangeSelector() {
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 8,
      children: [7, 30, 90].map((days) {
        return ChoiceChip(
          label: Text('$days días'),
          selected: _selectedQuickRange == days,
          onSelected: (_) => _applyQuickRange(days),
        );
      }).toList(),
    );
  }
}
