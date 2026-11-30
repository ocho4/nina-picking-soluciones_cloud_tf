import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/widgets.dart';
import '../../data/repositorios.dart';
import '../../models/modelos.dart';
import '../auth/sesion_controller.dart';
import '../incidencias/registrar_incidencia_screen.dart';
import '../ventas/pedido_detalle_screen.dart';

Future<void> ejecutar(
  BuildContext c,
  String accion,
  String detalle,
  Future<void> Function() operacion,
) async {
  if (!await confirmar(c, titulo: accion, mensaje: detalle, aceptar: accion) ||
      !c.mounted) {
    return;
  }
  try {
    await operacion();
    if (c.mounted) {
      ScaffoldMessenger.of(c)
          .showSnackBar(const SnackBar(content: Text('Cambio registrado.')));
    }
  } catch (e) {
    if (c.mounted) {
      ScaffoldMessenger.of(c)
          .showSnackBar(SnackBar(content: Text('No se pudo guardar. $e')));
    }
  }
}

void abrirPedido(BuildContext c, String id) => Navigator.of(c).push(
  MaterialPageRoute<void>(builder: (_) => PedidoDetalleScreen(pedidoId: id)),
);

class Validacion extends StatefulWidget {
  const Validacion({super.key});
  @override
  State<Validacion> createState() => _ValidacionState();
}

class _ValidacionState extends State<Validacion> {
  static const estados = [
    EstadoPedido.preparado,
    EstadoPedido.validado,
    EstadoPedido.embalado,
    EstadoPedido.despachado,
    EstadoPedido.rechazado,
  ];
  EstadoPedido seleccionado = EstadoPedido.preparado;
  late final repo = context.read<NinaRepository>();
  late final pedidos = repo.pedidosPorEstado(estados);
  @override
  Widget build(BuildContext c) => StreamBuilder(
    stream: pedidos,
    builder: (c, s) {
      if (s.hasError) return VistaMensaje.error(s.error!);
      if (!s.hasData) return const Cargando();
      final lista = s.requireData.where((p) => p.estado == seleccionado);
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Wrap(
            spacing: 6,
            children: [
              for (final e in estados)
                ChoiceChip(
                  label: Text(e.etiqueta),
                  selected: e == seleccionado,
                  onSelected: (_) => setState(() => seleccionado = e),
                ),
            ],
          ),
          if (lista.isEmpty)
            const ListTile(title: Text('No hay pedidos en este estado')),
          for (final p in lista)
            Card(
              child: Column(
                children: [
                  ListTile(
                    title: Text(p.codigo),
                    subtitle: Text(p.cliente),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => abrirPedido(c, p.id),
                  ),
                  if (p.estado == EstadoPedido.preparado ||
                      p.estado == EstadoPedido.validado ||
                      p.estado == EstadoPedido.embalado)
                    ButtonBarPedido(pedido: p, repo: repo),
                ],
              ),
            ),
        ],
      );
    },
  );
}

class ButtonBarPedido extends StatelessWidget {
  const ButtonBarPedido({super.key, required this.pedido, required this.repo});
  final Pedido pedido;
  final NinaRepository repo;
  @override
  Widget build(BuildContext c) {
    final accion = switch (pedido.estado) {
      EstadoPedido.preparado => 'Validar pedido',
      EstadoPedido.validado => 'Registrar embalaje',
      _ => 'Registrar despacho',
    };
    final u = c.read<SesionController>().usuario!;
    return OverflowBar(
      alignment: MainAxisAlignment.end,
      children: [
        if (pedido.estado == EstadoPedido.preparado)
          TextButton(
            onPressed: () async {
              List<ItemPedido>? items;
              final ok = await ejecutarConMensajes(c, () async {
                items = await repo.itemsDePedido(pedido.id).first;
              });
              if (!ok || !c.mounted) return;
              await Navigator.of(c).push<void>(
                MaterialPageRoute(
                  builder: (_) => RegistrarIncidenciaScreen(
                    pedido: pedido,
                    items: items!,
                    rechazar: true,
                  ),
                ),
              );
            },
            child: const Text('Rechazar pedido'),
          ),
        TextButton(
          onPressed: () => ejecutar(
            c,
            accion,
            'Confirmar para ${pedido.codigo} · ${pedido.cliente}.',
            () => repo.avanzarPedido(pedido.id, pedido.estado, u),
          ),
          child: Text(accion),
        ),
      ],
    );
  }
}

class Incidencias extends StatefulWidget {
  const Incidencias({super.key});
  @override
  State<Incidencias> createState() => _IncidenciasState();
}

const estadosIncidencia = {
  'abierta': 'Abierta',
  'en_revision': 'En revisión',
  'resuelta': 'Resuelta',
};

class _IncidenciasState extends State<Incidencias> {
  String filtro = 'todas';
  late final repo = context.read<NinaRepository>();
  late final flujo = repo.observarIncidencias();
  @override
  Widget build(BuildContext c) => StreamBuilder(
    stream: flujo,
    builder: (c, s) {
      if (s.hasError) return VistaMensaje.error(s.error!);
      if (!s.hasData) return const Cargando();
      final lista = s.requireData.where(
        (i) => filtro == 'todas' || i.estado == filtro,
      );
      final u = c.read<SesionController>().usuario!;
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Wrap(
            spacing: 6,
            children: [
              for (final e in {'todas': 'Todas', ...estadosIncidencia}.entries)
                ChoiceChip(
                  label: Text(e.value),
                  selected: filtro == e.key,
                  onSelected: (_) => setState(() => filtro = e.key),
                ),
            ],
          ),
          if (lista.isEmpty) const ListTile(title: Text('Sin incidencias')),
          for (final i in lista)
            Card(
              child: ExpansionTile(
                title: Text(i.tipo.etiqueta),
                subtitle: Text(estadosIncidencia[i.estado] ?? i.estado),
                children: [
                  ListTile(
                    title: Text(i.descripcion),
                    subtitle: i.reportadoPorNombre.trim().isEmpty
                        ? null
                        : Text(i.reportadoPorNombre),
                  ),
                  if (i.pedidoId.isNotEmpty)
                    TextButton(
                      onPressed: () => abrirPedido(c, i.pedidoId),
                      child: const Text('Ver pedido asociado'),
                    ),
                  if (u.rol == Rol.supervisor &&
                      ['abierta', 'en_revision'].contains(i.estado))
                    TextButton(
                      onPressed: () => ejecutar(
                        c,
                        'Actualizar incidencia',
                        'Pasará a ${estadosIncidencia[siguienteIncidencia(i.estado, u)]}.',
                        () => repo.avanzarIncidencia(i, u),
                      ),
                      child: Text(
                        i.estado == 'abierta'
                            ? 'Poner en revisión'
                            : 'Marcar como resuelta',
                      ),
                    ),
                ],
              ),
            ),
        ],
      );
    },
  );
}
