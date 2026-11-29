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

  bool get stockBajo => stock <= stockMinimo;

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
  );

  Producto copyWith({int? stock}) => Producto(
    id: id,
    codigo: codigo,
    nombre: nombre,
    categoria: categoria,
    precio: precio,
    stock: stock ?? this.stock,
    stockMinimo: stockMinimo,
    ubicacionId: ubicacionId,
    unidad: unidad,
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
  );

  Pedido copyWith({
    EstadoPedido? estado,
    String? almaceneroId,
    String? almaceneroNombre,
    DateTime? fechaInicioPicking,
    DateTime? fechaFinPicking,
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
  );

  /// Orden para picking: primero prioridad, luego hora de recojo.
  static int compararParaPicking(Pedido a, Pedido b) {
    final p = a.prioridad.orden.compareTo(b.prioridad.orden);
    if (p != 0) return p;
    return a.horaRecojo.compareTo(b.horaRecojo);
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
