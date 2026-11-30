import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../config/app_config.dart';
import '../../core/permisos.dart';
import '../../core/widgets.dart';
import '../../models/modelos.dart';
import '../gestion/inventario.dart';
import '../gestion/seguimiento.dart';
import '../gestion/panel.dart';
import '../auth/sesion_controller.dart';
import '../picking/picking_lista_screen.dart';
import '../reservas/reservas_screen.dart';
import '../ventas/ventas_lista_screen.dart';

/// Módulo de la app visible según el rol.
class ModuloApp {
  const ModuloApp({
    required this.id,
    required this.titulo,
    required this.icono,
    required this.visiblePara,
    required this.constructor,
  });

  final String id;
  final String titulo;
  final IconData icono;
  final bool Function(Rol) visiblePara;
  final WidgetBuilder constructor;
}

/// Registro central de módulos. Martin (integrante 3) reemplaza los
/// `_ModuloPendiente` por sus pantallas reales.
final List<ModuloApp> modulos = [
  ModuloApp(
    id: 'ventas',
    titulo: 'Ventas',
    icono: Icons.point_of_sale,
    visiblePara: Permisos.verVentas,
    constructor: (_) => const VentasListaScreen(),
  ),
  ModuloApp(
    id: 'reservas',
    titulo: 'Reservas',
    icono: Icons.bookmark_border,
    visiblePara: Permisos.verReservas,
    constructor: (_) => const ReservasScreen(),
  ),
  ModuloApp(
    id: 'picking',
    titulo: 'Picking',
    icono: Icons.shopping_basket_outlined,
    visiblePara: Permisos.verPicking,
    constructor: (_) => const PickingListaScreen(),
  ),
  ModuloApp(
    id: 'inventario',
    titulo: 'Inventario',
    icono: Icons.inventory_2_outlined,
    visiblePara: Permisos.verInventario,
    constructor: (_) => const Inventario(),
  ),
  ModuloApp(
    id: 'validacion',
    titulo: 'Validación',
    icono: Icons.fact_check_outlined,
    visiblePara: Permisos.verValidacion,
    constructor: (_) => const Validacion(),
  ),
  ModuloApp(
    id: 'incidencias',
    titulo: 'Incidencias',
    icono: Icons.report_problem_outlined,
    visiblePara: Permisos.verIncidencias,
    constructor: (_) => const Incidencias(),
  ),
  ModuloApp(
    id: 'panel',
    titulo: 'Panel',
    icono: Icons.insights_outlined,
    visiblePara: Permisos.verPanel,
    constructor: (_) => const Panel(),
  ),
];

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _indice = 0;

  Future<void> _salir() async {
    final ok = await confirmar(
      context,
      titulo: 'Cerrar sesión',
      mensaje: '¿Deseas salir de ${AppConfig.nombreApp}?',
      aceptar: 'Salir',
    );
    if (ok && mounted) await context.read<SesionController>().cerrarSesion();
  }

  @override
  Widget build(BuildContext context) {
    final usuario = context.watch<SesionController>().usuario;
    if (usuario == null) {
      return const Scaffold(body: Cargando()); // cerrando sesión
    }
    final visibles = modulos.where((m) => m.visiblePara(usuario.rol)).toList();
    final indice = _indice.clamp(0, visibles.length - 1);
    final actual = visibles[indice];
    final ancho = MediaQuery.sizeOf(context).width >= 800;

    final cuerpo = KeyedSubtree(
      key: ValueKey(actual.id),
      child: actual.constructor(context),
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(actual.titulo),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: Center(
              child: Tooltip(
                message: '${usuario.nombre} · ${usuario.correo}',
                child: Text(
                  ancho
                      ? '${usuario.nombre} · ${usuario.rol.etiqueta}'
                      : usuario.rol.etiqueta,
                  style: const TextStyle(fontSize: 13),
                ),
              ),
            ),
          ),
          IconButton(
            key: const Key('boton_salir'),
            tooltip: 'Cerrar sesión',
            icon: const Icon(Icons.logout),
            onPressed: _salir,
          ),
        ],
      ),
      body: ancho
          ? Row(
              children: [
                NavigationRail(
                  selectedIndex: indice,
                  labelType: NavigationRailLabelType.all,
                  onDestinationSelected: (i) => setState(() => _indice = i),
                  destinations: [
                    for (final m in visibles)
                      NavigationRailDestination(
                        icon: Icon(m.icono),
                        label: Text(m.titulo),
                      ),
                  ],
                ),
                const VerticalDivider(width: 1),
                Expanded(child: cuerpo),
              ],
            )
          : cuerpo,
      bottomNavigationBar: ancho || visibles.length < 2
          ? null
          : NavigationBarTheme(
              data: NavigationBarThemeData(
                labelTextStyle: WidgetStateProperty.all(
                  const TextStyle(fontSize: 10),
                ),
              ),
              child: NavigationBar(
                selectedIndex: indice,
                onDestinationSelected: (i) => setState(() => _indice = i),
                destinations: [
                  for (final m in visibles)
                    NavigationDestination(icon: Icon(m.icono), label: m.titulo),
                ],
              ),
            ),
    );
  }
}
