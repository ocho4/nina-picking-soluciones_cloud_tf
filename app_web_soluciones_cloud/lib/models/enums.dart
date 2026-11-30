/// Roles de usuario definidos para Nina Picking.
enum Rol {
  vendedor('vendedor', 'Vendedor'),
  almacenero('almacenero', 'Almacenero'),
  supervisor('supervisor', 'Supervisor'),
  gerente('gerente', 'Gerente');

  const Rol(this.valor, this.etiqueta);

  /// Valor guardado en Firestore.
  final String valor;
  final String etiqueta;

  static Rol? desde(String? valor) {
    for (final r in Rol.values) {
      if (r.valor == valor?.trim().toLowerCase()) return r;
    }
    return null;
  }
}

/// Ciclo de vida de un pedido.
enum EstadoPedido {
  pendiente('pendiente', 'Pendiente'),
  enPreparacion('en_preparacion', 'En preparación'),
  preparado('preparado', 'Preparado'),
  validado('validado', 'Validado'),
  embalado('embalado', 'Embalado'),
  rechazado('rechazado', 'Rechazado'),
  despachado('despachado', 'Despachado');

  const EstadoPedido(this.valor, this.etiqueta);

  final String valor;
  final String etiqueta;

  static EstadoPedido desde(String? valor) {
    for (final e in EstadoPedido.values) {
      if (e.valor == valor ||
          e.etiqueta.toLowerCase() == valor?.toLowerCase() ||
          (e == EstadoPedido.preparado && valor?.toLowerCase() == 'armado')) {
        return e;
      }
    }
    return EstadoPedido.pendiente;
  }
}

enum Prioridad {
  alta('alta', 'Alta', 0),
  media('media', 'Media', 1),
  baja('baja', 'Baja', 2);

  const Prioridad(this.valor, this.etiqueta, this.orden);

  final String valor;
  final String etiqueta;

  /// Menor número = se atiende primero.
  final int orden;

  static Prioridad desde(String? valor) {
    for (final p in Prioridad.values) {
      if (p.valor == valor) return p;
    }
    return Prioridad.media;
  }
}

enum CanalVenta {
  presencial('presencial', 'Presencial', 0),
  whatsapp('whatsapp', 'WhatsApp', 1),
  telefono('telefono', 'Teléfono', 1),
  redesSociales('redes_sociales', 'Redes sociales', 2);

  const CanalVenta(this.valor, this.etiqueta, this.orden);

  final String valor;
  final String etiqueta;

  /// Regla de priorización por canal: el cliente presencial espera en el
  /// puesto, luego teléfono y WhatsApp, y al final redes sociales.
  final int orden;

  static CanalVenta desde(String? valor) {
    for (final c in CanalVenta.values) {
      if (c.valor == valor) return c;
    }
    return CanalVenta.presencial;
  }
}

enum TipoIncidencia {
  faltante('faltante', 'Producto faltante'),
  danado('danado', 'Producto dañado'),
  incorrecto('incorrecto', 'Producto incorrecto'),
  diferenciaStock('diferencia_stock', 'Diferencia de stock');

  const TipoIncidencia(this.valor, this.etiqueta);

  final String valor;
  final String etiqueta;

  static TipoIncidencia desde(String? valor) {
    for (final t in TipoIncidencia.values) {
      if (t.valor == valor) return t;
    }
    return TipoIncidencia.faltante;
  }
}

/// Ciclo de vida de una reserva (apartado de 48 horas).
enum EstadoReserva {
  activa('activa', 'Activa'),
  vencida('vencida', 'Vencida'),
  convertida('convertida', 'Convertida en pedido'),
  liberada('liberada', 'Liberada');

  const EstadoReserva(this.valor, this.etiqueta);

  final String valor;
  final String etiqueta;

  static EstadoReserva desde(String? valor) {
    for (final e in EstadoReserva.values) {
      if (e.valor == valor) return e;
    }
    return EstadoReserva.activa;
  }
}
