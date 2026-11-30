import 'dart:async';

import '../core/errores.dart';
import '../core/validaciones.dart';
import '../models/modelos.dart';
import 'repositorios.dart';

/// Contraseña de los usuarios de prueba del modo demo (solo en memoria).
const String contrasenaDemo = 'nina1234';

const List<Usuario> usuariosDemo = [
  Usuario(
    uid: 'u-vend',
    nombre: 'Valeria Vendedora',
    correo: 'vendedor@nina.pe',
    rol: Rol.vendedor,
  ),
  Usuario(
    uid: 'u-alm',
    nombre: 'Andrés Almacenero',
    correo: 'almacenero@nina.pe',
    rol: Rol.almacenero,
  ),
  Usuario(
    uid: 'u-sup',
    nombre: 'Sofía Supervisora',
    correo: 'supervisor@nina.pe',
    rol: Rol.supervisor,
  ),
  Usuario(
    uid: 'u-ger',
    nombre: 'Gustavo Gerente',
    correo: 'gerente@nina.pe',
    rol: Rol.gerente,
  ),
  // Personal de apoyo que reemplaza ausencias (contingencia, IND-04).
  Usuario(
    uid: 'u-apoyo',
    nombre: 'Rosa Apoyo',
    correo: 'apoyo@nina.pe',
    rol: Rol.almacenero,
  ),
];

/// Emite el valor actual y luego cada vez que [cambios] notifica.
Stream<T> _observar<T>(Stream<void> cambios, T Function() leer) =>
    Stream<T>.multi((c) {
      c.add(leer());
      final sub = cambios.listen((_) => c.add(leer()));
      c.onCancel = sub.cancel;
    });

Future<void> _latencia() =>
    Future<void>.delayed(const Duration(milliseconds: 350));

class DemoAuthRepository implements AuthRepository {
  final _cambios = StreamController<void>.broadcast();
  Usuario? _actual;

  @override
  Stream<Usuario?> sesion() => _observar(_cambios.stream, () => _actual);

  @override
  Future<Usuario> iniciarSesion(String correo, String contrasena) async {
    await _latencia();
    final c = correo.trim().toLowerCase();
    final u = usuariosDemo.where((u) => u.correo == c).firstOrNull;
    if (u == null || contrasena != contrasenaDemo) {
      throw const NinaException('Correo o contraseña incorrectos.');
    }
    _actual = u;
    _cambios.add(null);
    return u;
  }

  @override
  Future<void> cerrarSesion() async {
    _actual = null;
    _cambios.add(null);
  }
}

/// Repositorio en memoria con datos de prueba de Negocios Nina S.A.C.
/// (puestos 254, 260 y 261). Reproduce las mismas reglas que el backend.
class DemoNinaRepository implements NinaRepository {
  DemoNinaRepository() {
    _sembrar();
  }

  final _cambios = StreamController<void>.broadcast();
  final Map<String, Ubicacion> _ubicaciones = {};
  final Map<String, Producto> _productos = {};
  final Map<String, Pedido> _pedidos = {};
  final Map<String, ItemPedido> _items = {};
  final Map<String, Reserva> _reservas = {};
  final List<Incidencia> incidencias = [];
  int _secuencia = 1000;

  void _notificar() => _cambios.add(null);

  // ---------------- Consultas ----------------

  @override
  Stream<List<Pedido>> pedidos() => _observar(_cambios.stream, () {
    return _pedidos.values.toList()
      ..sort((a, b) => b.fechaCreacion.compareTo(a.fechaCreacion));
  });

  @override
  Stream<List<Pedido>> pedidosPorEstado(List<EstadoPedido> estados) =>
      _observar(_cambios.stream, () {
        return _pedidos.values.where((p) => estados.contains(p.estado)).toList()
          ..sort(Pedido.compararParaPicking);
      });

  @override
  Stream<Pedido?> pedido(String pedidoId) =>
      _observar(_cambios.stream, () => _pedidos[pedidoId]);

  @override
  Stream<List<ItemPedido>> itemsDePedido(String pedidoId) => _observar(
    _cambios.stream,
    () => _items.values.where((i) => i.pedidoId == pedidoId).toList(),
  );

  @override
  Future<List<Producto>> productos() async {
    await _latencia();
    return _productos.values.toList()
      ..sort((a, b) => a.nombre.compareTo(b.nombre));
  }

  @override
  Future<Map<String, Ubicacion>> ubicaciones() async => Map.of(_ubicaciones);

  @override
  Stream<List<Producto>> observarProductos() => _observar(
    _cambios.stream,
    () =>
        _productos.values.toList()
          ..sort((a, b) => a.nombre.compareTo(b.nombre)),
  );

  @override
  Stream<Map<String, Ubicacion>> observarUbicaciones() =>
      _observar(_cambios.stream, () => Map.of(_ubicaciones));

  @override
  Future<void> guardarProducto(Producto producto, Usuario usuario) async {
    verificarGerente(usuario);
    final id = producto.id.isEmpty ? 'producto-${++_secuencia}' : producto.id;
    _productos[id] = Producto.fromMap(id, {
      ...producto.toMap(),
      'stock': _productos[id]?.stock ?? producto.stock,
      'stockReservado': _productos[id]?.stockReservado ?? 0,
    });
    _notificar();
  }

  @override
  Future<void> guardarUbicacion(
    Ubicacion ubicacion,
    Usuario usuario, {
    required bool nueva,
  }) async {
    verificarGerente(usuario);
    if (_ubicaciones.containsKey(ubicacion.id) == nueva) {
      throw const NinaException(
        'El código de ubicación ya existe o dejó de estar disponible.',
      );
    }
    _ubicaciones[ubicacion.id] = ubicacion;
    _notificar();
  }

  @override
  Stream<List<MetricasDiarias>> metricas() => Stream.value(const []);

  @override
  Future<List<Usuario>> usuarios() async => List.of(usuariosDemo);

  // ---------------- Ventas ----------------

  @override
  Future<String> registrarPedido(NuevoPedido pedido, Usuario vendedor) async {
    await _latencia();
    final error = Validaciones.nuevoPedido(pedido);
    if (error != null) throw NinaException(error);
    for (final l in pedido.lineas) {
      final p = _productos[l.producto.id]!;
      if (p.disponible < l.cantidad) {
        throw NinaException(
          'Stock insuficiente de ${p.nombre} (disponible: ${p.disponible}).',
        );
      }
    }
    final id = _crearPedido(
      cliente: pedido.cliente.trim(),
      telefono: pedido.telefonoCliente,
      canal: pedido.canal,
      prioridad: pedido.prioridad,
      horaRecojo: pedido.horaRecojo,
      vendedor: vendedor,
      lineas: [for (final l in pedido.lineas) (l.producto.id, l.cantidad)],
      observaciones: pedido.observaciones,
    );
    _notificar();
    return id;
  }

  // ---------------- Picking ----------------

  @override
  Future<void> tomarPedido(
    String pedidoId,
    Usuario almacenero, {
    bool contingencia = false,
  }) async {
    await _latencia();
    final p = _pedidos[pedidoId];
    if (p == null) throw const NinaException('El pedido no existe.');
    if (p.estado != EstadoPedido.pendiente) {
      throw const NinaException(
        'Este pedido ya fue tomado por otro almacenero.',
      );
    }
    _pedidos[pedidoId] = p.copyWith(
      estado: EstadoPedido.enPreparacion,
      almaceneroId: almacenero.uid,
      almaceneroNombre: almacenero.nombre,
      fechaInicioPicking: DateTime.now(),
      contingencia: contingencia,
    );
    _notificar();
  }

  @override
  Future<void> confirmarRecoleccion({
    required String pedidoId,
    required String itemId,
    required String codigoLeido,
    required int cantidad,
    required Usuario almacenero,
  }) async {
    await _latencia();
    final p = _pedidos[pedidoId];
    final item = _items[itemId];
    if (p == null || item == null) {
      throw const NinaException('El pedido o el producto ya no existe.');
    }
    _verificarResponsable(p, almacenero);
    final error = Validaciones.confirmacionRecoleccion(
      item: item,
      codigoLeido: codigoLeido,
      cantidad: cantidad,
    );
    if (error != null) throw NinaException(error);
    final prod = _productos[item.productoId]!;
    if (prod.stock < cantidad) {
      throw NinaException(
        'Stock insuficiente de ${prod.nombre} '
        '(sistema: ${prod.stock}). Registra una incidencia.',
      );
    }
    _items[itemId] = item.copyWith(
      cantidadRecolectada: item.cantidadRecolectada + cantidad,
    );
    _productos[prod.id] = prod.copyWith(stock: prod.stock - cantidad);
    _notificar();
  }

  @override
  Future<void> finalizarPreparacion(String pedidoId, Usuario almacenero) async {
    await _latencia();
    final p = _pedidos[pedidoId];
    if (p == null) throw const NinaException('El pedido no existe.');
    _verificarResponsable(p, almacenero);
    final error = Validaciones.finalizarPreparacion(
      _items.values.where((i) => i.pedidoId == pedidoId).toList(),
    );
    if (error != null) throw NinaException(error);
    _pedidos[pedidoId] = p.copyWith(
      estado: EstadoPedido.preparado,
      fechaFinPicking: DateTime.now(),
    );
    _notificar();
  }

  void _verificarResponsable(Pedido p, Usuario u) {
    if (p.estado != EstadoPedido.enPreparacion) {
      throw NinaException(
        'El pedido está "${p.estado.etiqueta}" y ya no puede modificarse.',
      );
    }
    if (p.almaceneroId != u.uid) {
      throw const NinaException('Este pedido está asignado a otro almacenero.');
    }
  }

  @override
  Future<void> registrarIncidencia(Incidencia incidencia) async {
    await _latencia();
    incidencias.add(
      Incidencia.fromMap(
        incidencia.id.isEmpty
            ? nuevoIdOperacion(incidencia.reportadoPorId)
            : incidencia.id,
        {...incidencia.toMap(), 'fecha': incidencia.fecha},
      ),
    );
    _notificar();
  }

  @override
  Stream<List<Incidencia>> observarIncidencias() =>
      _observar(_cambios.stream, () => incidencias.reversed.toList());
  @override
  Future<void> avanzarPedido(String id, EstadoPedido origen, Usuario u) async {
    final nuevo = siguientePedido(origen, u);
    final p = _pedidos[id];
    if (p == null || p.estado != origen) throw StateError('El pedido cambió.');
    if (origen == EstadoPedido.preparado) {
      verificarCantidades(
        _items.values.where((i) => i.pedidoId == id).toList(),
      );
    }
    _pedidos[id] = p.copyWith(estado: nuevo);
    _notificar();
  }

  @override
  Future<void> avanzarIncidencia(Incidencia i, Usuario u) async {
    final nuevo = siguienteIncidencia(i.estado, u);
    final n = incidencias.indexWhere(
      (v) => v.id == i.id && v.estado == i.estado,
    );
    if (n < 0) throw StateError('La incidencia cambió.');
    incidencias[n] = Incidencia.fromMap(i.id, {
      ...i.toMap(),
      'estado': nuevo,
      'fecha': i.fecha,
    });
    _notificar();
  }

  @override
  Future<void> rechazarPedido(Incidencia incidencia, Usuario usuario) async {
    verificarRechazo(incidencia, usuario);
    final p = _pedidos[incidencia.pedidoId];
    if (p == null || p.estado != EstadoPedido.preparado) {
      throw const NinaException('El pedido ya no admite el rechazo.');
    }
    _pedidos[p.id] = p.copyWith(estado: EstadoPedido.rechazado);
    incidencias.add(
      Incidencia.fromMap(p.id, {
        ...incidencia.toMap(),
        'fecha': incidencia.fecha,
      }),
    );
    _notificar();
  }
  // ---------------- Reservas ----------------

  @override
  Stream<List<Reserva>> reservas() => _observar(
    _cambios.stream,
    () =>
        _reservas.values.toList()
          ..sort((a, b) => b.fechaCreacion.compareTo(a.fechaCreacion)),
  );

  @override
  Future<String> registrarReserva(
    NuevaReserva reserva,
    Usuario vendedor,
  ) async {
    verificarVendedor(vendedor);
    final error = Validaciones.nuevaReserva(reserva);
    if (error != null) throw NinaException(error);
    for (final l in reserva.lineas) {
      final p = _productos[l.producto.id];
      if (p == null) throw NinaException('${l.producto.nombre} ya no existe.');
      if (p.disponible < l.cantidad) {
        throw NinaException(
          'Stock insuficiente de ${p.nombre} (disponible: ${p.disponible}).',
        );
      }
    }
    final id = _crearReserva(
      cliente: reserva.cliente.trim(),
      telefono: reserva.telefonoCliente,
      canal: reserva.canal,
      lineas: {for (final l in reserva.lineas) l.producto.id: l.cantidad},
      adelanto: reserva.adelanto,
      vendedor: vendedor,
    );
    _notificar();
    return id;
  }

  void _devolverReservado(Reserva r) {
    for (final e in r.lineas.entries) {
      final p = _productos[e.key];
      if (p == null) continue;
      final restante = p.stockReservado - e.value;
      _productos[p.id] = p.copyWith(stockReservado: restante < 0 ? 0 : restante);
    }
  }

  Reserva _reservaAbierta(Reserva r) {
    final actual = _reservas[r.id];
    if (actual == null) throw const NinaException('La reserva no existe.');
    if (!actual.abierta) throw const NinaException('La reserva ya fue cerrada.');
    return actual;
  }

  @override
  Future<void> liberarReserva(Reserva reserva, Usuario usuario) async {
    verificarLiberacion(reserva, usuario);
    final actual = _reservaAbierta(reserva);
    _devolverReservado(actual);
    _reservas[actual.id] = actual.copyWith(estado: EstadoReserva.liberada);
    _notificar();
  }

  @override
  Future<String> convertirReserva(Reserva reserva, Usuario vendedor) async {
    verificarConversion(reserva, vendedor, DateTime.now());
    final actual = _reservaAbierta(reserva);
    for (final e in actual.lineas.entries) {
      final p = _productos[e.key];
      if (p == null || p.stock < e.value) {
        throw NinaException(
          'Stock insuficiente de ${p?.nombre ?? e.key} '
          '(sistema: ${p?.stock ?? 0}).',
        );
      }
    }
    _devolverReservado(actual);
    final pedidoId = _crearPedido(
      cliente: actual.cliente,
      telefono: actual.telefonoCliente,
      canal: actual.canal,
      prioridad: Prioridad.media,
      horaRecojo: DateTime.now().add(const Duration(hours: 1)),
      vendedor: vendedor,
      lineas: [for (final e in actual.lineas.entries) (e.key, e.value)],
      observaciones:
          'Reserva ${actual.codigo} · adelanto '
          'S/ ${actual.adelanto.toStringAsFixed(2)}',
      reservaId: actual.id,
    );
    _reservas[actual.id] = actual.copyWith(
      estado: EstadoReserva.convertida,
      pedidoId: pedidoId,
    );
    _notificar();
    return pedidoId;
  }

  String _crearReserva({
    required String cliente,
    String? telefono,
    required CanalVenta canal,
    required Map<String, int> lineas,
    required double adelanto,
    required Usuario vendedor,
    DateTime? creada,
  }) {
    final id = 'r${++_secuencia}';
    var total = 0.0;
    for (final e in lineas.entries) {
      final p = _productos[e.key]!;
      total += (p.precio ?? 0) * e.value;
      _productos[p.id] = p.copyWith(stockReservado: p.stockReservado + e.value);
    }
    final fecha = creada ?? DateTime.now();
    _reservas[id] = Reserva(
      id: id,
      codigo: 'RES-$_secuencia',
      cliente: cliente,
      telefonoCliente: telefono,
      canal: canal,
      lineas: Map.of(lineas),
      total: total,
      adelanto: adelanto,
      estado: EstadoReserva.activa,
      vendedorId: vendedor.uid,
      vendedorNombre: vendedor.nombre,
      fechaCreacion: fecha,
      venceEn: fecha.add(Reserva.duracion),
    );
    return id;
  }

  // ---------------- Datos de prueba ----------------

  String _crearPedido({
    required String cliente,
    String? telefono,
    required CanalVenta canal,
    required Prioridad prioridad,
    required DateTime horaRecojo,
    required Usuario vendedor,
    required List<(String, int)> lineas,
    String? observaciones,
    EstadoPedido estado = EstadoPedido.pendiente,
    Usuario? almacenero,
    DateTime? creado,
    bool recolectado = false,
    DateTime? inicioPicking,
    int? minutosPicking,
    bool contingencia = false,
    String? reservaId,
  }) {
    final id = 'p${++_secuencia}';
    final lineasValoradas = <LineaPedido>[];
    for (final (prodId, cant) in lineas) {
      final prod = _productos[prodId]!;
      lineasValoradas.add(LineaPedido(producto: prod, cantidad: cant));
      final itemId = '$id-$prodId';
      _items[itemId] = ItemPedido(
        id: itemId,
        pedidoId: id,
        productoId: prod.id,
        codigoProducto: prod.codigo,
        nombreProducto: prod.nombre,
        cantidadSolicitada: cant,
        cantidadRecolectada: recolectado ? cant : 0,
        precioUnitario: prod.precio,
        ubicacionId: prod.ubicacionId,
      );
    }
    _pedidos[id] = Pedido(
      id: id,
      codigo: 'PED-$_secuencia',
      cliente: cliente,
      telefonoCliente: telefono,
      canal: canal,
      prioridad: prioridad,
      horaRecojo: horaRecojo,
      estado: estado,
      vendedorId: vendedor.uid,
      vendedorNombre: vendedor.nombre,
      almaceneroId: almacenero?.uid,
      almaceneroNombre: almacenero?.nombre,
      total: NuevoPedido.calcularTotal(lineasValoradas),
      cantidadItems: lineas.length,
      fechaCreacion: creado ?? DateTime.now(),
      observaciones: observaciones,
      fechaInicioPicking: inicioPicking,
      fechaFinPicking: inicioPicking == null || minutosPicking == null
          ? null
          : inicioPicking.add(Duration(minutes: minutosPicking)),
      resumenItems: {for (final (prodId, cant) in lineas) prodId: cant},
      contingencia: contingencia,
      reservaId: reservaId,
    );
    return id;
  }

  void _sembrar() {
    const ubic = [
      Ubicacion(
        id: 'U254-A1',
        puesto: '254',
        zona: 'A',
        estante: '1',
        nivel: '1',
      ),
      Ubicacion(
        id: 'U254-A2',
        puesto: '254',
        zona: 'A',
        estante: '2',
        nivel: '3',
      ),
      Ubicacion(
        id: 'U254-B1',
        puesto: '254',
        zona: 'B',
        estante: '1',
        nivel: '2',
      ),
      Ubicacion(
        id: 'U260-A1',
        puesto: '260',
        zona: 'A',
        estante: '1',
        nivel: '1',
      ),
      Ubicacion(
        id: 'U260-B3',
        puesto: '260',
        zona: 'B',
        estante: '3',
        nivel: '2',
      ),
      Ubicacion(
        id: 'U261-A1',
        puesto: '261',
        zona: 'A',
        estante: '1',
        nivel: '4',
      ),
      Ubicacion(
        id: 'U261-C2',
        puesto: '261',
        zona: 'C',
        estante: '2',
        nivel: '1',
      ),
    ];
    for (final u in ubic) {
      _ubicaciones[u.id] = u;
    }
    const prods = [
      Producto(
        id: 'P001',
        codigo: 'NIN-001',
        nombre: 'Arroz extra 5 kg',
        categoria: 'Abarrotes',
        precio: 22.50,
        stock: 40,
        stockMinimo: 10,
        ubicacionId: 'U254-A1',
        unidad: 'bolsa',
      ),
      Producto(
        id: 'P002',
        codigo: 'NIN-002',
        nombre: 'Azúcar rubia 1 kg',
        categoria: 'Abarrotes',
        precio: 4.20,
        stock: 80,
        stockMinimo: 20,
        ubicacionId: 'U254-A2',
        unidad: 'bolsa',
      ),
      Producto(
        id: 'P003',
        codigo: 'NIN-003',
        nombre: 'Aceite vegetal 1 L',
        categoria: 'Abarrotes',
        precio: 9.90,
        stock: 35,
        stockMinimo: 12,
        ubicacionId: 'U254-B1',
        unidad: 'botella',
      ),
      Producto(
        id: 'P004',
        codigo: 'NIN-004',
        nombre: 'Leche evaporada x6',
        categoria: 'Lácteos',
        precio: 23.40,
        stock: 18,
        stockMinimo: 8,
        ubicacionId: 'U260-A1',
        unidad: 'pack',
      ),
      Producto(
        id: 'P005',
        codigo: 'NIN-005',
        nombre: 'Fideo spaghetti 500 g',
        categoria: 'Abarrotes',
        precio: 3.50,
        stock: 6,
        stockMinimo: 15,
        ubicacionId: 'U260-B3',
        unidad: 'paquete',
      ),
      Producto(
        id: 'P006',
        codigo: 'NIN-006',
        nombre: 'Detergente 2 kg',
        categoria: 'Limpieza',
        precio: 18.90,
        stock: 25,
        stockMinimo: 5,
        ubicacionId: 'U261-A1',
        unidad: 'bolsa',
      ),
      Producto(
        id: 'P007',
        codigo: 'NIN-007',
        nombre: 'Lejía 1 L',
        categoria: 'Limpieza',
        precio: 3.80,
        stock: 50,
        stockMinimo: 10,
        ubicacionId: 'U261-C2',
        unidad: 'botella',
      ),
      Producto(
        id: 'P008',
        codigo: 'NIN-008',
        nombre: 'Atún en lata 170 g',
        categoria: 'Conservas',
        precio: 6.20,
        stock: 60,
        stockMinimo: 20,
        ubicacionId: 'U260-A1',
        unidad: 'lata',
      ),
    ];
    for (final p in prods) {
      _productos[p.id] = p;
    }

    final vend = usuariosDemo[0];
    final alm = usuariosDemo[1];
    final ahora = DateTime.now();
    _crearPedido(
      cliente: 'Bodega Don Lucho',
      canal: CanalVenta.whatsapp,
      prioridad: Prioridad.alta,
      horaRecojo: ahora.add(const Duration(hours: 1)),
      vendedor: vend,
      lineas: [('P001', 3), ('P003', 4), ('P005', 5)],
      creado: ahora.subtract(const Duration(minutes: 40)),
    );
    _crearPedido(
      cliente: 'Minimarket Rosita',
      canal: CanalVenta.presencial,
      prioridad: Prioridad.media,
      horaRecojo: ahora.add(const Duration(hours: 3)),
      vendedor: vend,
      lineas: [('P002', 10), ('P007', 6)],
      creado: ahora.subtract(const Duration(minutes: 25)),
    );
    _crearPedido(
      cliente: 'Restaurante El Sabor',
      canal: CanalVenta.telefono,
      prioridad: Prioridad.baja,
      horaRecojo: ahora.add(const Duration(hours: 5)),
      vendedor: vend,
      lineas: [('P008', 12), ('P004', 2)],
      creado: ahora.subtract(const Duration(minutes: 10)),
    );
    _crearPedido(
      cliente: 'Comercial Huamán',
      canal: CanalVenta.redesSociales,
      prioridad: Prioridad.alta,
      horaRecojo: ahora.add(const Duration(minutes: 45)),
      vendedor: vend,
      lineas: [('P006', 2), ('P002', 4)],
      estado: EstadoPedido.enPreparacion,
      almacenero: alm,
      creado: ahora.subtract(const Duration(hours: 1)),
    );
    _crearPedido(
      cliente: 'Bodega La Esquina',
      canal: CanalVenta.presencial,
      prioridad: Prioridad.media,
      horaRecojo: ahora.subtract(const Duration(hours: 1)),
      vendedor: vend,
      lineas: [('P001', 1), ('P008', 6)],
      estado: EstadoPedido.despachado,
      almacenero: alm,
      recolectado: true,
      creado: ahora.subtract(const Duration(hours: 3)),
    );
    final listo = _crearPedido(
      cliente: 'Comercial Santa Rosa',
      canal: CanalVenta.whatsapp,
      prioridad: Prioridad.media,
      horaRecojo: ahora,
      vendedor: vend,
      lineas: [('P001', 2)],
      estado: EstadoPedido.preparado,
      almacenero: alm,
      recolectado: true,
      creado: ahora.subtract(const Duration(hours: 2)),
    );
    _sembrarHistorial(vend, alm, ahora);
    incidencias.add(
      Incidencia(
        id: 'INC-001',
        pedidoId: listo,
        tipo: TipoIncidencia.danado,
        descripcion: 'Empaque dañado durante la preparación.',
        reportadoPorId: alm.uid,
        reportadoPorNombre: alm.nombre,
        fecha: ahora,
      ),
    );
  }

  /// Pedidos despachados de las dos últimas semanas para que el Panel
  /// muestre los indicadores IND-01 a IND-05 en modo demo.
  void _sembrarHistorial(Usuario vend, Usuario alm, DateTime ahora) {
    final apoyo = usuariosDemo.last;
    final hoy = DateTime(ahora.year, ahora.month, ahora.day);
    const clientes = [
      'Bodega San Martín',
      'Pollería El Buen Sabor',
      'Minimarket Lucía',
      'Restaurante Doña Carmen',
      'Bodega Los Andes',
    ];
    // (días atrás, minutos de picking, almacenero, contingencia, rechazado)
    final registros = <(int, int, Usuario, bool, bool)>[
      (13, 24, alm, false, true),
      (12, 21, alm, false, false),
      (11, 19, alm, false, false),
      (10, 17, alm, false, false),
      (9, 16, alm, false, false),
      (8, 14, alm, false, false),
      (7, 13, alm, false, false),
      (6, 12, alm, false, false),
      (6, 27, apoyo, true, false),
      (5, 11, alm, false, false),
      (4, 10, alm, false, false),
      (3, 9, alm, false, false),
      (3, 22, apoyo, true, true),
      (2, 9, alm, false, false),
      (1, 8, alm, false, false),
    ];
    var n = 0;
    for (final (dias, minutos, operario, contingencia, rechazado) in registros) {
      final inicio = hoy
          .subtract(Duration(days: dias))
          .add(Duration(hours: 9, minutes: 20 * (n % 3)));
      _crearPedido(
        cliente: clientes[n % clientes.length],
        canal: CanalVenta.values[n % CanalVenta.values.length],
        prioridad: Prioridad.values[n % Prioridad.values.length],
        horaRecojo: inicio.add(const Duration(hours: 2)),
        vendedor: vend,
        lineas: [('P002', 2 + n % 3), ('P007', 1 + n % 2)],
        estado: rechazado ? EstadoPedido.rechazado : EstadoPedido.despachado,
        almacenero: operario,
        recolectado: true,
        creado: inicio.subtract(const Duration(minutes: 30)),
        inicioPicking: inicio,
        minutosPicking: minutos,
        contingencia: contingencia,
      );
      n++;
    }
    _crearReserva(
      cliente: 'Restaurante La Huerta',
      telefono: '987654321',
      canal: CanalVenta.whatsapp,
      lineas: const {'P001': 4, 'P003': 2},
      adelanto: 22.0,
      vendedor: vend,
      creada: ahora.subtract(const Duration(hours: 5)),
    );
  }
}
