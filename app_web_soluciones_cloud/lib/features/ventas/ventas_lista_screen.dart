import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/formato.dart';
import '../../core/permisos.dart';
import '../../core/widgets.dart';
import '../../data/repositorios.dart';
import '../../models/modelos.dart';
import '../auth/sesion_controller.dart';
import 'nuevo_pedido_screen.dart';
import 'pedido_detalle_screen.dart';

/// Filtros del listado de ventas (lógica pura, probada en test/).
class FiltroVentas {
  String texto = '';
  EstadoPedido? estado;
  Prioridad? prioridad;
  CanalVenta? canal;
  bool soloHoy = false;
  bool soloMios = false;

  List<Pedido> aplicar(List<Pedido> pedidos, {required String uid, DateTime? ahora}) {
    final q = texto.trim().toLowerCase();
    final hoy = ahora ?? DateTime.now();
    return pedidos.where((p) {
      if (q.isNotEmpty &&
          !p.cliente.toLowerCase().contains(q) &&
          !p.codigo.toLowerCase().contains(q)) {
        return false;
      }
      if (estado != null && p.estado != estado) return false;
      if (prioridad != null && p.prioridad != prioridad) return false;
      if (canal != null && p.canal != canal) return false;
      if (soloMios && p.vendedorId != uid) return false;
      if (soloHoy &&
          !(p.fechaCreacion.year == hoy.year &&
              p.fechaCreacion.month == hoy.month &&
              p.fechaCreacion.day == hoy.day)) {
        return false;
      }
      return true;
    }).toList();
  }

  int get activos =>
      [estado, prioridad, canal].where((e) => e != null).length + (soloHoy ? 1 : 0) + (soloMios ? 1 : 0);
}

class VentasListaScreen extends StatefulWidget {
  const VentasListaScreen({super.key});

  @override
  State<VentasListaScreen> createState() => _VentasListaScreenState();
}

class _VentasListaScreenState extends State<VentasListaScreen> {
  final _filtro = FiltroVentas();
  late Stream<List<Pedido>> _stream;

  @override
  void initState() {
    super.initState();
    _stream = context.read<NinaRepository>().pedidos();
  }

  void _recargar() => setState(() => _stream = context.read<NinaRepository>().pedidos());

  Future<void> _nuevoPedido() async {
    final id = await Navigator.push<String>(
        context, MaterialPageRoute(builder: (_) => const NuevoPedidoScreen()));
    if (id != null && mounted) mostrarMensaje(context, 'Pedido registrado correctamente.');
  }

  @override
  Widget build(BuildContext context) {
    final usuario = context.watch<SesionController>().usuario!;
    final puedeCrear = Permisos.registrarPedido(usuario.rol);

    return Scaffold(
      floatingActionButton: puedeCrear
          ? FloatingActionButton.extended(
              key: const Key('boton_nuevo_pedido'),
              onPressed: _nuevoPedido,
              icon: const Icon(Icons.add),
              label: const Text('Nuevo pedido'),
            )
          : null,
      body: AnchoMaximo(
        child: Column(children: [
          _barraFiltros(usuario),
          Expanded(
            child: StreamBuilder<List<Pedido>>(
              stream: _stream,
              builder: (context, snap) {
                if (snap.hasError) return VistaMensaje.error(snap.error!, onReintentar: _recargar);
                if (!snap.hasData) return const Cargando();
                final lista = _filtro.aplicar(snap.data!, uid: usuario.uid);
                if (lista.isEmpty) {
                  return const VistaMensaje(
                      icono: Icons.receipt_long, titulo: 'No hay pedidos con estos filtros');
                }
                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 96),
                  itemCount: lista.length + 1,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (_, i) {
                    if (i == 0) return _Resumen(lista);
                    final p = lista[i - 1];
                    return _TarjetaPedido(
                      pedido: p,
                      onTap: () => Navigator.push(context,
                          MaterialPageRoute(builder: (_) => PedidoDetalleScreen(pedidoId: p.id))),
                    );
                  },
                );
              },
            ),
          ),
        ]),
      ),
    );
  }

  Widget _barraFiltros(Usuario usuario) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
      child: Column(children: [
        Row(children: [
          Expanded(
            child: TextField(
              key: const Key('buscar_pedido'),
              decoration: const InputDecoration(
                hintText: 'Buscar por cliente o código',
                prefixIcon: Icon(Icons.search),
                isDense: true,
              ),
              onChanged: (v) => setState(() => _filtro.texto = v),
            ),
          ),
          const SizedBox(width: 8),
          Badge(
            isLabelVisible: _filtro.activos > 0,
            label: Text('${_filtro.activos}'),
            child: IconButton.filledTonal(
              tooltip: 'Más filtros',
              icon: const Icon(Icons.tune),
              onPressed: () => _abrirFiltros(usuario),
            ),
          ),
        ]),
        const SizedBox(height: 8),
        SizedBox(
          height: 36,
          child: ListView(scrollDirection: Axis.horizontal, children: [
            _chipEstado(null, 'Todos'),
            for (final e in EstadoPedido.values) _chipEstado(e, e.etiqueta),
          ]),
        ),
      ]),
    );
  }

  Widget _chipEstado(EstadoPedido? e, String texto) => Padding(
        padding: const EdgeInsets.only(right: 6),
        child: ChoiceChip(
          label: Text(texto),
          selected: _filtro.estado == e,
          onSelected: (_) => setState(() => _filtro.estado = e),
        ),
      );

  Future<void> _abrirFiltros(Usuario usuario) async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (c) => StatefulBuilder(builder: (c, setModal) {
        void cambiar(VoidCallback f) {
          setModal(f);
          setState(() {});
        }

        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Filtros', style: Theme.of(c).textTheme.titleLarge),
            const SizedBox(height: 12),
            const Text('Prioridad'),
            Wrap(spacing: 6, children: [
              ChoiceChip(label: const Text('Todas'), selected: _filtro.prioridad == null,
                  onSelected: (_) => cambiar(() => _filtro.prioridad = null)),
              for (final p in Prioridad.values)
                ChoiceChip(label: Text(p.etiqueta), selected: _filtro.prioridad == p,
                    onSelected: (_) => cambiar(() => _filtro.prioridad = p)),
            ]),
            const SizedBox(height: 12),
            const Text('Canal de venta'),
            Wrap(spacing: 6, children: [
              ChoiceChip(label: const Text('Todos'), selected: _filtro.canal == null,
                  onSelected: (_) => cambiar(() => _filtro.canal = null)),
              for (final ca in CanalVenta.values)
                ChoiceChip(label: Text(ca.etiqueta), selected: _filtro.canal == ca,
                    onSelected: (_) => cambiar(() => _filtro.canal = ca)),
            ]),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Solo pedidos de hoy'),
              value: _filtro.soloHoy,
              onChanged: (v) => cambiar(() => _filtro.soloHoy = v),
            ),
            if (usuario.rol == Rol.vendedor)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Solo mis pedidos'),
                value: _filtro.soloMios,
                onChanged: (v) => cambiar(() => _filtro.soloMios = v),
              ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => cambiar(() {
                  _filtro
                    ..prioridad = null
                    ..canal = null
                    ..soloHoy = false
                    ..soloMios = false
                    ..estado = null;
                }),
                child: const Text('Limpiar filtros'),
              ),
            ),
          ]),
        );
      }),
    );
  }
}

class _Resumen extends StatelessWidget {
  const _Resumen(this.pedidos);
  final List<Pedido> pedidos;

  @override
  Widget build(BuildContext context) {
    final montos = pedidos.map((p) => p.total).whereType<double>().where((m) => m != 0);
    final total = montos.isEmpty ? null : montos.fold<double>(0, (s, p) => s + p);
    final pendientes = pedidos.where((p) => p.estado == EstadoPedido.pendiente).length;
    Widget dato(String t, String v) => Expanded(
          child: Column(children: [
            Text(v, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            Text(t, style: TextStyle(color: Colors.grey.shade600, fontSize: 12)),
          ]),
        );
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(children: [
          dato('Pedidos', '${pedidos.length}'),
          dato('Pendientes', '$pendientes'),
          dato('Monto registrado', total == null ? '—' : Formato.soles(total)),
        ]),
      ),
    );
  }
}

class _TarjetaPedido extends StatelessWidget {
  const _TarjetaPedido({required this.pedido, required this.onTap});

  final Pedido pedido;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = pedido;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Text(p.codigo, style: const TextStyle(fontWeight: FontWeight.bold)),
              const Spacer(),
              EtiquetaEstado(p.estado),
            ]),
            const SizedBox(height: 6),
            Text(p.cliente, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 6),
            Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
              EtiquetaPrioridad(p.prioridad),
              _info(Icons.storefront, p.canal.etiqueta),
              _info(Icons.schedule, 'Recojo: ${Formato.recojo(p.horaRecojo)}'),
              if (p.cantidadItems != null)
                _info(Icons.shopping_cart_outlined, '${p.cantidadItems} producto(s)'),
            ]),
            const SizedBox(height: 8),
            Row(children: [
              if (p.almaceneroNombre != null)
                Expanded(child: _info(Icons.person_outline, p.almaceneroNombre!))
              else
                const Spacer(),
              if (p.total != null && p.total != 0)
                Text(Formato.soles(p.total!),
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            ]),
          ]),
        ),
      ),
    );
  }

  Widget _info(IconData i, String t) => Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(i, size: 15, color: Colors.grey.shade600),
        const SizedBox(width: 3),
        Flexible(child: Text(t, style: TextStyle(color: Colors.grey.shade700, fontSize: 13))),
      ]);
}
