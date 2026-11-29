import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/formato.dart';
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
  late final repo = context.read<NinaRepository>();
  late final pedidos = repo.pedidos();
  late final incidencias = repo.observarIncidencias();
  late Future<List<Producto>> productos = repo.productos();
  int dias = 0;
  @override
  Widget build(BuildContext c) => StreamBuilder(
    stream: pedidos,
    builder: (c, s) {
      if (s.hasError) return VistaMensaje.error(s.error!);
      if (!s.hasData) return const Cargando();
      final hoy = DateTime.now();
      final desde = DateTime(
        hoy.year,
        hoy.month,
        hoy.day,
      ).subtract(Duration(days: dias - 1));
      final lista =
          s.requireData
              .where((p) => dias == 0 || !p.fechaCreacion.isBefore(desde))
              .toList()
            ..sort((a, b) => b.fechaCreacion.compareTo(a.fechaCreacion));
      final tiempos = [
        for (final p in lista)
          if (p.fechaInicioPicking != null &&
              p.fechaFinPicking != null &&
              !p.fechaFinPicking!.isBefore(p.fechaInicioPicking!))
            p.fechaFinPicking!.difference(p.fechaInicioPicking!).inSeconds / 60,
      ];
      return RefreshIndicator(
        onRefresh: () async {
          setState(() => productos = repo.productos());
          await productos;
        },
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Wrap(
              spacing: 6,
              children: [
                for (final e in {
                  0: 'Todo',
                  1: 'Hoy',
                  7: '7 días',
                  30: '30 días',
                }.entries)
                  ChoiceChip(
                    label: Text(e.value),
                    selected: e.key == dias,
                    onSelected: (_) => setState(() => dias = e.key),
                  ),
              ],
            ),
            Card(
              child: ListTile(
                title: const Text('Pedidos del período'),
                trailing: Text('${lista.length}'),
              ),
            ),
            ListTile(
              title: const Text('Tiempo promedio de picking'),
              subtitle: Text(
                tiempos.isEmpty
                    ? 'Sin tiempos registrados'
                    : '${(tiempos.reduce((a, b) => a + b) / tiempos.length).toStringAsFixed(1)} min',
              ),
            ),
            FutureBuilder(
              future: productos,
              builder: (c, v) => ListTile(
                title: const Text('Productos con stock bajo'),
                trailing: Text(
                  v.hasError
                      ? 'Error'
                      : v.hasData
                      ? '${v.requireData.where((p) => p.stockBajo).length}'
                      : '…',
                ),
              ),
            ),
            StreamBuilder(
              stream: incidencias,
              builder: (c, v) => ListTile(
                title: const Text('Incidencias sin resolver'),
                trailing: Text(
                  v.hasError
                      ? 'Error'
                      : v.hasData
                      ? '${v.requireData.where((i) => i.estado != 'resuelta').length}'
                      : '…',
                ),
              ),
            ),
            for (final e in EstadoPedido.values)
              ListTile(
                title: Text(e.etiqueta),
                trailing: Text('${lista.where((p) => p.estado == e).length}'),
              ),
            OutlinedButton.icon(
              icon: const Icon(Icons.copy),
              label: const Text('Copiar reporte CSV'),
              onPressed: lista.isEmpty
                  ? null
                  : () async {
                      await Clipboard.setData(
                        ClipboardData(text: csvPedidos(lista)),
                      );
                      if (c.mounted) {
                        ScaffoldMessenger.of(c).showSnackBar(
                          const SnackBar(content: Text('Reporte copiado.')),
                        );
                      }
                    },
            ),
            for (final p in lista)
              ListTile(
                title: Text(p.codigo),
                subtitle: Text(p.cliente),
                trailing: Text(p.estado.etiqueta),
              ),
          ],
        ),
      );
    },
  );
}
