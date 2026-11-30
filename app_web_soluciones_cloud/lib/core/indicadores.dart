import '../models/modelos.dart';

/// Metas de los indicadores definidos en el informe (fichas IND-01 a IND-05).
class Metas {
  Metas._();

  /// IND-01: semanas para que un almacenero nuevo trabaje sin apoyo.
  static const double induccionSemanas = 1;

  /// IND-02: pedidos armados por hora de despacho.
  static const double productividad = 15;

  /// IND-03: porcentaje máximo de pedidos con error.
  static const double tasaErrores = 9;

  /// IND-04: minutos adicionales máximos por pedido en contingencia.
  static const double ausentismoMinutos = 12.5;

  /// IND-05: porcentaje de almaceneros que registran su trabajo en la app.
  static const double adopcion = 100;

  /// Pedidos seguidos sin error que certifican la autonomía (IND-01).
  static const int pedidosAutonomia = 10;
}

/// Pedido armado: tiene inicio y fin de picking registrados.
bool pedidoArmado(Pedido p) => p.minutosPicking != null;

/// Pedidos con error de picking: rechazados en la validación o con una
/// incidencia de producto incorrecto.
Set<String> pedidosConError(
  Iterable<Pedido> pedidos,
  Iterable<Incidencia> incidencias,
) => {
  for (final p in pedidos)
    if (p.estado == EstadoPedido.rechazado) p.id,
  for (final i in incidencias)
    if (i.tipo == TipoIncidencia.incorrecto && i.pedidoId.isNotEmpty)
      i.pedidoId,
};

DateTime _dia(DateTime d) {
  final l = d.toLocal();
  return DateTime(l.year, l.month, l.day);
}

/// Horas de despacho del día: para cada almacenero, desde su primer inicio
/// hasta su último fin de picking.
double _horasDespacho(Iterable<Pedido> pedidos) {
  final turnos = <String, (DateTime, DateTime)>{};
  for (final p in pedidos) {
    final inicio = p.fechaInicioPicking!;
    final fin = p.fechaFinPicking!;
    final clave = p.almaceneroId ?? '';
    final previo = turnos[clave];
    turnos[clave] = previo == null
        ? (inicio, fin)
        : (
            inicio.isBefore(previo.$1) ? inicio : previo.$1,
            fin.isAfter(previo.$2) ? fin : previo.$2,
          );
  }
  return turnos.values.fold<double>(
    0,
    (s, t) => s + t.$2.difference(t.$1).inSeconds / 3600,
  );
}

/// Calcula las métricas diarias (IND-02 e IND-03) con los pedidos armados y
/// las incidencias registradas en la app.
List<MetricasDiarias> metricasDesdePedidos(
  Iterable<Pedido> pedidos,
  Iterable<Incidencia> incidencias,
) {
  final errores = pedidosConError(pedidos, incidencias);
  final porDia = <DateTime, List<Pedido>>{};
  for (final p in pedidos.where(pedidoArmado)) {
    porDia.putIfAbsent(_dia(p.fechaFinPicking!), () => []).add(p);
  }
  return [
    for (final e in porDia.entries)
      MetricasDiarias(
        e.key,
        e.value.length.toDouble(),
        _horasDespacho(e.value),
        e.value.where((p) => errores.contains(p.id)).length.toDouble(),
      ),
  ]..sort((a, b) => a.fecha.compareTo(b.fecha));
}

/// Une las métricas calculadas con las cargadas en `metricas/{AAAA-MM-DD}`.
/// Si un día tiene ambos datos, prevalece el registro cargado.
List<MetricasDiarias> combinarMetricas(
  Iterable<MetricasDiarias> calculadas,
  Iterable<MetricasDiarias> registradas,
) {
  final porDia = {for (final m in calculadas) _dia(m.fecha): m};
  for (final m in registradas) {
    porDia[_dia(m.fecha)] = MetricasDiarias(
      _dia(m.fecha),
      m.armados,
      m.horas,
      m.conError,
    );
  }
  return porDia.values.toList()..sort((a, b) => a.fecha.compareTo(b.fecha));
}

/// Resultado del indicador de inducción (IND-01).
class ResultadoInduccion {
  const ResultadoInduccion(this.semanas, this.certificados, this.enInduccion);

  /// Promedio de semanas de los almaceneros que ya trabajan sin apoyo.
  final double? semanas;
  final int certificados;
  final int enInduccion;
}

/// IND-01: semanas desde el primer picking de cada almacenero hasta que
/// completa [requeridos] pedidos seguidos sin error.
ResultadoInduccion induccion(
  Iterable<Pedido> pedidos,
  Set<String> errores, {
  int requeridos = Metas.pedidosAutonomia,
}) {
  final porOperario = <String, List<Pedido>>{};
  for (final p in pedidos.where(pedidoArmado)) {
    final id = p.almaceneroId;
    if (id == null || id.isEmpty) continue;
    porOperario.putIfAbsent(id, () => []).add(p);
  }
  final semanas = <double>[];
  var enInduccion = 0;
  for (final lista in porOperario.values) {
    lista.sort((a, b) => a.fechaFinPicking!.compareTo(b.fechaFinPicking!));
    final inicio = lista.first.fechaInicioPicking!;
    var racha = 0;
    DateTime? autonomia;
    for (final p in lista) {
      racha = errores.contains(p.id) ? 0 : racha + 1;
      if (racha >= requeridos) {
        autonomia = p.fechaFinPicking;
        break;
      }
    }
    if (autonomia == null) {
      enInduccion++;
    } else {
      semanas.add(autonomia.difference(inicio).inHours / (24 * 7));
    }
  }
  return ResultadoInduccion(
    semanas.isEmpty ? null : semanas.reduce((a, b) => a + b) / semanas.length,
    semanas.length,
    enInduccion,
  );
}

/// IND-04: minutos adicionales por pedido atendido en contingencia frente al
/// promedio de los pedidos atendidos por el personal habitual.
double? impactoAusentismo(Iterable<Pedido> pedidos) {
  double? promedio(Iterable<Pedido> lista) {
    final minutos = lista.map((p) => p.minutosPicking).whereType<double>();
    if (minutos.isEmpty) return null;
    return minutos.reduce((a, b) => a + b) / minutos.length;
  }

  final contingencia = promedio(pedidos.where((p) => p.contingencia));
  final habitual = promedio(pedidos.where((p) => !p.contingencia));
  if (contingencia == null || habitual == null) return null;
  final extra = contingencia - habitual;
  return extra < 0 ? 0 : extra;
}

/// IND-05: porcentaje de almaceneros activos que registraron al menos un
/// picking en la app durante el período.
double? adopcion(Iterable<Pedido> pedidos, Iterable<Usuario> usuarios) {
  final operarios = {
    for (final u in usuarios)
      if (u.activo && u.rol == Rol.almacenero) u.uid,
  };
  if (operarios.isEmpty) return null;
  final conRegistro = {
    for (final p in pedidos)
      if (p.fechaInicioPicking != null && operarios.contains(p.almaceneroId))
        p.almaceneroId!,
  };
  return conRegistro.length * 100 / operarios.length;
}
