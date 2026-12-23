import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';

import 'bp_ocr_parser.dart';
import 'image_preprocessor.dart';

/// Toma una foto con la cámara y usa reconocimiento de texto en el
/// dispositivo (ML Kit) para extraer sistólica, diastólica y pulso desde
/// la pantalla de un tensiómetro digital.
///
/// Si en la foto original no se leen los tres valores, lo intenta otra vez
/// con más contraste (ver `image_preprocessor.dart`).
class OcrService {
  final ImagePicker _imagePicker = ImagePicker();
  final TextRecognizer _textRecognizer =
      TextRecognizer(script: TextRecognitionScript.latin);

  /// Devuelve `null` si el usuario cancela la cámara sin tomar foto.
  Future<BloodPressureReading?> captureAndRecognize() async {
    final XFile? photo = await _imagePicker.pickImage(
      source: ImageSource.camera,
      preferredCameraDevice: CameraDevice.rear,
      maxWidth: 1600,
      imageQuality: 90,
    );
    if (photo == null) return null;

    final BloodPressureReading original = await _recognize(photo.path);
    if (original.isComplete) return original;

    // Segundo intento, solo si faltó algún valor: misma foto en grises y con
    // más contraste. Si algo falla aquí, vale lo que se leyó de la original.
    try {
      final BloodPressureReading? processed =
          await _recognizeWithContrast(photo.path);
      if (processed == null) return original;
      return pickBestReading(original, processed);
    } catch (e) {
      debugPrint('No se pudo procesar la foto para el segundo intento: $e');
      return original;
    }
  }

  Future<BloodPressureReading?> _recognizeWithContrast(String path) async {
    final Uint8List bytes = await File(path).readAsBytes();
    final Uint8List? processed = await compute(preprocessPhotoBytes, bytes);
    if (processed == null) return null;

    // Queda junto a la foto, que image_picker guarda en la carpeta temporal.
    final File file = File('${path}_ocr.jpg');
    try {
      await file.writeAsBytes(processed, flush: true);
      return await _recognize(file.path);
    } finally {
      if (await file.exists()) await file.delete();
    }
  }

  Future<BloodPressureReading> _recognize(String path) async {
    final RecognizedText recognizedText =
        await _textRecognizer.processImage(InputImage.fromFilePath(path));

    final List<OcrTextBlock> blocks = [
      for (final block in recognizedText.blocks)
        for (final line in block.lines)
          OcrTextBlock(
            text: line.text,
            left: line.boundingBox.left,
            top: line.boundingBox.top,
            right: line.boundingBox.right,
            bottom: line.boundingBox.bottom,
          ),
    ];

    return parseBloodPressureReading(blocks);
  }

  void dispose() {
    _textRecognizer.close();
  }
}
