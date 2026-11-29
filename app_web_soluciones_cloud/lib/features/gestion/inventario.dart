import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/formato.dart';
import '../../core/widgets.dart';
import '../../data/repositorios.dart';
import '../../models/modelos.dart';

class Inventario extends StatefulWidget {
  const Inventario({super.key});
  @override
  State<Inventario> createState() => _InventarioState();
}

class _InventarioState extends State<Inventario> {
  late Future<(List<Producto>, Map<String, Ubicacion>)> datos = cargar();
  String busqueda = '';
  bool bajo = false;
  bool porUbicacion = false;

  Future<(List<Producto>, Map<String, Ubicacion>)> cargar() {
    final repo = context.read<NinaRepository>();
    return (repo.productos(), repo.ubicaciones()).wait;
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: datos,
    builder: (context, snap) {
      if (snap.hasError) {
        return VistaMensaje.error(
          snap.error!,
          onReintentar: () => setState(() => datos = cargar()),
        );
      }
      if (!snap.hasData) return const Cargando();
      final (productos, ubicaciones) = snap.requireData;
      final visibles = productos
          .where(
            (p) =>
                (!bajo || p.stockBajo) &&
                '${p.nombre} ${p.codigo} ${p.ubicacionId}'
                    .toLowerCase()
                    .contains(busqueda),
          )
          .toList();
      Widget fila(Producto p) => ListTile(
        leading: Icon(
          p.stockBajo ? Icons.warning_amber : Icons.inventory_2_outlined,
        ),
        title: Text(p.nombre),
        subtitle: Text('${p.codigo} · ${p.ubicacionId}'),
        trailing: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              Formato.importe(p.precio),
              style: Theme.of(context).textTheme.titleSmall,
            ),
            Text(
              '${p.stock} ${p.unidad}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      );
      final ids = {
        ...ubicaciones.keys,
        ...visibles.map((p) => p.ubicacionId),
      }.toList()..sort();
      return RefreshIndicator(
        onRefresh: () async {
          setState(() => datos = cargar());
          await datos;
        },
        child: ListView(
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
            TextField(
              decoration: const InputDecoration(
                labelText: 'Buscar producto o código',
                prefixIcon: Icon(Icons.search),
              ),
              onChanged: (v) =>
                  setState(() => busqueda = v.trim().toLowerCase()),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: FilterChip(
                label: const Text('Stock bajo'),
                selected: bajo,
                onSelected: (v) => setState(() => bajo = v),
              ),
            ),
            if (!porUbicacion) ...visibles.map(fila),
            if (porUbicacion)
              for (final id in ids)
                if ((!bajo && busqueda.isEmpty) ||
                    visibles.any((p) => p.ubicacionId == id))
                  Card(
                    child: ExpansionTile(
                      title: Text(id.isEmpty ? 'Sin ubicación' : id),
                      subtitle: Text(
                        ubicaciones[id]?.descripcion ?? 'Sin descripción',
                      ),
                      children: [
                        for (final p in visibles.where(
                          (p) => p.ubicacionId == id,
                        ))
                          fila(p),
                        if (!visibles.any((p) => p.ubicacionId == id))
                          const ListTile(title: Text('Sin productos')),
                      ],
                    ),
                  ),
            if (visibles.isEmpty &&
                (!porUbicacion || bajo || busqueda.isNotEmpty))
              const ListTile(title: Text('Sin productos que coincidan')),
          ],
        ),
      );
    },
  );
}
