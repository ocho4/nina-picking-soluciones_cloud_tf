import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/formato.dart';
import '../../core/permisos.dart';
import '../../core/tema.dart';
import '../../core/widgets.dart';
import '../../data/repositorios.dart';
import '../../models/modelos.dart';
import '../auth/sesion_controller.dart';
import 'picking_detalle_screen.dart';

/// Pedidos pendientes de preparación, ordenados con las reglas de
/// [Priorizacion]: stock disponible, urgencia, hora de recojo y canal.
class PickingListaScreen extends StatefulWidget {
  const PickingListaScreen({super.key});

  @override
  State<PickingListaScreen> createState() => _PickingListaScreenState();
}

class _PickingListaScreenState extends State<PickingListaScreen> {
  late Stream<List<Pedido>> _stream;
  late final Stream<List<Producto>> _productos =
      context.read<NinaRepository>().observarProductos();

  @override
  void initState() {
    super.initState();
    _stream = context
        .read<NinaRepository>()
        .pedidosPorEstado(const [EstadoPedido.pendiente, EstadoPedido.enPreparacion]);
  }

  void _recargar() => setState(() {
        _stream = context
            .read<NinaRepository>()
            .pedidosPorEstado(const [EstadoPedido.pendiente, EstadoPedido.enPreparacion]);
      });

  void _abrir(Pedido p) => Navigator.push(
      context, MaterialPageRoute(builder: (_) => PickingDetalleScreen(pedidoId: p.id)));

  Future<void> _tomar(Pedido p) async {
    final contingencia = await showDialog<bool>(
      context: context,
      builder: (_) => _DialogoTomar(pedido: p),
    );
    if (contingencia == null || !mounted) return;
    final usuario = context.read<SesionController>().usuario!;
    final exito = await ejecutarConMensajes(
      context,
      () => context
          .read<NinaRepository>()
          .tomarPedido(p.id, usuario, contingencia: contingencia),
      exito: 'Pedido ${p.codigo} asignado. ¡Empieza la recolección!',
    );
    if (exito && mounted) _abrir(p);
  }

  @override
  Widget build(BuildContext context) {
    final usuario = context.watch<SesionController>().usuario!;
    final esAlmacenero = Permisos.hacerPicking(usuario.rol);

    return DefaultTabController(
      length: 2,
      child: Column(children: [
        Material(
          color: Colors.white,
          child: TabBar(tabs: [
            const Tab(text: 'Por preparar'),
            Tab(text: esAlmacenero ? 'Mis pedidos' : 'En preparación'),
          ]),
        ),
        Expanded(
          child: StreamBuilder<List<Pedido>>(
            stream: _stream,
            builder: (context, snap) {
              if (snap.hasError) return VistaMensaje.error(snap.error!, onReintentar: _recargar);
              if (!snap.hasData) return const Cargando();
              return StreamBuilder<List<Producto>>(
                stream: _productos,
                builder: (context, prod) {
              // Sin catálogo todavía se usa el orden sin stock.
              final stock = {
                for (final x in prod.data ?? const <Producto>[]) x.id: x.stock,
              };
              final todos = Priorizacion.ordenar(snap.data!, stock);
              final pendientes = todos.where((p) => p.estado == EstadoPedido.pendiente).toList();
              final enCurso = todos
                  .where((p) =>
                      p.estado == EstadoPedido.enPreparacion &&
                      (!esAlmacenero || p.almaceneroId == usuario.uid))
                  .toList();
              return TabBarView(children: [
                _lista(
                  pendientes,
                  stock: stock,
                  vacio: 'No hay pedidos pendientes de preparación',
                  accion: esAlmacenero ? ('Tomar pedido', _tomar) : null,
                ),
                _lista(
                  enCurso,
                  // Ya se descontó lo recolectado: no se evalúa faltante.
                  stock: const {},
                  vacio: esAlmacenero ? 'No tienes pedidos en preparación' : 'Ningún pedido en preparación',
                  accion: ('Continuar', _abrir),
                ),
              ]);
                },
              );
            },
          ),
        ),
      ]),
    );
  }

  Widget _lista(List<Pedido> pedidos,
      {required String vacio,
      required Map<String, int> stock,
      (String, void Function(Pedido))? accion}) {
    if (pedidos.isEmpty) {
      return VistaMensaje(icono: Icons.inbox_outlined, titulo: vacio);
    }
    return AnchoMaximo(
      child: ListView.separated(
        padding: const EdgeInsets.all(12),
        itemCount: pedidos.length,
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (_, i) => _TarjetaPicking(
          pedido: pedidos[i],
          posicion: i + 1,
          stockSuficiente: pedidos[i].stockSuficiente(stock),
          accion: accion,
          onTap: () => _abrir(pedidos[i]),
        ),
      ),
    );
  }
}

class _TarjetaPicking extends StatelessWidget {
  const _TarjetaPicking({
    required this.pedido,
    required this.posicion,
    required this.onTap,
    this.accion,
    this.stockSuficiente,
  });

  final Pedido pedido;
  final int posicion;
  final bool? stockSuficiente;
  final VoidCallback onTap;
  final (String, void Function(Pedido))? accion;

  @override
  Widget build(BuildContext context) {
    final p = pedido;
    final color = NinaColores.prioridad(p.prioridad);
    final minutos = p.horaRecojo.difference(DateTime.now()).inMinutes;
    final urgente = minutos < 60;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Container(width: 6, color: color),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    CircleAvatar(
                      radius: 13,
                      backgroundColor: color.withValues(alpha: 0.15),
                      child: Text('$posicion', style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 12)),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(p.codigo,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.bold)),
                    ),
                    EtiquetaPrioridad(p.prioridad),
                  ]),
                  const SizedBox(height: 8),
                  Text(p.cliente, style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 4),
                  Wrap(spacing: 12, runSpacing: 4, children: [
                    Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.schedule, size: 16, color: urgente ? NinaColores.error : Colors.grey.shade600),
                      const SizedBox(width: 4),
                      Text('Recojo: ${Formato.recojo(p.horaRecojo)}',
                          style: TextStyle(
                              color: urgente ? NinaColores.error : Colors.grey.shade700,
                              fontWeight: urgente ? FontWeight.bold : FontWeight.normal)),
                    ]),
                    Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.storefront_outlined, size: 16, color: Colors.grey.shade600),
                      const SizedBox(width: 4),
                      Text(p.canal.etiqueta, style: TextStyle(color: Colors.grey.shade700)),
                    ]),
                    Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.shopping_cart_outlined, size: 16, color: Colors.grey.shade600),
                      const SizedBox(width: 4),
                      if (p.cantidadItems != null)
                        Text('${p.cantidadItems} producto(s)', style: TextStyle(color: Colors.grey.shade700)),
                    ]),
                  ]),
                  if (stockSuficiente == false) ...[
                    const SizedBox(height: 6),
                    const Etiqueta(
                      texto: 'Stock insuficiente: revisar antes de tomar',
                      color: NinaColores.error,
                      icono: Icons.inventory_2_outlined,
                    ),
                  ],
                  if (p.contingencia) ...[
                    const SizedBox(height: 6),
                    const Etiqueta(
                      texto: 'Atendido en contingencia',
                      color: NinaColores.alerta,
                      icono: Icons.person_off_outlined,
                    ),
                  ],
                  if (p.almaceneroNombre != null) ...[
                    const SizedBox(height: 4),
                    Text('Asignado a: ${p.almaceneroNombre}', style: TextStyle(color: Colors.grey.shade700)),
                  ],
                  if (accion != null) ...[
                    const SizedBox(height: 10),
                    Align(
                      alignment: Alignment.centerRight,
                      child: FilledButton.tonalIcon(
                        key: Key('accion_${p.id}'),
                        onPressed: () => accion!.$2(p),
                        icon: const Icon(Icons.play_arrow),
                        label: Text(accion!.$1),
                      ),
                    ),
                  ],
                ]),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Confirma la toma del pedido. Devuelve true si lo atiende personal de
/// reemplazo (contingencia), false si es el turno habitual y null si cancela.
class _DialogoTomar extends StatefulWidget {
  const _DialogoTomar({required this.pedido});

  final Pedido pedido;

  @override
  State<_DialogoTomar> createState() => _DialogoTomarState();
}

class _DialogoTomarState extends State<_DialogoTomar> {
  bool _contingencia = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.pedido;
    return AlertDialog(
      title: Text('Tomar pedido ${p.codigo}'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Cliente: ${p.cliente}\nRecojo: ${Formato.recojo(p.horaRecojo)}\n\n'
              'El pedido quedará asignado a ti y ningún otro almacenero podrá tomarlo.'),
          const SizedBox(height: 8),
          CheckboxListTile(
            key: const Key('check_contingencia'),
            contentPadding: EdgeInsets.zero,
            value: _contingencia,
            onChanged: (v) => setState(() => _contingencia = v ?? false),
            title: const Text('Atiendo en contingencia'),
            subtitle: const Text('Reemplazo a un compañero ausente'),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _contingencia),
          child: const Text('Tomar pedido'),
        ),
      ],
    );
  }
}
