/// URL base de la API de sincronización.
///
/// Se puede cambiar sin tocar el código al compilar:
/// `flutter run --dart-define=TOMA_TENSION_API_URL=https://otro-servidor/api`
const String tomaTensionApiBaseUrl = String.fromEnvironment(
  'TOMA_TENSION_API_URL',
  defaultValue: 'https://api.zdevs.uk/api',
);
