# 🩺 TomaTensión – Control de Presión Arterial

Una aplicación móvil simple y útil hecha en **Flutter** para ayudar a mi papá a registrar y monitorear su presión arterial diariamente.

> Porque la salud empieza con buenos hábitos… y una app que no falla. 💙

---

## 📱 Funcionalidades

- ✅ Registrar tensión arterial:
  - Sistólica
  - Diastólica
  - Ritmo cardíaco
  - Fecha y hora
- 📊 Visualizar datos en listado y gráficos
- 📅 Filtrar por rango de fechas
- 📤 Exportar datos:
  - Como archivo de base de datos (SQLite)
  - Como archivo Excel (.xlsx)
  - Compartir por correo, WhatsApp, etc.
- 👥 Varios pacientes en el mismo teléfono (cada lectura queda guardada con su paciente)
- 📷 Escanear la pantalla del tensiómetro con la cámara
- ☁️ Sincronización con el servidor (altas, ediciones y borrados; funciona sin conexión y se reintenta sola)
- ⏰ Recordatorios diarios para medirse
- 🌙 Modo oscuro automático

---

## ⚙️ Configuración

1. Copia `lib/config/api_secrets.example.dart` a `lib/config/api_secrets.dart` y pon la API key del servidor.
2. La URL del servidor se puede cambiar al compilar:
   `flutter run --dart-define=TOMA_TENSION_API_URL=https://otro-servidor/api`

---

## 🛠️ Tecnologías utilizadas

- **Flutter** + **Dart** – Interfaz y lógica
- **SQLite** – Base de datos local (`sqflite`)
- **fl_chart** – Gráficos interactivos
- **share_plus** – Compartir datos
- **excel** – Generación de archivos Excel

---

## 📂 Estructura del proyecto