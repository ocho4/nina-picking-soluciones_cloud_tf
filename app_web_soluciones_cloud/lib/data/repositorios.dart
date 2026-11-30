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
  Stream<List<Producto>> observarProductos();
  Stream<Map<String, Ubicacion>> observarUbicaciones();
  Future<void> guardarProducto(Producto producto, Usuario usuario);
  Future<void> guardarUbicacion(
    Ubicacion ubicacion,
    Usuario usuario, {
    required bool nueva,
  });
  Stream<List<MetricasDiarias>> metricas();

  /// Personal registrado (para el indicador de adopción IND-05).
  Future<List<Usuario>> usuarios();

  Stream<List<Incidencia>> observarIncidencias();
  Future<void> avanzarPedido(String id, EstadoPedido origen, Usuario usuario);
  Future<void> rechazarPedido(Incidencia incidencia, Usuario usuario);
  Future<void> avanzarIncidencia(Incidencia incidencia, Usuario usuario);

  // ---------- Ventas ----------
  /// Devuelve el id del pedido creado.
  Future<String> registrarPedido(NuevoPedido pedido, Usuario vendedor);

  // ---------- Picking ----------
  /// [contingencia] marca que lo atiende personal de reemplazo (IND-04).
  Future<void> tomarPedido(
    String pedidoId,
    Usuario almacenero, {
    bool contingencia = false,
  });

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

  // ---------- Reservas (apartados de 48 h) ----------
  Stream<List<Reserva>> reservas();

  /// Aparta el stock y devuelve el id de la reserva.
  Future<String> registrarReserva(NuevaReserva reserva, Usuario vendedor);

  /// Devuelve el stock apartado (cancelación o plazo vencido).
  Future<void> liberarReserva(Reserva reserva, Usuario usuario);

  /// Crea el pedido con los productos apartados y devuelve su id.
  Future<String> convertirReserva(Reserva reserva, Usuario vendedor);
}

void verificarVendedor(Usuario usuario) {
  if (!usuario.activo || usuario.rol != Rol.vendedor) {
    throw StateError('Se requiere un vendedor activo.');
  }
}

/// Solo el vendedor o el gerente pueden liberar una reserva activa.
void verificarLiberacion(Reserva reserva, Usuario usuario) {
  if (!usuario.activo ||
      (usuario.rol != Rol.vendedor && usuario.rol != Rol.gerente)) {
    throw StateError('Se requiere un vendedor o gerente activo.');
  }
  if (!reserva.abierta) {
    throw StateError('La reserva ya fue cerrada.');
  }
}

/// Una reserva solo se convierte en pedido dentro de su plazo.
void verificarConversion(Reserva reserva, Usuario usuario, DateTime ahora) {
  verificarVendedor(usuario);
  if (!reserva.abierta) throw StateError('La reserva ya fue cerrada.');
  if (reserva.estadoEn(ahora) == EstadoReserva.vencida) {
    throw StateError('La reserva venció. Libera el stock apartado.');
  }
}

/// Código legible a partir de la fecha y hora (PED-/RES-AAMMDD-HHMMSS).
String codigoPorFecha(String prefijo, [DateTime? fecha]) {
  final n = fecha ?? DateTime.now();
  String d(int v) => v.toString().padLeft(2, '0');
  return '$prefijo-${n.year % 100}${d(n.month)}${d(n.day)}-'
      '${d(n.hour)}${d(n.minute)}${d(n.second)}';
}

void verificarGerente(Usuario usuario) {
  if (!usuario.activo || usuario.rol != Rol.gerente) {
    throw StateError('Se requiere un gerente activo.');
  }
}

void verificarRechazo(Incidencia incidencia, Usuario usuario) {
  siguientePedido(EstadoPedido.preparado, usuario);
  if (incidencia.pedidoId.isEmpty ||
      incidencia.reportadoPorId != usuario.uid ||
      incidencia.estado != 'abierta' ||
      incidencia.descripcion.trim().isEmpty) {
    throw StateError('Registra el motivo del rechazo.');
  }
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
    EstadoPedido.validado => EstadoPedido.embalado,
    EstadoPedido.embalado => EstadoPedido.despachado,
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
