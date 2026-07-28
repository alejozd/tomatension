/// Paciente que puede quedar registrado como activo en este dispositivo.
///
/// Solo hay dos pacientes fijos (uso familiar, sin necesidad de cuentas ni
/// contraseñas): el dispositivo recuerda localmente cuál está activo.
class Paciente {
  const Paciente({required this.id, required this.nombre});

  final int id;
  final String nombre;
}

const List<Paciente> pacientesDisponibles = [
  Paciente(id: 1, nombre: 'José Luis'),
  Paciente(id: 2, nombre: 'Alejandro'),
];
