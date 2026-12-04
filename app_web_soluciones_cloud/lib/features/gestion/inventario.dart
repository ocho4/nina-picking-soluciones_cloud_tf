import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/formato.dart';
import '../../core/widgets.dart';
import '../../data/repositorios.dart';
import '../../models/modelos.dart';
import '../auth/sesion_controller.dart';
import 'edicion_inventario.dart';

class Inventario extends StatefulWidget {
  const Inventario({super.key});
  @override
  State<Inventario> createState() => _InventarioState();
}

class _InventarioState extends State<Inventario> {
  late final _repo = context.read<NinaRepository>();
  late var _productos = _repo.observarProductos();
  late var _ubicaciones = _repo.observarUbicaciones();
  String busqueda = '';
  bool bajo = false;
  bool porUbicacion = false;
  String? categoria;

  Future<void> editar({
    Producto? producto,
    Ubicacion? ubicacion,
    required Map<String, Ubicacion> ubicaciones,
  }) async {
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => EdicionInventario(
          producto: producto,
          ubicacion: ubicacion,
          ubicaciones: ubicaciones,
          editarUbicacion: porUbicacion && producto == null,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => StreamBuilder(
    stream: _productos,
    builder: (context, snap) {
      if (snap.hasError) {
        return VistaMensaje.error(
          snap.error!,
          onReintentar: () =>
              setState(() => _productos = _repo.observarProductos()),
        );
      }
      if (!snap.hasData) return const Cargando();
      return StreamBuilder(
        stream: _ubicaciones,
        builder: (context, ubicaciones) {
          if (ubicaciones.hasError) {
            return VistaMensaje.error(
              ubicaciones.error!,
              onReintentar: () =>
                  setState(() => _ubicaciones = _repo.observarUbicaciones()),
            );
          }
          if (!ubicaciones.hasData) return const Cargando();
          return _listado(context, snap.requireData, ubicaciones.requireData);
        },
      );
    },
  );

  Widget _listado(
    BuildContext context,
    List<Producto> productos,
    Map<String, Ubicacion> ubicaciones,
  ) {
    final esGerente =
        context.watch<SesionController>().usuario?.rol == Rol.gerente;
    final categorias =
        productos
            .map((p) => p.categoria.trim())
            .where((c) => c.isNotEmpty)
            .toSet()
            .toList()
          ..sort();
    final categoriaActiva = categorias.contains(categoria) ? categoria : null;
    final filtrando = bajo || busqueda.isNotEmpty || categoriaActiva != null;
    final visibles = productos
        .where(
          (p) =>
              (!bajo || p.stockBajo) &&
              (categoriaActiva == null ||
                  p.categoria.trim() == categoriaActiva) &&
              '${p.nombre} ${p.codigo} ${p.ubicacionId}'.toLowerCase().contains(
                busqueda,
              ),
        )
        .toList();
    Widget fila(Producto p) => ListTile(
      onTap: esGerente
          ? () => editar(producto: p, ubicaciones: ubicaciones)
          : null,
      leading: Icon(
        p.stockBajo ? Icons.warning_amber : Icons.inventory_2_outlined,
      ),
      title: Text(p.nombre),
      subtitle: Text(
        [
          p.codigo,
          p.categoria.trim(),
          p.ubicacionId,
          if (p.unidad.trim().isNotEmpty) 'Unidad: ${p.unidad.trim()}',
          if (p.stockReservado > 0) 'Reservado: ${p.stockReservado}',
        ].where((dato) => dato.isNotEmpty).join(' · '),
      ),
      trailing: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            Formato.importe(p.precio),
            style: Theme.of(context).textTheme.titleSmall,
          ),
          Text(
            'Disponibles: ${p.disponible}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
    final ids = {
      ...ubicaciones.keys,
      ...visibles.map((p) => p.ubicacionId),
    }.toList()..sort();
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Wrap(
          spacing: 8,
          children: [
            ChoiceChip(
              label: const Text('Productos'),
              selected: !porUbicacion,
              onSelected: (_) => setState(() => porUbicacion = false),
            ),
            ChoiceChip(
              label: const Text('Ubicaciones'),
              selected: porUbicacion,
              onSelected: (_) => setState(() => porUbicacion = true),
            ),
          ],
        ),
        if (esGerente)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => editar(ubicaciones: ubicaciones),
              icon: const Icon(Icons.add),
              label: Text(porUbicacion ? 'Nueva ubicación' : 'Nuevo producto'),
            ),
          ),
        TextField(
          decoration: const InputDecoration(
            labelText: 'Buscar producto o código',
            prefixIcon: Icon(Icons.search),
          ),
          onChanged: (v) => setState(() => busqueda = v.trim().toLowerCase()),
        ),
        Wrap(
          spacing: 8,
          children: [
            FilterChip(
              label: const Text('Stock bajo'),
              selected: bajo,
              onSelected: (v) => setState(() => bajo = v),
            ),
            for (final c in categorias)
              FilterChip(
                label: Text(c),
                selected: c == categoriaActiva,
                onSelected: (v) => setState(() => categoria = v ? c : null),
              ),
          ],
        ),
        if (!porUbicacion) ...visibles.map(fila),
        if (porUbicacion)
          for (final id in ids)
            if (!filtrando || visibles.any((p) => p.ubicacionId == id))
              Card(
                child: ExpansionTile(
                  title: Text(id.isEmpty ? 'Sin ubicación' : id),
                  subtitle: Text(
                    ubicaciones[id]?.descripcion ?? 'Sin descripción',
                  ),
                  children: [
                    if (esGerente && ubicaciones[id] != null)
                      TextButton.icon(
                        onPressed: () => editar(
                          ubicacion: ubicaciones[id],
                          ubicaciones: ubicaciones,
                        ),
                        icon: const Icon(Icons.edit_outlined),
                        label: const Text('Editar ubicación'),
                      ),
                    for (final p in visibles.where((p) => p.ubicacionId == id))
                      fila(p),
                    if (!visibles.any((p) => p.ubicacionId == id))
                      const ListTile(title: Text('Sin productos')),
                  ],
                ),
              ),
        if (visibles.isEmpty && (!porUbicacion || filtrando))
          const ListTile(title: Text('Sin productos que coincidan')),
      ],
    );
  }
}
