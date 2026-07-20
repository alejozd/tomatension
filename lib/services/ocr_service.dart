import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';

import 'bp_ocr_parser.dart';

/// Toma una foto con la cámara y usa reconocimiento de texto en el
/// dispositivo (ML Kit) para extraer sistólica, diastólica y pulso desde
/// la pantalla de un tensiómetro digital.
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

    final InputImage inputImage = InputImage.fromFilePath(photo.path);
    final RecognizedText recognizedText =
        await _textRecognizer.processImage(inputImage);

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
