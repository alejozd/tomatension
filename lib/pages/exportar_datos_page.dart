import 'dart:io';
import 'package:excel/excel.dart' as xls;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:sqflite/sqflite.dart' show Database, openReadOnlyDatabase;

import '../models/tension_data.dart';
import '../services/database_service.dart';
import '../services/paciente_preference_service.dart';
import '../widgets/paciente_banner.dart';

class ExportarDatosPage extends StatefulWidget {
  const ExportarDatosPage({super.key});

  @override
  State<ExportarDatosPage> createState() => _ExportarDatosPageState();
}

class _ExportarDatosPageState extends State<ExportarDatosPage> {
  DateTime _startDate = DateTime.now().subtract(const Duration(days: 30));
  DateTime _endDate = DateTime.now();

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _selectStartDate() async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _startDate,
      firstDate: DateTime(2000),
      lastDate: DateTime.now(),
    );
    if (picked != null) {
      setState(() {
        _startDate = picked;
        if (_startDate.isAfter(_endDate)) _endDate = _startDate;
      });
    }
  }

  Future<void> _selectEndDate() async {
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

  Future<void> _exportToExcel() async {
    try {
      final paciente = await PacientePreferenceService().getPacienteActivoOrDefault();
      final List<TensionData> data = await DatabaseService().getTensionDataByDateRange(
        _startDate,
        _endDate,
        pacienteId: paciente.id,
      );

      if (data.isEmpty) {
        _showMessage('No hay datos en el rango seleccionado.');
        return;
      }

      final excel = xls.Excel.createExcel();
      final sheet = excel.sheets[excel.getDefaultSheet() ?? 'Sheet1']!;

      sheet.cell(xls.CellIndex.indexByString('A1')).value = xls.TextCellValue('Fecha y Hora');
      sheet.cell(xls.CellIndex.indexByString('B1')).value = xls.TextCellValue('Sístole (mmHg)');
      sheet.cell(xls.CellIndex.indexByString('C1')).value = xls.TextCellValue('Diástole (mmHg)');
      sheet.cell(xls.CellIndex.indexByString('D1')).value = xls.TextCellValue('Ritmo (ppm)');
      sheet.cell(xls.CellIndex.indexByString('E1')).value = xls.TextCellValue('Estado');

      for (int i = 0; i < data.length; i++) {
        final row = i + 2;
        final item = data[i];
        sheet.cell(xls.CellIndex.indexByString('A$row')).value = xls.TextCellValue(DateFormat('dd/MM/yyyy HH:mm').format(item.fechaHora));
        sheet.cell(xls.CellIndex.indexByString('B$row')).value = xls.IntCellValue(item.sistole);
        sheet.cell(xls.CellIndex.indexByString('C$row')).value = xls.IntCellValue(item.diastole);
        sheet.cell(xls.CellIndex.indexByString('D$row')).value = xls.IntCellValue(item.ritmoCardiaco);
        sheet.cell(xls.CellIndex.indexByString('E$row')).value = xls.TextCellValue(item.statusName);
      }

      final excelBytes = excel.encode();
      if (excelBytes == null) return;

      final directory = await getTemporaryDirectory();
      final String nombreArchivo = paciente.nombre.replaceAll(RegExp(r'[^A-Za-z0-9áéíóúÁÉÍÓÚñÑ]+'), '_');
      final file = File(
        '${directory.path}/Tension_${nombreArchivo}_'
        '${DateFormat('yyyyMMdd').format(_startDate)}_al_${DateFormat('yyyyMMdd').format(_endDate)}.xlsx',
      );
      await file.writeAsBytes(excelBytes, flush: true);

      await SharePlus.instance.share(ShareParams(
        files: [XFile(file.path)],
        text: 'Registros de tensión arterial de ${paciente.nombre}',
      ));
    } catch (e) {
      _showMessage('Error al exportar: $e');
    }
  }

  Future<void> _shareDatabase() async {
    try {
      final dbFile = File(await DatabaseService.databaseFilePath());

      if (!await dbFile.exists()) {
        _showMessage('No se encontró la base de datos.');
        return;
      }

      await SharePlus.instance.share(ShareParams(
        files: [XFile(dbFile.path)],
        text: 'Backup Base de Datos TomaTension',
      ));
    } catch (e) {
      _showMessage('Error al compartir base de datos: $e');
    }
  }

  Future<bool> _isValidBackup(File file) async {
    Database? testDb;
    try {
      testDb = await openReadOnlyDatabase(file.path);
      final tables = await testDb.rawQuery(
        "SELECT name FROM sqlite_master WHERE type='table' AND name='TensionData'",
      );
      if (tables.isEmpty) return false;

      final columns = await testDb.rawQuery('PRAGMA table_info(TensionData)');
      // SQLite no distingue mayúsculas en nombres de columna; la base de la
      // app Xamarin las tiene con mayúscula inicial (Sistole, FechaHora...).
      final columnNames = columns.map((c) => (c['name'] as String).toLowerCase()).toSet();
      const requiredColumns = {'sistole', 'diastole', 'ritmocardiaco', 'fechahora'};
      return columnNames.containsAll(requiredColumns);
    } catch (e) {
      return false;
    } finally {
      if (testDb != null && testDb.isOpen) {
        await testDb.close();
      }
    }
  }

  Future<void> _restoreDatabase() async {
    try {
      final result = await FilePicker.platform.pickFiles(type: FileType.any);
      if (result == null || result.files.single.path == null) return;

      final backupFile = File(result.files.single.path!);

      final bool isValid = await _isValidBackup(backupFile);
      if (!isValid) {
        _showMessage('El archivo seleccionado no es una copia de seguridad válida de TomaTension.');
        return;
      }

      if (!mounted) return;
      final bool? confirm = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Restaurar Datos'),
          content: const Text(
            'Se reemplazarán los datos actuales por los del archivo seleccionado. '
            'Antes se guardará automáticamente una copia de los datos actuales. '
            '¿Deseas continuar?',
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('CANCELAR')),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('RESTAURAR')),
          ],
        ),
      );

      if (confirm != true) return;

      final dbService = DatabaseService();
      await dbService.closeDatabase();

      final String destinationPath = await DatabaseService.databaseFilePath();
      final File currentDb = File(destinationPath);

      // Copia de seguridad automática de los datos actuales, por si el
      // archivo restaurado no era el que se quería.
      if (await currentDb.exists()) {
        final Directory docs = await getApplicationDocumentsDirectory();
        final String stamp = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
        await currentDb.copy('${docs.path}/tension_data_antes_de_restaurar_$stamp.db');
      }

      await backupFile.copy(destinationPath);
      // Reabrir aplica las migraciones si el backup es de una versión vieja.
      await dbService.database;

      _showMessage('Base de datos restaurada correctamente.');
    } catch (e) {
      _showMessage('Error al restaurar: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Exportar y Backup')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Exportar a Excel', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  const Text('Selecciona el rango de fechas para generar el reporte.', style: TextStyle(color: Colors.grey)),
                  const SizedBox(height: 12),
                  const PacienteActivoBanner(),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      _dateTile('Desde', _startDate, _selectStartDate),
                      const SizedBox(width: 12),
                      _dateTile('Hasta', _endDate, _selectEndDate),
                    ],
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: _exportToExcel,
                      icon: const Icon(Icons.description),
                      label: const Text('COMPARTIR EXCEL'),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Copia de Seguridad', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  const Text('Respalda o restaura la base de datos completa, con las lecturas de todos los pacientes.', style: TextStyle(color: Colors.grey)),
                  const SizedBox(height: 20),
                  _actionButton(
                    onPressed: _shareDatabase,
                    icon: Icons.cloud_upload,
                    label: 'Exportar Base de Datos',
                    color: Colors.indigo,
                  ),
                  const SizedBox(height: 12),
                  _actionButton(
                    onPressed: _restoreDatabase,
                    icon: Icons.settings_backup_restore,
                    label: 'Restaurar Backup',
                    color: Colors.orange.shade800,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _dateTile(String label, DateTime date, VoidCallback onTap) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            border: Border.all(color: Colors.grey.shade300),
            borderRadius: BorderRadius.circular(12),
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

  Widget _actionButton({required VoidCallback onPressed, required IconData icon, required String label, required Color color}) {
    return SizedBox(
      width: double.infinity,
      child: OutlinedButton.icon(
        onPressed: onPressed,
        icon: Icon(icon, color: color),
        label: Text(label, style: TextStyle(color: color)),
        style: OutlinedButton.styleFrom(
          side: BorderSide(color: color),
          padding: const EdgeInsets.symmetric(vertical: 14),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
    );
  }
}
