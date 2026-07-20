# google_mlkit_text_recognition solo se usa con TextRecognitionScript.latin,
# pero el plugin referencia en tiempo de ejecucion las clases de los demas
# scripts (chino, devanagari, japones, coreano). R8 las marca como
# "missing classes" en el build release porque no se incluyen sus
# dependencias opcionales. Se conservan/ignoran para que R8 no falle.
-keep class com.google.mlkit.vision.text.** { *; }
-dontwarn com.google.mlkit.vision.text.chinese.**
-dontwarn com.google.mlkit.vision.text.devanagari.**
-dontwarn com.google.mlkit.vision.text.japanese.**
-dontwarn com.google.mlkit.vision.text.korean.**
