import '../models/modelos.dart';

/// Permisos por rol en la app (la seguridad real está en las Security Rules
/// y en las Cloud Functions; esto solo decide qué se muestra).
class Permisos {
  Permisos._();

  static bool verVentas(Rol r) =>
      r == Rol.vendedor || r == Rol.supervisor || r == Rol.gerente;

  static bool registrarPedido(Rol r) => r == Rol.vendedor || r == Rol.supervisor;

  static bool verPicking(Rol r) => r == Rol.almacenero || r == Rol.supervisor;

  /// Solo el almacenero toma pedidos y confirma la recolección.
  static bool hacerPicking(Rol r) => r == Rol.almacenero;

  static bool registrarIncidencia(Rol r) =>
      r == Rol.almacenero || r == Rol.supervisor;

  // Módulos del integrante 3 (Martin).
  static bool verInventario(Rol r) => true;
  static bool verValidacion(Rol r) => r == Rol.supervisor;
  static bool verIncidencias(Rol r) =>
      r == Rol.almacenero || r == Rol.supervisor || r == Rol.gerente;
  static bool verPanel(Rol r) => r == Rol.supervisor || r == Rol.gerente;
}
