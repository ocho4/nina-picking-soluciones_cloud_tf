import 'enums.dart';

export 'enums.dart';

/// Convierte un valor de Firestore (Timestamp), DateTime, ISO String o
/// milisegundos a DateTime.
DateTime? leerFecha(dynamic valor) {
  if (valor == null) return null;
  if (valor is DateTime) return valor;
  if (valor is String) return DateTime.tryParse(valor);
  if (valor is int) return DateTime.fromMillisecondsSinceEpoch(valor);
  try {
    // Timestamp de cloud_firestore.
    return (valor as dynamic).toDate() as DateTime;
  } catch (_) {
    return null;
  }
}

int _entero(dynamic v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;
double? _decimal(dynamic v) => v is num ? v.toDouble() : double.tryParse('$v');

/// Lee un mapa `productoId → cantidad` guardado en el pedido o la reserva.
Map<String, int> _resumen(dynamic v) => v is Map
    ? {for (final e in v.entries) '${e.key}': _entero(e.value)}
    : const {};

DateTime _fechaPedido(Map<String, dynamic> m) =>
    (leerFecha(m['fechaCreacion'] ?? m['creadoEn']) ??
            DateTime.fromMillisecondsSinceEpoch(0))
        .toLocal();

DateTime _recojoPedido(Map<String, dynamic> m) {
  final recojo = m['horaRecojo'];
  final fechaCompleta = leerFecha(recojo);
  if (fechaCompleta != null) return fechaCompleta.toLocal();
  final dia = _fechaPedido(m);
  final hora = recojo is String
      ? RegExp(r'^([01]?\d|2[0-3]):([0-5]\d)$').firstMatch(recojo)
      : null;
  if (hora == null) return dia;
  return DateTime(
    dia.year,
    dia.month,
    dia.day,
    int.parse(hora[1]!),
    int.parse(hora[2]!),
  );
}

class Usuario {
  const Usuario({
    required this.uid,
    required this.nombre,
    required this.correo,
    required this.rol,
    this.activo = true,
  });

  final String uid;
  final String nombre;
  final String correo;
  final Rol rol;
  final bool activo;

  /// Devuelve null si el documento no tiene un rol válido.
  static Usuario? fromMap(String uid, Map<String, dynamic> m) {
    final rol = Rol.desde(m['rol'] as String?);
    if (rol == null) return null;
    return Usuario(
      uid: uid,
      nombre: (m['nombre'] ?? '') as String,
      correo: (m['correo'] ?? '') as String,
      rol: rol,
      activo: (m['activo'] ?? true) as bool,
    );
  }
}

class Ubicacion {
  const Ubicacion({
    required this.id,
    required this.puesto,
    required this.zona,
    required this.estante,
    required this.nivel,
  });

  final String id;
  final String puesto;
  final String zona;
  final String estante;
  final String nivel;

  String get nombreZona =>
      zona.trim().replaceFirst(RegExp(r'^zona\s+', caseSensitive: false), '');

  String get descripcion =>
      'Puesto $puesto · Zona $nombreZona · Estante $estante · Nivel $nivel';

  /// Clave para ordenar la ruta de picking (puesto → zona → estante → nivel).
  String get claveRuta =>
      '$puesto|$zona|${estante.padLeft(3, '0')}|${nivel.padLeft(3, '0')}';

  factory Ubicacion.fromMap(String id, Map<String, dynamic> m) => Ubicacion(
    id: id,
    puesto: '${m['puesto'] ?? ''}',
    zona: '${m['zona'] ?? ''}',
    estante: '${m['estante'] ?? ''}',
    nivel: '${m['nivel'] ?? ''}',
  );

  Map<String, dynamic> toMap() => {
    'puesto': puesto,
    'zona': zona,
    'estante': estante,
    'nivel': nivel,
  };
}

class Producto {
  const Producto({
    required this.id,
    required this.codigo,
    required this.nombre,
    required this.categoria,
    required this.precio,
    required this.stock,
    required this.stockMinimo,
    required this.ubicacionId,
    this.unidad = 'und',
    this.stockReservado = 0,
  });

  final String id;
  final String codigo;
  final String nombre;
  final String categoria;
  final double? precio;
  final int stock;
  final int stockMinimo;
  final String ubicacionId;
  final String unidad;

  /// Unidades apartadas por reservas activas (no se pueden vender).
  final int stockReservado;

  /// Stock que se puede comprometer en pedidos y reservas nuevas.
  int get disponible {
    final libre = stock - stockReservado;
    return libre < 0 ? 0 : libre;
  }

  bool get stockBajo => disponible <= stockMinimo;

  Map<String, dynamic> toMap() => {
    'nombre': nombre,
    'codigo': codigo,
    'categoria': categoria,
    'precio': precio,
    'stockMinimo': stockMinimo,
    'ubicacionId': ubicacionId,
    'unidad': unidad,
  };

  factory Producto.fromMap(String id, Map<String, dynamic> m) => Producto(
    id: id,
    codigo: '${m['codigo'] ?? ''}',
    nombre: '${m['nombre'] ?? ''}',
    categoria: '${m['categoria'] ?? ''}',
    precio: _decimal(m['precio']),
    stock: _entero(m['stock']),
    stockMinimo: _entero(m['stockMinimo']),
    ubicacionId: '${m['ubicacionId'] ?? ''}',
    unidad: '${m['unidad'] ?? 'und'}',
    stockReservado: _entero(m['stockReservado']),
  );

  Producto copyWith({int? stock, int? stockReservado}) => Producto(
    id: id,
    codigo: codigo,
    nombre: nombre,
    categoria: categoria,
    precio: precio,
    stock: stock ?? this.stock,
    stockMinimo: stockMinimo,
    ubicacionId: ubicacionId,
    unidad: unidad,
    stockReservado: stockReservado ?? this.stockReservado,
  );
}

class MetricasDiarias {
  const MetricasDiarias(this.fecha, this.armados, this.horas, this.conError);

  final DateTime fecha;
  final double? armados;
  final double? horas;
  final double? conError;
}

class Pedido {
  const Pedido({
    required this.id,
    required this.codigo,
    required this.cliente,
    required this.canal,
    required this.prioridad,
    required this.horaRecojo,
    required this.estado,
    required this.vendedorId,
    required this.vendedorNombre,
    required this.total,
    required this.cantidadItems,
    required this.fechaCreacion,
    this.telefonoCliente,
    this.observaciones,
    this.almaceneroId,
    this.almaceneroNombre,
    this.fechaInicioPicking,
    this.fechaFinPicking,
    this.resumenItems = const {},
    this.contingencia = false,
    this.reservaId,
  });

  final String id;
  final String codigo;
  final String cliente;
  final String? telefonoCliente;
  final CanalVenta canal;
  final Prioridad prioridad;
  final DateTime horaRecojo;
  final EstadoPedido estado;
  final String vendedorId;
  final String vendedorNombre;
  final String? almaceneroId;
  final String? almaceneroNombre;
  final double? total;
  final int? cantidadItems;
  final DateTime fechaCreacion;
  final DateTime? fechaInicioPicking;
  final DateTime? fechaFinPicking;
  final String? observaciones;

  /// `productoId → cantidad` solicitada. Permite evaluar el stock al priorizar
  /// sin leer los ítems de cada pedido.
  final Map<String, int> resumenItems;

  /// true si lo preparó personal de reemplazo por ausencia (IND-04).
  final bool contingencia;

  /// Reserva de origen, si el pedido nació de un apartado.
  final String? reservaId;

  /// Duración del picking en minutos, si se registraron inicio y fin.
  double? get minutosPicking {
    final inicio = fechaInicioPicking;
    final fin = fechaFinPicking;
    if (inicio == null || fin == null || fin.isBefore(inicio)) return null;
    return fin.difference(inicio).inSeconds / 60;
  }

  /// true si hay stock para todo el pedido; null si no se puede saber.
  bool? stockSuficiente(Map<String, int> stockPorProducto) {
    if (resumenItems.isEmpty) return null;
    for (final e in resumenItems.entries) {
      final stock = stockPorProducto[e.key];
      if (stock == null) return null;
      if (stock < e.value) return false;
    }
    return true;
  }

  factory Pedido.fromMap(String id, Map<String, dynamic> m) => Pedido(
    id: id,
    codigo: '${m['codigo'] ?? id}',
    cliente: '${m['cliente'] ?? ''}',
    telefonoCliente: m['telefonoCliente'] as String?,
    canal: CanalVenta.desde(m['canal'] as String?),
    prioridad: Prioridad.desde(m['prioridad'] as String?),
    horaRecojo: _recojoPedido(m),
    estado: EstadoPedido.desde(m['estado'] as String?),
    vendedorId: '${(m['vendedorId'] ?? m['vendedorUid']) ?? ''}',
    vendedorNombre: '${m['vendedorNombre'] ?? ''}',
    almaceneroId: (m['almaceneroId'] ?? m['operarioUid']) as String?,
    almaceneroNombre: m['almaceneroNombre'] as String?,
    total: _decimal(m['total']),
    cantidadItems: m['cantidadItems'] == null
        ? null
        : _entero(m['cantidadItems']),
    fechaCreacion: _fechaPedido(m),
    fechaInicioPicking: leerFecha(
      m['fechaInicioPicking'] ?? m['inicioPicking'],
    ),
    fechaFinPicking: leerFecha(m['fechaFinPicking'] ?? m['finPicking']),
    observaciones: m['observaciones'] as String?,
    resumenItems: _resumen(m['resumenItems']),
    contingencia: m['contingencia'] == true,
    reservaId: m['reservaId'] as String?,
  );

  Pedido copyWith({
    EstadoPedido? estado,
    String? almaceneroId,
    String? almaceneroNombre,
    DateTime? fechaInicioPicking,
    DateTime? fechaFinPicking,
    bool? contingencia,
  }) => Pedido(
    id: id,
    codigo: codigo,
    cliente: cliente,
    telefonoCliente: telefonoCliente,
    canal: canal,
    prioridad: prioridad,
    horaRecojo: horaRecojo,
    estado: estado ?? this.estado,
    vendedorId: vendedorId,
    vendedorNombre: vendedorNombre,
    almaceneroId: almaceneroId ?? this.almaceneroId,
    almaceneroNombre: almaceneroNombre ?? this.almaceneroNombre,
    total: total,
    cantidadItems: cantidadItems,
    fechaCreacion: fechaCreacion,
    fechaInicioPicking: fechaInicioPicking ?? this.fechaInicioPicking,
    fechaFinPicking: fechaFinPicking ?? this.fechaFinPicking,
    observaciones: observaciones,
    resumenItems: resumenItems,
    contingencia: contingencia ?? this.contingencia,
    reservaId: reservaId,
  );

  /// Orden para picking sin datos de stock (ver [Priorizacion]).
  static int compararParaPicking(Pedido a, Pedido b) =>
      Priorizacion.comparar(a, b);
}

/// Reglas de priorización operativa (BN-02 / SN-02 del informe):
/// 1. Pedidos con stock suficiente antes que los que tienen faltantes.
/// 2. Urgencia (prioridad alta, media, baja).
/// 3. Hora de recojo, en bloques de 30 minutos.
/// 4. Canal: presencial → teléfono/WhatsApp → redes sociales.
/// 5. Hora de recojo exacta y, al final, el pedido más antiguo.
class Priorizacion {
  Priorizacion._();

  static const bloqueRecojo = Duration(minutes: 30);

  static int _bloque(DateTime d) =>
      d.millisecondsSinceEpoch ~/ bloqueRecojo.inMilliseconds;

  static int comparar(Pedido a, Pedido b, {bool? stockA, bool? stockB}) {
    // Sin dato de stock se asume disponible (se valida al registrar).
    final sa = stockA == false ? 1 : 0;
    final sb = stockB == false ? 1 : 0;
    for (final r in [
      sa.compareTo(sb),
      a.prioridad.orden.compareTo(b.prioridad.orden),
      _bloque(a.horaRecojo).compareTo(_bloque(b.horaRecojo)),
      a.canal.orden.compareTo(b.canal.orden),
      a.horaRecojo.compareTo(b.horaRecojo),
      a.fechaCreacion.compareTo(b.fechaCreacion),
    ]) {
      if (r != 0) return r;
    }
    return 0;
  }

  /// Ordena [pedidos] usando el stock actual de cada producto.
  static List<Pedido> ordenar(
    Iterable<Pedido> pedidos,
    Map<String, int> stockPorProducto,
  ) {
    final stock = {for (final p in pedidos) p.id: p.stockSuficiente(stockPorProducto)};
    return pedidos.toList()
      ..sort((a, b) => comparar(a, b, stockA: stock[a.id], stockB: stock[b.id]));
  }
}

class ItemPedido {
  const ItemPedido({
    required this.id,
    required this.pedidoId,
    required this.productoId,
    required this.codigoProducto,
    required this.nombreProducto,
    required this.cantidadSolicitada,
    required this.cantidadRecolectada,
    required this.precioUnitario,
    required this.ubicacionId,
  });

  final String id;
  final String pedidoId;
  final String productoId;
  final String codigoProducto;
  final String nombreProducto;
  final int cantidadSolicitada;
  final int cantidadRecolectada;
  final double? precioUnitario;
  final String ubicacionId;

  int get cantidadPendiente => cantidadSolicitada - cantidadRecolectada;
  bool get completo => cantidadRecolectada >= cantidadSolicitada;
  double? get subtotal =>
      precioUnitario == null ? null : cantidadSolicitada * precioUnitario!;

  factory ItemPedido.fromMap(
    String id,
    Map<String, dynamic> m, {
    Producto? producto,
  }) => ItemPedido(
    id: id,
    pedidoId: '${m['pedidoId'] ?? ''}',
    productoId: '${m['productoId'] ?? ''}',
    codigoProducto: '${m['codigoProducto'] ?? producto?.codigo ?? ''}',
    nombreProducto:
        '${m['nombreProducto'] ?? producto?.nombre ?? m['productoId'] ?? ''}',
    cantidadSolicitada: _entero((m['cantidadSolicitada'] ?? m['cantidad'])),
    cantidadRecolectada: _entero(m['cantidadRecolectada']),
    precioUnitario: _decimal(m['precioUnitario']),
    ubicacionId:
        '${m['ubicacionId'] ?? producto?.ubicacionId ?? m['ubicacionCodigo'] ?? ''}',
  );

  ItemPedido copyWith({int? cantidadRecolectada}) => ItemPedido(
    id: id,
    pedidoId: pedidoId,
    productoId: productoId,
    codigoProducto: codigoProducto,
    nombreProducto: nombreProducto,
    cantidadSolicitada: cantidadSolicitada,
    cantidadRecolectada: cantidadRecolectada ?? this.cantidadRecolectada,
    precioUnitario: precioUnitario,
    ubicacionId: ubicacionId,
  );
}

class Incidencia {
  const Incidencia({
    required this.id,
    required this.pedidoId,
    required this.tipo,
    required this.descripcion,
    required this.reportadoPorId,
    required this.reportadoPorNombre,
    required this.fecha,
    this.productoId,
    this.nombreProducto,
    this.estado = 'abierta',
  });

  final String id;
  final String pedidoId;
  final String? productoId;
  final String? nombreProducto;
  final TipoIncidencia tipo;
  final String descripcion;
  final String estado;
  final String reportadoPorId;
  final String reportadoPorNombre;
  final DateTime fecha;

  factory Incidencia.fromMap(String id, Map<String, dynamic> m) => Incidencia(
    id: id,
    pedidoId: '${m['pedidoId'] ?? ''}',
    productoId: m['productoId'] as String?,
    nombreProducto: m['nombreProducto'] as String?,
    tipo: TipoIncidencia.desde(m['tipo'] as String?),
    descripcion: '${m['descripcion'] ?? ''}',
    estado: '${m['estado'] ?? 'abierta'}'
        .trim()
        .toLowerCase()
        .replaceAll(' ', '_')
        .replaceAll('ó', 'o'),
    reportadoPorId: '${m['reportadoPor'] ?? m['reportadoPorId'] ?? ''}',
    reportadoPorNombre: '${m['reportadoPorNombre'] ?? ''}',
    fecha: leerFecha(m['fecha']) ?? DateTime.fromMillisecondsSinceEpoch(0),
  );
  Map<String, dynamic> toMap() => {
    'pedidoId': pedidoId,
    'productoId': productoId,
    'nombreProducto': nombreProducto,
    'tipo': tipo.valor,
    'descripcion': descripcion,
    'estado': estado,
    'reportadoPorId': reportadoPorId,
    'reportadoPorNombre': reportadoPorNombre,
  };
}

/// Línea de un pedido nuevo (antes de guardarlo).
class LineaPedido {
  LineaPedido({required this.producto, required this.cantidad});

  final Producto producto;
  int cantidad;

  double? get subtotal {
    final precio = producto.precio;
    return precio == null ? null : precio * cantidad;
  }
}

/// Datos que el vendedor ingresa para registrar un pedido.
class NuevoPedido {
  const NuevoPedido({
    required this.cliente,
    required this.canal,
    required this.prioridad,
    required this.horaRecojo,
    required this.lineas,
    this.telefonoCliente,
    this.observaciones,
  });

  final String cliente;
  final String? telefonoCliente;
  final CanalVenta canal;
  final Prioridad prioridad;
  final DateTime horaRecojo;
  final List<LineaPedido> lineas;
  final String? observaciones;

  double? get total => calcularTotal(lineas);

  static double? calcularTotal(Iterable<LineaPedido> lineas) {
    var total = 0.0;
    for (final linea in lineas) {
      final subtotal = linea.subtotal;
      if (subtotal == null) return null;
      total += subtotal;
    }
    return total;
  }

  Map<String, dynamic> toPayload() => {
    'cliente': cliente,
    'telefonoCliente': telefonoCliente,
    'canal': canal.valor,
    'prioridad': prioridad.valor,
    'horaRecojo': horaRecojo.toUtc().toIso8601String(),
    'observaciones': observaciones,
    'items': [
      for (final l in lineas)
        {'productoId': l.producto.id, 'cantidad': l.cantidad},
    ],
  };
}

/// Apartado de productos por un máximo de 48 horas con un adelanto mínimo
/// del 20 % (proceso G-10 / módulo A8 del informe).
class Reserva {
  const Reserva({
    required this.id,
    required this.codigo,
    required this.cliente,
    required this.canal,
    required this.lineas,
    required this.total,
    required this.adelanto,
    required this.estado,
    required this.vendedorId,
    required this.vendedorNombre,
    required this.fechaCreacion,
    required this.venceEn,
    this.telefonoCliente,
    this.pedidoId,
  });

  static const duracion = Duration(hours: 48);
  static const adelantoMinimo = 0.20;

  final String id;
  final String codigo;
  final String cliente;
  final String? telefonoCliente;
  final CanalVenta canal;

  /// `productoId → cantidad` apartada.
  final Map<String, int> lineas;
  final double total;
  final double adelanto;
  final EstadoReserva estado;
  final String vendedorId;
  final String vendedorNombre;
  final DateTime fechaCreacion;
  final DateTime venceEn;
  final String? pedidoId;

  /// Estado considerando el plazo: una reserva activa pasado el plazo
  /// figura como vencida hasta que se libere su stock.
  EstadoReserva estadoEn(DateTime ahora) =>
      estado == EstadoReserva.activa && !ahora.isBefore(venceEn)
      ? EstadoReserva.vencida
      : estado;

  bool get abierta => estado == EstadoReserva.activa;

  double get saldo => adelanto >= total ? 0 : total - adelanto;

  factory Reserva.fromMap(String id, Map<String, dynamic> m) {
    final creada =
        (leerFecha(m['fechaCreacion']) ?? DateTime.fromMillisecondsSinceEpoch(0))
            .toLocal();
    return Reserva(
      id: id,
      codigo: '${m['codigo'] ?? id}',
      cliente: '${m['cliente'] ?? ''}',
      telefonoCliente: m['telefonoCliente'] as String?,
      canal: CanalVenta.desde(m['canal'] as String?),
      lineas: _resumen(m['lineas']),
      total: _decimal(m['total']) ?? 0,
      adelanto: _decimal(m['adelanto']) ?? 0,
      estado: EstadoReserva.desde(m['estado'] as String?),
      vendedorId: '${m['vendedorUid'] ?? m['vendedorId'] ?? ''}',
      vendedorNombre: '${m['vendedorNombre'] ?? ''}',
      fechaCreacion: creada,
      venceEn: (leerFecha(m['venceEn']) ?? creada.add(duracion)).toLocal(),
      pedidoId: m['pedidoId'] as String?,
    );
  }

  Reserva copyWith({EstadoReserva? estado, String? pedidoId}) => Reserva(
    id: id,
    codigo: codigo,
    cliente: cliente,
    telefonoCliente: telefonoCliente,
    canal: canal,
    lineas: lineas,
    total: total,
    adelanto: adelanto,
    estado: estado ?? this.estado,
    vendedorId: vendedorId,
    vendedorNombre: vendedorNombre,
    fechaCreacion: fechaCreacion,
    venceEn: venceEn,
    pedidoId: pedidoId ?? this.pedidoId,
  );
}

/// Datos que el vendedor ingresa para registrar una reserva.
class NuevaReserva {
  const NuevaReserva({
    required this.cliente,
    required this.canal,
    required this.lineas,
    required this.adelanto,
    this.telefonoCliente,
  });

  final String cliente;
  final String? telefonoCliente;
  final CanalVenta canal;
  final List<LineaPedido> lineas;
  final double adelanto;

  double? get total => NuevoPedido.calcularTotal(lineas);
}
