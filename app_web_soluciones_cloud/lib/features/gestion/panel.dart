import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/formato.dart';
import '../../core/indicadores.dart';
import '../../core/tema.dart';
import '../../core/widgets.dart';
import '../../data/repositorios.dart';
import '../../models/modelos.dart';

String csvPedidos(List<Pedido> pedidos) {
  String celda(String s) => '"${s.replaceAll('"', '""')}"';
  return [
    ['Pedido', 'Cliente', 'Estado', 'Fecha', 'Total'],
    for (final p in pedidos)
      [
        p.codigo,
        p.cliente,
        p.estado.etiqueta,
        Formato.fechaHora(p.fechaCreacion),
        p.total?.toStringAsFixed(2) ?? '',
      ],
  ].map((fila) => fila.map(celda).join(',')).join('\r\n');
}

class Panel extends StatefulWidget {
  const Panel({super.key});
  @override
  State<Panel> createState() => _PanelState();
}

class _PanelState extends State<Panel> {
  late final _repo = context.read<NinaRepository>();
  late final _pedidos = _repo.pedidos();
  late final _incidencias = _repo.observarIncidencias();
  late final _metricas = _repo.metricas();
  late final _incidenciasKpi = _repo.observarIncidencias();
  late final Future<List<Usuario>> _usuarios = _repo.usuarios();
  late Future<List<Producto>> _productos = _repo.productos();
  int _dias = 0;

  Future<void> _recargarInventario() async {
    final consulta = _repo.productos();
    setState(() => _productos = consulta);
    try {
      await consulta;
    } catch (_) {
      // La tarjeta muestra el error de la consulta.
    }
  }

  Future<void> _copiarCsv(List<Pedido> pedidos) async {
    await Clipboard.setData(ClipboardData(text: csvPedidos(pedidos)));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Reporte copiado.')));
  }

  @override
  Widget build(BuildContext context) => StreamBuilder(
    stream: _pedidos,
    builder: (context, snap) {
      if (snap.hasError) return VistaMensaje.error(snap.error!);
      if (!snap.hasData) return const Cargando();

      final hoy = DateTime.now();
      final desde = DateTime(hoy.year, hoy.month, hoy.day - _dias + 1);
      final inicioHoy = DateTime(hoy.year, hoy.month, hoy.day);
      final finHoy = DateTime(hoy.year, hoy.month, hoy.day + 1);
      final ventasHoy = snap.requireData.where(
        (p) =>
            !p.fechaCreacion.isBefore(inicioHoy) &&
            p.fechaCreacion.isBefore(finHoy) &&
            p.estado != EstadoPedido.rechazado,
      );
      final ventasConImporte = ventasHoy.where((p) => (p.total ?? 0) > 0);
      final montoHoy = ventasConImporte.fold<double>(0, (s, p) => s + p.total!);
      final pedidos =
          snap.requireData
              .where((p) => _dias == 0 || !p.fechaCreacion.isBefore(desde))
              .toList()
            ..sort((a, b) => b.fechaCreacion.compareTo(a.fechaCreacion));
      final cantidades = <EstadoPedido, int>{};
      var duracionTotal = 0;
      var conTiempo = 0;
      for (final p in pedidos) {
        cantidades.update(p.estado, (n) => n + 1, ifAbsent: () => 1);
        final inicio = p.fechaInicioPicking;
        final fin = p.fechaFinPicking;
        if (inicio != null && fin != null && !fin.isBefore(inicio)) {
          duracionTotal += fin.difference(inicio).inSeconds;
          conTiempo++;
        }
      }

      final tema = Theme.of(context);
      final titulo = tema.textTheme.titleMedium?.copyWith(
        fontWeight: FontWeight.w700,
      );
      return Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 820),
          child: RefreshIndicator(
            onRefresh: _recargarInventario,
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  sliver: SliverList.list(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text('Período de pedidos', style: titulo),
                          ),
                          TextButton.icon(
                            icon: const Icon(Icons.copy_outlined, size: 18),
                            label: const Text('Copiar CSV'),
                            onPressed: pedidos.isEmpty
                                ? null
                                : () => _copiarCsv(pedidos),
                          ),
                        ],
                      ),
                      Wrap(
                        spacing: 6,
                        children: [
                          for (final filtro in {
                            0: 'Todo el historial',
                            1: 'Hoy',
                            7: '7 días',
                            30: '30 días',
                          }.entries)
                            ChoiceChip(
                              label: Text(filtro.value),
                              labelStyle: tema.textTheme.bodySmall,
                              labelPadding: const EdgeInsets.symmetric(
                                horizontal: 4,
                              ),
                              selected: filtro.key == _dias,
                              onSelected: (_) =>
                                  setState(() => _dias = filtro.key),
                            ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      _Metrica(
                        icono: Icons.payments_outlined,
                        color: NinaColores.exito,
                        titulo: 'Ventas del día',
                        valor: ventasHoy.isNotEmpty && ventasConImporte.isEmpty
                            ? '—'
                            : Formato.soles(montoHoy),
                        detalle: ventasHoy.length == ventasConImporte.length
                            ? '${ventasHoy.length} pedidos registrados hoy'
                            : '${ventasConImporte.length} de ${ventasHoy.length} con importe registrado',
                      ),
                      _ParDeMetricas(
                        primera: _Metrica(
                          icono: Icons.receipt_long_outlined,
                          color: NinaColores.primario,
                          valor: '${pedidos.length}',
                          titulo: 'Pedidos del período',
                        ),
                        segunda: _Metrica(
                          icono: Icons.timer_outlined,
                          color: NinaColores.info,
                          valor: conTiempo == 0
                              ? '—'
                              : (duracionTotal / conTiempo / 60)
                                    .toStringAsFixed(1),
                          unidad: conTiempo == 0 ? null : 'min',
                          titulo: 'Promedio de picking',
                          detalle: conTiempo == 0
                              ? 'Sin tiempos registrados'
                              : null,
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.only(top: 16, bottom: 8),
                        child: Text('Estado actual', style: titulo),
                      ),
                      _ParDeMetricas(
                        primera: FutureBuilder(
                          future: _productos,
                          builder: (context, v) => _Metrica(
                            icono: Icons.inventory_2_outlined,
                            color: NinaColores.primario,
                            valor: v.hasData
                                ? '${v.requireData.where((p) => p.stockBajo).length}'
                                : v.hasError
                                ? '—'
                                : '…',
                            titulo: 'Productos con stock bajo',
                            detalle: v.hasError ? 'No disponible' : null,
                          ),
                        ),
                        segunda: StreamBuilder(
                          stream: _incidencias,
                          builder: (context, v) => _Metrica(
                            icono: Icons.flag_outlined,
                            color: NinaColores.error,
                            valor: v.hasData
                                ? '${v.requireData.where((i) => i.estado != 'resuelta').length}'
                                : v.hasError
                                ? '—'
                                : '…',
                            titulo: 'Incidencias sin resolver',
                            detalle: v.hasError ? 'No disponible' : null,
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.only(top: 16, bottom: 8),
                        child: Text('Pedidos por estado', style: titulo),
                      ),
                      _Estados(cantidades: cantidades, total: pedidos.length),
                      Padding(
                        padding: const EdgeInsets.only(top: 16, bottom: 8),
                        child: Text('Productividad y calidad', style: titulo),
                      ),
                      StreamBuilder(
                        stream: _incidenciasKpi,
                        builder: (context, inc) => StreamBuilder(
                          stream: _metricas,
                          builder: (context, snapshot) => _Indicadores(
                            historial: snap.requireData,
                            periodo: pedidos,
                            incidencias: inc.data ?? const <Incidencia>[],
                            registradas:
                                snapshot.data ?? const <MetricasDiarias>[],
                            desde: _dias == 0 ? null : desde,
                            usuarios: _usuarios,
                            titulo: titulo,
                          ),
                        ),
                      ),
                      if (pedidos.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 16, bottom: 8),
                          child: Text('Detalle de pedidos', style: titulo),
                        ),
                    ],
                  ),
                ),
                if (pedidos.isNotEmpty)
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    sliver: SliverList.builder(
                      itemCount: pedidos.length,
                      itemBuilder: (context, i) {
                        final p = pedidos[i];
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Card(
                            child: ListTile(
                              title: Text(p.codigo),
                              subtitle: Text(p.cliente),
                              trailing: Text(p.estado.etiqueta),
                            ),
                          ),
                        );
                      },
                    ),
                  )
                else
                  const SliverToBoxAdapter(child: SizedBox(height: 16)),
              ],
            ),
          ),
        ),
      );
    },
  );
}

/// Pondera los días por sus horas trabajadas o por sus pedidos armados.
(double?, double?) indicadores(Iterable<MetricasDiarias> registros) {
  double? calcular(
    bool Function(MetricasDiarias) valido,
    double Function(MetricasDiarias) numerador,
    double Function(MetricasDiarias) denominador,
  ) {
    if (registros.isEmpty || !registros.every(valido)) return null;
    final total = registros.fold<double>(0, (a, m) => a + denominador(m));
    if (total == 0) return null;
    return registros.fold<double>(0, (a, m) => a + numerador(m)) / total;
  }

  final productividad = calcular(
    (m) =>
        (m.armados ?? -1) >= 0 &&
        (m.horas ?? -1) >= 0 &&
        (m.horas != 0 || m.armados == 0),
    (m) => m.armados!,
    (m) => m.horas!,
  );
  final tasa = calcular(
    (m) =>
        (m.armados ?? -1) >= 0 &&
        (m.conError ?? -1) >= 0 &&
        m.conError! <= m.armados!,
    (m) => m.conError! * 100,
    (m) => m.armados!,
  );
  return (productividad, tasa);
}

/// Indicadores del informe: IND-02 e IND-03 (productividad y calidad) e
/// IND-01, IND-04 e IND-05 (inducción, ausentismo y adopción).
class _Indicadores extends StatelessWidget {
  const _Indicadores({
    required this.historial,
    required this.periodo,
    required this.incidencias,
    required this.registradas,
    required this.desde,
    required this.usuarios,
    required this.titulo,
  });

  /// Todos los pedidos (la inducción usa el historial completo).
  final List<Pedido> historial;

  /// Pedidos del período elegido.
  final List<Pedido> periodo;
  final List<Incidencia> incidencias;

  /// Días cargados en la colección `metricas` (prevalecen si existen).
  final List<MetricasDiarias> registradas;

  /// Inicio del período, o null para todo el historial.
  final DateTime? desde;
  final Future<List<Usuario>> usuarios;
  final TextStyle? titulo;

  @override
  Widget build(BuildContext context) {
    final registros = combinarMetricas(
      metricasDesdePedidos(historial, incidencias),
      registradas,
    ).where((m) => desde == null || !m.fecha.isBefore(desde!));
    final (productividad, tasaError) = indicadores(registros);
    final ind = induccion(historial, pedidosConError(historial, incidencias));
    final ausentismo = impactoAusentismo(periodo);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _ParDeMetricas(
          primera: _Metrica(
            icono: Icons.speed_outlined,
            color: NinaColores.info,
            valor: productividad?.toStringAsFixed(1) ?? '—',
            unidad: productividad == null ? null : 'ped./h',
            titulo: 'Productividad',
            detalle: productividad == null
                ? 'Sin pedidos armados · Meta: 15 ped./h'
                : 'IND-02 · Meta: 15 ped./h',
          ),
          segunda: _Metrica(
            icono: Icons.fact_check_outlined,
            color: NinaColores.error,
            valor: tasaError?.toStringAsFixed(1) ?? '—',
            unidad: tasaError == null ? null : '%',
            titulo: 'Tasa de errores',
            detalle: tasaError == null
                ? 'Sin pedidos armados · Meta: 9 %'
                : 'IND-03 · Meta: 9 %',
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 16, bottom: 8),
          child: Text('Personal y continuidad', style: titulo),
        ),
        _ParDeMetricas(
          primera: _Metrica(
            icono: Icons.school_outlined,
            color: NinaColores.primario,
            valor: ind.semanas?.toStringAsFixed(1) ?? '—',
            unidad: ind.semanas == null ? null : 'sem.',
            titulo: 'Tiempo de inducción',
            detalle: [
              'IND-01 · Meta: 1 sem.',
              if (ind.certificados > 0) '${ind.certificados} con autonomía',
              if (ind.enInduccion > 0) '${ind.enInduccion} en inducción',
            ].join(' · '),
          ),
          segunda: _Metrica(
            icono: Icons.person_off_outlined,
            color: NinaColores.alerta,
            valor: ausentismo?.toStringAsFixed(1) ?? '—',
            unidad: ausentismo == null ? null : 'min',
            titulo: 'Impacto por ausentismo',
            detalle: ausentismo == null
                ? 'Sin pedidos en contingencia · Meta: 12.5 min'
                : 'IND-04 · Meta: 12.5 min extra',
          ),
        ),
        const SizedBox(height: 8),
        FutureBuilder(
          future: usuarios,
          builder: (context, u) {
            final valor = u.hasData ? adopcion(periodo, u.requireData) : null;
            return _Metrica(
              icono: Icons.phone_android_outlined,
              color: NinaColores.exito,
              valor:
                  valor?.toStringAsFixed(0) ??
                  (u.hasError || u.hasData ? '—' : '…'),
              unidad: valor == null ? null : '%',
              titulo: 'Adopción de la app',
              detalle: u.hasError
                  ? 'No disponible'
                  : 'IND-05 · Almaceneros que registran su picking '
                        '· Meta: 100 %',
            );
          },
        ),
      ],
    );
  }
}

class _ParDeMetricas extends StatelessWidget {
  const _ParDeMetricas({required this.primera, required this.segunda});

  final Widget primera;
  final Widget segunda;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final escala = MediaQuery.textScalerOf(context).scale(14) / 14;
      if (constraints.maxWidth < 258 * escala) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [primera, const SizedBox(height: 8), segunda],
        );
      }
      return IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: primera),
            const SizedBox(width: 8),
            Expanded(child: segunda),
          ],
        ),
      );
    },
  );
}

class _Metrica extends StatelessWidget {
  const _Metrica({
    required this.icono,
    required this.color,
    required this.valor,
    required this.titulo,
    this.unidad,
    this.detalle,
  });

  final IconData icono;
  final Color color;
  final String valor;
  final String titulo;
  final String? unidad;
  final String? detalle;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final tintado = Color.alphaBlend(
      color.withValues(alpha: .09),
      tema.colorScheme.surface,
    );
    return Semantics(
      container: true,
      label: '$titulo, $valor ${unidad ?? ''} ${detalle ?? ''}'.trim(),
      excludeSemantics: true,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(11),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 7,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: tintado,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(6),
                      child: Icon(icono, size: 16, color: color),
                    ),
                  ),
                  Text(
                    unidad == null ? valor : '$valor $unidad',
                    style: tema.textTheme.titleLarge?.copyWith(
                      color: color,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 5),
              Text(titulo, style: tema.textTheme.bodySmall),
              if (detalle != null)
                Text(
                  detalle!,
                  style: tema.textTheme.bodySmall?.copyWith(
                    color: tema.colorScheme.onSurfaceVariant,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Estados extends StatelessWidget {
  const _Estados({required this.cantidades, required this.total});

  final Map<EstadoPedido, int> cantidades;
  final int total;

  @override
  Widget build(BuildContext context) {
    if (total == 0) {
      return const Card(
        child: ListTile(title: Text('No hay pedidos en este período')),
      );
    }
    final colores = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            for (final estado in EstadoPedido.values)
              if (cantidades.containsKey(estado))
                Padding(
                  padding: const EdgeInsets.only(bottom: 9),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Expanded(child: Text(estado.etiqueta)),
                          Text('${cantidades[estado]}'),
                        ],
                      ),
                      const SizedBox(height: 4),
                      LinearProgressIndicator(
                        value: cantidades[estado]! / total,
                        minHeight: 5,
                        borderRadius: BorderRadius.circular(8),
                        color: NinaColores.estado(estado),
                        backgroundColor: colores.surfaceContainerHighest,
                        semanticsLabel: '${estado.etiqueta} del período',
                      ),
                    ],
                  ),
                ),
            if (cantidades.length != EstadoPedido.values.length)
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  '0 pedidos: ${EstadoPedido.values.where((e) => !cantidades.containsKey(e)).map((e) => e.etiqueta).join(', ')}',
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: colores.onSurfaceVariant),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
