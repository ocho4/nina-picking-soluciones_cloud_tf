import '../models/modelos.dart';

/// Autenticación y perfil (rol) del usuario.
abstract class AuthRepository {
  /// Emite el usuario autenticado con su rol, o null si no hay sesión.
  Stream<Usuario?> sesion();

  Future<Usuario> iniciarSesion(String correo, String contrasena);

  Future<void> cerrarSesion();
}

/// Operaciones de datos que usan los módulos de ventas y picking.
///
/// Hay dos implementaciones: [FirebaseNinaRepository] (real) y
/// [DemoNinaRepository] (en memoria, para pruebas sin backend).
abstract class NinaRepository {
  // ---------- Consultas ----------
  Stream<List<Pedido>> pedidos();
  Stream<List<Pedido>> pedidosPorEstado(List<EstadoPedido> estados);
  Stream<Pedido?> pedido(String pedidoId);
  Stream<List<ItemPedido>> itemsDePedido(String pedidoId);
  Future<List<Producto>> productos();
  Future<Map<String, Ubicacion>> ubicaciones();

  Stream<List<Incidencia>> observarIncidencias();
  Future<void> avanzarPedido(String id, EstadoPedido origen, Usuario usuario);
  Future<void> avanzarIncidencia(Incidencia incidencia, Usuario usuario);

  // ---------- Ventas ----------
  /// Devuelve el id del pedido creado.
  Future<String> registrarPedido(NuevoPedido pedido, Usuario vendedor);

  // ---------- Picking ----------
  Future<void> tomarPedido(String pedidoId, Usuario almacenero);

  Future<void> confirmarRecoleccion({
    required String pedidoId,
    required String itemId,
    required String codigoLeido,
    required int cantidad,
    required Usuario almacenero,
  });

  Future<void> finalizarPreparacion(String pedidoId, Usuario almacenero);

  // ---------- Incidencias ----------
  Future<void> registrarIncidencia(Incidencia incidencia);
}

/// Id único por operación para que el backend pueda ignorar reintentos
/// (evita descuentos duplicados de stock si el usuario toca dos veces o la
/// red reintenta la solicitud).
String nuevoIdOperacion(String uid) =>
    '$uid-${DateTime.now().microsecondsSinceEpoch}';

EstadoPedido siguientePedido(EstadoPedido origen, Usuario u) {
  if (u.rol != Rol.supervisor || !u.activo) {
    throw StateError('Se requiere un supervisor activo.');
  }
  return switch (origen) {
    EstadoPedido.preparado => EstadoPedido.validado,
    EstadoPedido.validado => EstadoPedido.despachado,
    _ => throw StateError('El pedido no admite esta acción.'),
  };
}

String siguienteIncidencia(String origen, Usuario u) {
  if (u.rol != Rol.supervisor || !u.activo) {
    throw StateError('Se requiere un supervisor activo.');
  }
  return switch (origen) {
    'abierta' => 'en_revision',
    'en_revision' => 'resuelta',
    _ => throw StateError('La incidencia no admite esta acción.'),
  };
}

void verificarCantidades(List<ItemPedido> items) {
  if (items.isEmpty ||
      items.any(
        (i) =>
            i.cantidadSolicitada <= 0 ||
            i.cantidadRecolectada != i.cantidadSolicitada,
      )) {
    throw StateError(
      'Las cantidades recolectadas deben coincidir con las solicitadas.',
    );
  }
}
