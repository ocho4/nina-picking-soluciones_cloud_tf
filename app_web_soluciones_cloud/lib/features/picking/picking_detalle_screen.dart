import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/formato.dart';
import '../../core/permisos.dart';
import '../../core/tema.dart';
import '../../core/validaciones.dart';
import '../../core/widgets.dart';
import '../../data/repositorios.dart';
import '../../models/modelos.dart';
import '../auth/sesion_controller.dart';
import '../incidencias/registrar_incidencia_screen.dart';

/// Picking guiado: muestra la ruta de recolección ordenada por ubicación
/// (puesto → zona → estante → nivel) y permite confirmar cada producto
/// por código (escáner/teclado) o ingreso manual.
class PickingDetalleScreen extends StatefulWidget {
  const PickingDetalleScreen({super.key, required this.pedidoId});

  final String pedidoId;

  @override
  State<PickingDetalleScreen> createState() => _PickingDetalleScreenState();
}

class _PickingDetalleScreenState extends State<PickingDetalleScreen> {
  late final NinaRepository _repo = context.read<NinaRepository>();
  late final Stream<Pedido?> _pedido = _repo.pedido(widget.pedidoId);
  late final Stream<List<ItemPedido>> _items = _repo.itemsDePedido(widget.pedidoId);
  late Future<Map<String, Ubicacion>> _ubicaciones = _repo.ubicaciones();
  final _codigo = TextEditingController();
  final _foco = FocusNode();
  bool _finalizando = false;
  bool _escaneando = false;

  Future<void> _escanear(List<ItemPedido> items, Map<String, Ubicacion> ubicaciones) async {
    setState(() => _escaneando = true);
    try {
      final codigo = await const MethodChannel('nina_picking/escaner')
          .invokeMethod<String>('escanear');
      if (!mounted || codigo == null || codigo.trim().isEmpty) return;
      _codigo.text = codigo;
      _buscarCodigo(items, ubicaciones);
    } on PlatformException {
      if (mounted) mostrarMensaje(context, 'Cámara no disponible. Ingresa el código manualmente.', error: true);
    } on MissingPluginException {
      if (mounted) mostrarMensaje(context, 'Escáner no disponible. Ingresa el código manualmente.', error: true);
    } finally {
      if (mounted) setState(() => _escaneando = false);
    }
  }

  @override
  void dispose() {
    _codigo.dispose();
    _foco.dispose();
    super.dispose();
  }

  Usuario get _usuario => context.read<SesionController>().usuario!;

  /// Ordena los ítems siguiendo la ruta física; los completos van al final.
  List<ItemPedido> _ruta(List<ItemPedido> items, Map<String, Ubicacion> ub) {
    String clave(ItemPedido i) => ub[i.ubicacionId]?.claveRuta ?? 'zzz';
    return List.of(items)
      ..sort((a, b) {
        if (a.completo != b.completo) return a.completo ? 1 : -1;
        return clave(a).compareTo(clave(b));
      });
  }

  /// Busca el producto escaneado/digitado en el pedido y abre la confirmación.
  void _buscarCodigo(List<ItemPedido> items, Map<String, Ubicacion> ub) {
    final codigo = _codigo.text.trim().toUpperCase();
    if (codigo.isEmpty) return;
    final item = items.where((i) => i.codigoProducto.toUpperCase() == codigo).firstOrNull;
    if (item == null) {
      mostrarMensaje(context, 'El código $codigo no pertenece a este pedido.', error: true);
    } else if (item.completo) {
      mostrarMensaje(context, '${item.nombreProducto} ya fue recolectado.', error: true);
    } else {
      _confirmar(item, ub[item.ubicacionId], codigoLeido: codigo);
    }
    _codigo.clear();
    _foco.requestFocus();
  }

  Future<void> _confirmar(ItemPedido item, Ubicacion? ubic, {String? codigoLeido}) async {
    final r = await showDialog<(String, int)>(
      context: context,
      builder: (_) => _DialogoConfirmacion(item: item, ubicacion: ubic, codigoInicial: codigoLeido),
    );
    if (r == null || !mounted) return;
    await ejecutarConMensajes(
      context,
      () => _repo.confirmarRecoleccion(
        pedidoId: widget.pedidoId,
        itemId: item.id,
        codigoLeido: r.$1,
        cantidad: r.$2,
        almacenero: _usuario,
      ),
      exito: '${item.nombreProducto}: ${r.$2} confirmado(s).',
    );
  }

  Future<void> _finalizar(Pedido p, List<ItemPedido> items) async {
    final error = Validaciones.finalizarPreparacion(items);
    if (error != null) {
      mostrarMensaje(context, error, error: true);
      return;
    }
    final ok = await confirmar(context,
        titulo: 'Finalizar preparación',
        mensaje: 'Se marcará el pedido ${p.codigo} como PREPARADO y pasará a validación del supervisor.',
        aceptar: 'Finalizar');
    if (!ok || !mounted) return;
    setState(() => _finalizando = true);
    final exito = await ejecutarConMensajes(
      context,
      () => _repo.finalizarPreparacion(p.id, _usuario),
      exito: 'Pedido ${p.codigo} preparado. Enviado a validación.',
    );
    if (mounted) setState(() => _finalizando = false);
    if (exito && mounted) Navigator.pop(context);
  }

  void _incidencia(Pedido p, List<ItemPedido> items, [ItemPedido? item]) {
    Navigator.push(
      context,
      MaterialPageRoute(
          builder: (_) => RegistrarIncidenciaScreen(pedido: p, items: items, itemInicial: item)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Picking guiado')),
      body: FutureBuilder<Map<String, Ubicacion>>(
        future: _ubicaciones,
        builder: (context, ubSnap) {
          if (ubSnap.hasError) {
            return VistaMensaje.error(ubSnap.error!,
                onReintentar: () => setState(() => _ubicaciones = _repo.ubicaciones()));
          }
          if (!ubSnap.hasData) return const Cargando();
          final ub = ubSnap.data!;
          return StreamBuilder<Pedido?>(
            stream: _pedido,
            builder: (context, pSnap) {
              if (pSnap.hasError) return VistaMensaje.error(pSnap.error!);
              if (pSnap.connectionState == ConnectionState.waiting) return const Cargando();
              final p = pSnap.data;
              if (p == null) return const VistaMensaje(icono: Icons.search_off, titulo: 'El pedido no existe');
              return StreamBuilder<List<ItemPedido>>(
                stream: _items,
                builder: (context, iSnap) {
                  if (iSnap.hasError) return VistaMensaje.error(iSnap.error!);
                  if (!iSnap.hasData) return const Cargando();
                  return _contenido(p, iSnap.data!, ub);
                },
              );
            },
          );
        },
      ),
    );
  }

  Widget _contenido(Pedido p, List<ItemPedido> items, Map<String, Ubicacion> ub) {
    final usuario = context.watch<SesionController>().usuario!;
    final esResponsable = Permisos.hacerPicking(usuario.rol) &&
        p.almaceneroId == usuario.uid &&
        p.estado == EstadoPedido.enPreparacion;
    final ruta = _ruta(items, ub);
    final totalUnidades = items.fold<int>(0, (s, i) => s + i.cantidadSolicitada);
    final recolectadas = items.fold<int>(0, (s, i) => s + i.cantidadRecolectada);
    final completos = items.where((i) => i.completo).length;
    final progreso = totalUnidades == 0 ? 0.0 : recolectadas / totalUnidades;

    return Column(children: [
      // Encabezado con datos del pedido y progreso.
      Container(
        color: Colors.white,
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: AnchoMaximo(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
              Text(p.codigo, style: Theme.of(context).textTheme.titleLarge),
              EtiquetaPrioridad(p.prioridad),
              EtiquetaEstado(p.estado),
            ]),
            const SizedBox(height: 4),
            Text('${p.cliente} · Recojo ${Formato.recojo(p.horaRecojo)}'),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(value: progreso, minHeight: 10),
            ),
            const SizedBox(height: 4),
            Text('$completos de ${items.length} productos · $recolectadas/$totalUnidades unidades',
                style: TextStyle(color: Colors.grey.shade700, fontSize: 13)),
            if (esResponsable && items.isNotEmpty) ...[
              const SizedBox(height: 10),
              TextField(
                key: const Key('campo_codigo_picking'),
                controller: _codigo,
                focusNode: _foco,
                textCapitalization: TextCapitalization.characters,
                textInputAction: TextInputAction.done,
                decoration: InputDecoration(
                  isDense: true,
                  hintText: 'Escanea o escribe el código del producto',
                  prefixIcon: !kIsWeb && defaultTargetPlatform == TargetPlatform.android
                      ? IconButton(
                          tooltip: 'Escanear con la cámara',
                          icon: const Icon(Icons.qr_code_scanner),
                          onPressed: _escaneando ? null : () => _escanear(items, ub),
                        )
                      : null,
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.arrow_forward),
                    onPressed: () => _buscarCodigo(items, ub),
                  ),
                ),
                onSubmitted: (_) => _buscarCodigo(items, ub),
              ),
            ] else if (!esResponsable && p.estado == EstadoPedido.enPreparacion)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text('Vista de consulta: solo el almacenero asignado puede confirmar productos.',
                    style: TextStyle(color: NinaColores.neutro)),
              ),
          ]),
        ),
      ),
      Expanded(
        child: AnchoMaximo(
          child: ruta.isEmpty
              ? const VistaMensaje(
                  icono: Icons.shopping_cart_outlined,
                  titulo: 'Este pedido no tiene productos registrados',
                )
              : ListView.separated(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
                itemCount: ruta.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (_, i) {
                  final item = ruta[i];
                  return _TarjetaItem(
                    paso: i + 1,
                    item: item,
                    ubicacion: ub[item.ubicacionId],
                    habilitado: esResponsable,
                    onConfirmar: () => _confirmar(item, ub[item.ubicacionId]),
                    onIncidencia: () => _incidencia(p, items, item),
                  );
                },
              ),
        ),
      ),
      if (esResponsable)
        SafeArea(
          child: Container(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
            color: Colors.white,
            child: AnchoMaximo(
              child: Row(children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _incidencia(p, items),
                    icon: const Icon(Icons.report_problem_outlined),
                    label: const Text('Incidencia'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: FilledButton.icon(
                    key: const Key('boton_finalizar_picking'),
                    style: FilledButton.styleFrom(backgroundColor: NinaColores.exito),
                    onPressed: _finalizando || items.isEmpty || completos < items.length
                        ? null
                        : () => _finalizar(p, items),
                    icon: _finalizando
                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.task_alt),
                    label: const Text('Finalizar preparación'),
                  ),
                ),
              ]),
            ),
          ),
        ),
    ]);
  }
}

class _TarjetaItem extends StatelessWidget {
  const _TarjetaItem({
    required this.paso,
    required this.item,
    required this.ubicacion,
    required this.habilitado,
    required this.onConfirmar,
    required this.onIncidencia,
  });

  final int paso;
  final ItemPedido item;
  final Ubicacion? ubicacion;
  final bool habilitado;
  final VoidCallback onConfirmar;
  final VoidCallback onIncidencia;

  @override
  Widget build(BuildContext context) {
    final completo = item.completo;
    return Card(
      color: completo ? const Color(0xFFEFF7EF) : Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            CircleAvatar(
              radius: 14,
              backgroundColor: completo ? NinaColores.exito : NinaColores.primario,
              child: completo
                  ? const Icon(Icons.check, size: 16, color: Colors.white)
                  : Text('$paso', style: const TextStyle(color: Colors.white, fontSize: 12)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(item.nombreProducto,
                    style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 16,
                        decoration: completo ? TextDecoration.lineThrough : null)),
                Text('Código: ${item.codigoProducto}', style: TextStyle(color: Colors.grey.shade700)),
              ]),
            ),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text('${item.cantidadRecolectada}/${item.cantidadSolicitada}',
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
              Text('recolectado', style: TextStyle(fontSize: 11, color: Colors.grey.shade600)),
            ]),
          ]),
          const SizedBox(height: 10),
          _BloqueUbicacion(ubicacion),
          if (habilitado && !completo) ...[
            const SizedBox(height: 10),
            Row(children: [
              TextButton.icon(
                onPressed: onIncidencia,
                icon: const Icon(Icons.report_problem_outlined, size: 18),
                label: const Text('Problema'),
              ),
              const Spacer(),
              FilledButton.icon(
                key: Key('confirmar_${item.id}'),
                onPressed: onConfirmar,
                icon: const Icon(Icons.check_circle_outline),
                label: const Text('Confirmar'),
              ),
            ]),
          ],
        ]),
      ),
    );
  }
}

/// Ubicación exacta: puesto, zona, estante y nivel en bloques grandes
/// para leerse rápido en el almacén.
class _BloqueUbicacion extends StatelessWidget {
  const _BloqueUbicacion(this.u);
  final Ubicacion? u;

  @override
  Widget build(BuildContext context) {
    if (u == null) {
      return const Etiqueta(texto: 'Ubicación no registrada', color: NinaColores.error, icono: Icons.location_off);
    }
    Widget celda(String t, String v) => Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 6),
            decoration: BoxDecoration(
              color: NinaColores.primario.withValues(alpha: 0.07),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Column(children: [
              Text(t, style: TextStyle(fontSize: 11, color: Colors.grey.shade700)),
              Text(v, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: NinaColores.primario)),
            ]),
          ),
        );
    return Row(children: [
      celda('Puesto', u!.puesto),
      const SizedBox(width: 6),
      celda('Zona', u!.nombreZona),
      const SizedBox(width: 6),
      celda('Estante', u!.estante),
      const SizedBox(width: 6),
      celda('Nivel', u!.nivel),
    ]);
  }
}

/// Diálogo para confirmar un producto: código + cantidad, con validaciones.
/// Devuelve (código, cantidad) si es válido.
class _DialogoConfirmacion extends StatefulWidget {
  const _DialogoConfirmacion({required this.item, required this.ubicacion, this.codigoInicial});

  final ItemPedido item;
  final Ubicacion? ubicacion;
  final String? codigoInicial;

  @override
  State<_DialogoConfirmacion> createState() => _DialogoConfirmacionState();
}

class _DialogoConfirmacionState extends State<_DialogoConfirmacion> {
  late final _codigo = TextEditingController(text: widget.codigoInicial ?? '');
  late final _cantidad = TextEditingController(text: '${widget.item.cantidadPendiente}');
  String? _error;

  @override
  void dispose() {
    _codigo.dispose();
    _cantidad.dispose();
    super.dispose();
  }

  void _aceptar() {
    final cant = int.tryParse(_cantidad.text.trim());
    final e = Validaciones.confirmacionRecoleccion(
        item: widget.item, codigoLeido: _codigo.text, cantidad: cant);
    if (e != null) {
      setState(() => _error = e);
      return;
    }
    Navigator.pop(context, (_codigo.text.trim().toUpperCase(), cant!));
  }

  @override
  Widget build(BuildContext context) {
    final i = widget.item;
    return AlertDialog(
      title: Text(i.nombreProducto),
      content: SizedBox(
        width: 380,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (widget.ubicacion != null)
            Text(widget.ubicacion!.descripcion, style: const TextStyle(color: NinaColores.primario)),
          const SizedBox(height: 6),
          Text('Solicitado: ${i.cantidadSolicitada} · Recolectado: ${i.cantidadRecolectada} · '
              'Faltan: ${i.cantidadPendiente}'),
          const SizedBox(height: 14),
          TextField(
            key: const Key('dialogo_codigo'),
            controller: _codigo,
            autofocus: widget.codigoInicial == null,
            textCapitalization: TextCapitalization.characters,
            decoration: const InputDecoration(
              labelText: 'Código del producto',
              prefixIcon: Icon(Icons.qr_code),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('dialogo_cantidad'),
            controller: _cantidad,
            autofocus: widget.codigoInicial != null,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: InputDecoration(
              labelText: 'Cantidad recolectada',
              helperText: 'Máximo ${i.cantidadPendiente}',
              prefixIcon: const Icon(Icons.numbers),
            ),
            onSubmitted: (_) => _aceptar(),
          ),
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(_error!, style: const TextStyle(color: NinaColores.error)),
          ],
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
        FilledButton(key: const Key('dialogo_aceptar'), onPressed: _aceptar, child: const Text('Confirmar')),
      ],
    );
  }
}
