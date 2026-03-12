import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/tension_data.dart';
import '../services/database_service.dart';
import '../main.dart';

class VerGraficoPage extends StatefulWidget {
  const VerGraficoPage({super.key});

  @override
  State<VerGraficoPage> createState() => _VerGraficoPageState();
}

class _VerGraficoPageState extends State<VerGraficoPage> {
  final DatabaseService _dbService = DatabaseService();

  List<TensionData> _tensionData = [];
  DateTime _selectedStartDate = DateTime.now().subtract(const Duration(days: 30));
  DateTime _selectedEndDate = DateTime.now();

  bool _isLoading = false;
  String? _errorMessage;
  int _selectedQuickRange = 30;

  // Toggles for visibility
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
      final data = await _dbService.getTensionDataByDateRange(
        _selectedStartDate,
        _selectedEndDate,
      );

      if (!mounted) return;

      setState(() {
        _tensionData = data;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Error al cargar los datos.';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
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

  double _calculateChartWidth() {
    final double baseWidth = MediaQuery.of(context).size.width - 32;
    const double minPointWidth = 50;
    return (_tensionData.length * minPointWidth).clamp(baseWidth, double.infinity);
  }

  int? _averageBy(int Function(TensionData item) selector) {
    if (_tensionData.isEmpty) return null;
    final total = _tensionData.fold<int>(0, (sum, item) => sum + selector(item));
    return (total / _tensionData.length).round();
  }

  Widget _buildFilterToggle(String label, Color color, bool value, Function(bool) onChanged) {
    return FilterChip(
      label: Text(label, style: TextStyle(color: value ? Colors.white : color, fontWeight: FontWeight.bold)),
      selected: value,
      onSelected: onChanged,
      selectedColor: color,
      checkmarkColor: Colors.white,
      backgroundColor: color.withOpacity(0.1),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      side: BorderSide(color: color),
    );
  }

  LineChartBarData _lineData(List<FlSpot> spots, Color color, bool show) {
    return LineChartBarData(
      spots: show ? spots : [],
      isCurved: true,
      curveSmoothness: 0.35,
      color: color,
      barWidth: 4,
      isStrokeCapRound: true,
      dotData: FlDotData(
        show: true,
        getDotPainter: (spot, percent, barData, index) => FlDotCirclePainter(
          radius: 4,
          color: Colors.white,
          strokeWidth: 2,
          strokeColor: color,
        ),
      ),
      belowBarData: BarAreaData(
        show: show,
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [color.withOpacity(0.3), color.withOpacity(0.01)],
        ),
      ),
    );
  }

  LineChartData _buildChartData() {
    final List<FlSpot> sistoleSpots = [];
    final List<FlSpot> diastoleSpots = [];
    final List<FlSpot> ritmoSpots = [];

    for (int i = 0; i < _tensionData.length; i++) {
      final item = _tensionData[i];
      final x = i.toDouble();
      sistoleSpots.add(FlSpot(x, item.sistole.toDouble()));
      diastoleSpots.add(FlSpot(x, item.diastole.toDouble()));
      ritmoSpots.add(FlSpot(x, item.ritmoCardiaco.toDouble()));
    }

    double minY = 40;
    double maxY = 180;

    if (_tensionData.isNotEmpty) {
      final allValues = _tensionData.expand((item) => [item.sistole, item.diastole, item.ritmoCardiaco]).toList()..sort();
      minY = (allValues.first - 10).clamp(0, 260).toDouble();
      maxY = (allValues.last + 10).clamp(minY + 20, 260).toDouble();
    }

    return LineChartData(
      minX: 0,
      maxX: (_tensionData.length > 1 ? _tensionData.length - 1 : 0).toDouble(),
      minY: minY,
      maxY: maxY,
      gridData: FlGridData(
        show: true,
        drawVerticalLine: true,
        horizontalInterval: 20,
        getDrawingHorizontalLine: (value) => FlLine(color: Colors.grey.withOpacity(0.1), strokeWidth: 1),
        getDrawingVerticalLine: (value) => FlLine(color: Colors.grey.withOpacity(0.1), strokeWidth: 1),
      ),
      titlesData: FlTitlesData(
        leftTitles: AxisTitles(
          sideTitles: SideTitles(
            showTitles: true,
            reservedSize: 40,
            getTitlesWidget: (value, meta) => Text(value.toInt().toString(), style: const TextStyle(fontSize: 10, color: Colors.grey)),
          ),
        ),
        bottomTitles: AxisTitles(
          sideTitles: SideTitles(
            showTitles: true,
            getTitlesWidget: (value, meta) {
              final index = value.toInt();
              if (index < 0 || index >= _tensionData.length) return const SizedBox.shrink();
              return Padding(
                padding: const EdgeInsets.only(top: 8.0),
                child: Text(DateFormat('dd/MM').format(_tensionData[index].fechaHora), style: const TextStyle(fontSize: 10, color: Colors.grey)),
              );
            },
          ),
        ),
        topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
        rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
      ),
      extraLinesData: ExtraLinesData(
        horizontalLines: [
          HorizontalLine(y: 120, color: Colors.orange.withOpacity(0.5), strokeWidth: 1, dashArray: [5, 5], label: HorizontalLineLabel(show: true, labelResolver: (_) => '120')),
          HorizontalLine(y: 80, color: Colors.green.withOpacity(0.5), strokeWidth: 1, dashArray: [5, 5], label: HorizontalLineLabel(show: true, labelResolver: (_) => '80')),
        ],
      ),
      lineTouchData: LineTouchData(
        touchTooltipData: LineTouchTooltipData(
          getTooltipColor: (_) => Colors.indigo.withOpacity(0.9),
          getTooltipItems: (touchedSpots) {
            return touchedSpots.map((spot) {
              final item = _tensionData[spot.x.toInt()];
              if (spot.barIndex == 0 && !_showSistole) return null;
              if (spot.barIndex == 1 && !_showDiastole) return null;
              if (spot.barIndex == 2 && !_showRitmo) return null;

              String prefix = '';
              if (spot.barIndex == 0) prefix = 'Sístole';
              if (spot.barIndex == 1) prefix = 'Diástole';
              if (spot.barIndex == 2) prefix = 'Ritmo';

              return LineTooltipItem(
                '$prefix: ${spot.y.toInt()}\n${item.statusName}',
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Análisis de Tensión')),
      body: _isLoading
        ? const Center(child: CircularProgressIndicator())
        : ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Wrap(
                spacing: 8,
                children: [
                  _buildFilterToggle('Sístole', AppColors.sistole, _showSistole, (v) => setState(() => _showSistole = v)),
                  _buildFilterToggle('Diástole', AppColors.diastole, _showDiastole, (v) => setState(() => _showDiastole = v)),
                  _buildFilterToggle('Ritmo', AppColors.ritmo, _showRitmo, (v) => setState(() => _showRitmo = v)),
                ],
              ),
              const SizedBox(height: 16),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Evolución Temporal', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 24),
                      SizedBox(
                        height: 300,
                        child: _tensionData.isEmpty
                          ? const Center(child: Text('No hay datos para mostrar'))
                          : SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: SizedBox(
                                width: _calculateChartWidth(),
                                child: LineChart(_buildChartData()),
                              ),
                            ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  _metricCard('Sístole', _averageBy((i) => i.sistole), AppColors.sistole),
                  _metricCard('Diástole', _averageBy((i) => i.diastole), AppColors.diastole),
                  _metricCard('Ritmo', _averageBy((i) => i.ritmoCardiaco), AppColors.ritmo),
                ],
              ),
              const SizedBox(height: 16),
              _buildRangeSelector(),
            ],
          ),
    );
  }

  Widget _metricCard(String label, int? value, Color color) {
    return Expanded(
      child: Card(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Column(
            children: [
              Text(label, style: TextStyle(color: color, fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              Text(value?.toString() ?? '-', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
              const Text('Promedio', style: TextStyle(fontSize: 10, color: Colors.grey)),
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
        final isSelected = _selectedQuickRange == days;
        return ChoiceChip(
          label: Text('$days días'),
          selected: isSelected,
          onSelected: (_) => _applyQuickRange(days),
        );
      }).toList(),
    );
  }
}
