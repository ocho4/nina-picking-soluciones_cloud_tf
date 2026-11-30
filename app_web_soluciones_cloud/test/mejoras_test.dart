import 'package:app_web_soluciones_cloud/app.dart';
import 'package:app_web_soluciones_cloud/config/app_config.dart';
import 'package:app_web_soluciones_cloud/core/errores.dart';
import 'package:app_web_soluciones_cloud/core/indicadores.dart';
import 'package:app_web_soluciones_cloud/core/tema.dart';
import 'package:app_web_soluciones_cloud/core/validaciones.dart';
import 'package:app_web_soluciones_cloud/data/demo_repositorios.dart';
import 'package:app_web_soluciones_cloud/data/repositorios.dart';
import 'package:app_web_soluciones_cloud/features/gestion/panel.dart';
import 'package:app_web_soluciones_cloud/models/modelos.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

Pedido _pedido(
  String id, {
  Prioridad prioridad = Prioridad.media,
  CanalVenta canal = CanalVenta.presencial,
  DateTime? recojo,
  Map<String, int> resumen = const {},
  EstadoPedido estado = EstadoPedido.despachado,
  String? almacenero,
  DateTime? inicio,
  int? minutos,
  bool contingencia = false,
}) => Pedido(
  id: id,
  codigo: id,
  cliente: 'Cliente $id',
  canal: canal,
  prioridad: prioridad,
  horaRecojo: recojo ?? DateTime.utc(2026, 11, 29, 15),
  estado: estado,
  vendedorId: 'v',
  vendedorNombre: 'V',
  total: 10,
  cantidadItems: 1,
  fechaCreacion: DateTime.utc(2026, 11, 29, 13),
  almaceneroId: almacenero,
  fechaInicioPicking: inicio,
  fechaFinPicking: inicio == null || minutos == null
      ? null
      : inicio.add(Duration(minutes: minutos)),
  resumenItems: resumen,
  contingencia: contingencia,
);

Future<void> _login(WidgetTester tester, String correo) async {
  await tester.enterText(find.byKey(const Key('login_correo')), correo);
  await tester.enterText(find.byKey(const Key('login_clave')), contrasenaDemo);
  await tester.tap(find.byKey(const Key('login_boton')));
  await tester.pumpAndSettle();
}

void main() {
  test('Los ítems se guardan en la subcolección pedidos/{id}/items', () {
    expect(Colecciones.itemsPedido, 'items');
  });

  group('Priorización (stock, urgencia, recojo y canal)', () {
    test('ordena por stock, prioridad, bloque de recojo y canal', () {
      final base = DateTime.utc(2026, 11, 29, 15);
      final sinStock = _pedido(
        'a',
        prioridad: Prioridad.alta,
        recojo: base.add(const Duration(minutes: 20)),
        resumen: {'P1': 5},
      );
      final redes = _pedido(
        'b',
        canal: CanalVenta.redesSociales,
        recojo: base.add(const Duration(minutes: 10)),
        resumen: {'P2': 1},
      );
      final presencial = _pedido(
        'c',
        recojo: base.add(const Duration(minutes: 15)),
        resumen: {'P2': 1},
      );
      final baja = _pedido(
        'd',
        prioridad: Prioridad.baja,
        recojo: base.add(const Duration(minutes: 5)),
        resumen: {'P2': 1},
      );
      final orden = Priorizacion.ordenar(
        [sinStock, redes, presencial, baja],
        {'P1': 2, 'P2': 10},
      );
      expect(orden.map((p) => p.id), ['c', 'b', 'd', 'a']);
      expect(sinStock.stockSuficiente({'P1': 2}), isFalse);
      expect(sinStock.stockSuficiente({}), isNull);
      // Sin datos de stock, la urgencia manda.
      expect(Pedido.compararParaPicking(sinStock, presencial), lessThan(0));
    });

    test('un bloque de recojo más cercano va antes que el canal', () {
      final base = DateTime.utc(2026, 11, 29, 15);
      final redesTemprano = _pedido(
        'r',
        canal: CanalVenta.redesSociales,
        recojo: base.add(const Duration(minutes: 5)),
      );
      final presencialTarde = _pedido(
        'p',
        recojo: base.add(const Duration(minutes: 50)),
      );
      expect(
        Priorizacion.comparar(redesTemprano, presencialTarde),
        lessThan(0),
      );
    });
  });

  group('Indicadores IND-01 a IND-05', () {
    final lunes = DateTime.utc(2026, 11, 2, 14);

    test('IND-02 e IND-03 se calculan con los pedidos armados', () {
      final pedidos = [
        _pedido('1', almacenero: 'A', inicio: lunes, minutos: 20),
        _pedido(
          '2',
          almacenero: 'A',
          inicio: lunes.add(const Duration(minutes: 30)),
          minutos: 30,
          estado: EstadoPedido.rechazado,
        ),
        _pedido('3', estado: EstadoPedido.pendiente),
      ];
      final metricas = metricasDesdePedidos(pedidos, const []);
      expect(metricas, hasLength(1));
      expect(metricas.single.armados, 2);
      expect(metricas.single.horas, 1);
      expect(metricas.single.conError, 1);
      expect(indicadores(metricas), (2.0, 50.0));
    });

    test('un día cargado en metricas reemplaza el cálculo', () {
      final calculadas = [MetricasDiarias(DateTime(2026, 11, 2), 2, 1, 1)];
      final cargadas = [MetricasDiarias(DateTime(2026, 11, 2), 30, 2, 0)];
      final unidas = combinarMetricas(calculadas, cargadas);
      expect(unidas.single.armados, 30);
    });

    test('IND-01 mide semanas hasta la racha sin errores', () {
      final pedidos = [
        _pedido(
          'e',
          almacenero: 'A',
          inicio: lunes,
          minutos: 10,
          estado: EstadoPedido.rechazado,
        ),
        _pedido(
          'f',
          almacenero: 'A',
          inicio: lunes.add(const Duration(days: 1)),
          minutos: 10,
        ),
        _pedido(
          'g',
          almacenero: 'A',
          inicio: lunes.add(const Duration(days: 2)),
          minutos: 10,
        ),
        _pedido(
          'h',
          almacenero: 'A',
          inicio: lunes.add(const Duration(days: 7)),
          minutos: 10,
        ),
        _pedido('i', almacenero: 'B', inicio: lunes, minutos: 10),
      ];
      final r = induccion(pedidos, {'e'}, requeridos: 3);
      expect(r.semanas, 1);
      expect(r.certificados, 1);
      expect(r.enInduccion, 1);
    });

    test('IND-04 compara contingencia contra el turno habitual', () {
      final pedidos = [
        _pedido('1', almacenero: 'A', inicio: lunes, minutos: 10),
        _pedido('2', almacenero: 'A', inicio: lunes, minutos: 20),
        _pedido(
          '3',
          almacenero: 'B',
          inicio: lunes,
          minutos: 30,
          contingencia: true,
        ),
      ];
      expect(impactoAusentismo(pedidos), 15);
      expect(impactoAusentismo(pedidos.take(2)), isNull);
    });

    test('IND-05 cuenta almaceneros activos que usan la app', () {
      const usuarios = [
        Usuario(uid: 'A', nombre: 'A', correo: 'a', rol: Rol.almacenero),
        Usuario(uid: 'B', nombre: 'B', correo: 'b', rol: Rol.almacenero),
        Usuario(uid: 'C', nombre: 'C', correo: 'c', rol: Rol.vendedor),
      ];
      final pedidos = [
        _pedido('1', almacenero: 'A', inicio: lunes, minutos: 10),
      ];
      expect(adopcion(pedidos, usuarios), 50);
      expect(adopcion(pedidos, const []), isNull);
    });

    test('el modo demo trae historial para los cinco indicadores', () async {
      final repo = DemoNinaRepository();
      final pedidos = await repo.pedidos().first;
      final incidencias = await repo.observarIncidencias().first;
      final errores = pedidosConError(pedidos, incidencias);
      final ind = induccion(pedidos, errores);
      expect(ind.certificados, 1);
      expect(ind.enInduccion, 1);
      expect(impactoAusentismo(pedidos), greaterThan(0));
      expect(adopcion(pedidos, await repo.usuarios()), 100);
      final (productividad, tasa) = indicadores(
        metricasDesdePedidos(pedidos, incidencias),
      );
      expect(productividad, isNotNull);
      expect(tasa, greaterThan(0));
    });
  });

  group('Reservas y stock comprometido', () {
    test('aparta stock, exige 20 % de adelanto y se convierte en pedido', () async {
      final repo = DemoNinaRepository();
      final vendedor = usuariosDemo[0];
      final fideo = (await repo.productos()).firstWhere((p) => p.id == 'P005');
      NuevaReserva reserva(double adelanto) => NuevaReserva(
        cliente: 'Bodega Prueba',
        canal: CanalVenta.presencial,
        lineas: [LineaPedido(producto: fideo, cantidad: 4)],
        adelanto: adelanto,
      );
      expect(Validaciones.adelantoMinimo(14), 2.8);
      await expectLater(
        repo.registrarReserva(reserva(1), vendedor),
        throwsA(isA<NinaException>()),
      );
      await expectLater(
        repo.registrarReserva(reserva(2.8), usuariosDemo[1]),
        throwsStateError,
      );
      final id = await repo.registrarReserva(reserva(2.8), vendedor);

      var actual = (await repo.productos()).firstWhere((p) => p.id == 'P005');
      expect(actual.stock, 6);
      expect(actual.stockReservado, 4);
      expect(actual.disponible, 2);

      // El stock apartado no se puede vender en otro pedido.
      await expectLater(
        repo.registrarPedido(
          NuevoPedido(
            cliente: 'Otro cliente',
            canal: CanalVenta.whatsapp,
            prioridad: Prioridad.media,
            horaRecojo: DateTime.now().add(const Duration(hours: 1)),
            lineas: [LineaPedido(producto: fideo, cantidad: 3)],
          ),
          vendedor,
        ),
        throwsA(isA<NinaException>()),
      );

      final r = (await repo.reservas().first).firstWhere((r) => r.id == id);
      expect(r.estadoEn(DateTime.now()), EstadoReserva.activa);
      expect(
        r.estadoEn(DateTime.now().add(const Duration(hours: 49))),
        EstadoReserva.vencida,
      );
      expect(
        () => verificarConversion(
          r,
          vendedor,
          DateTime.now().add(const Duration(hours: 49)),
        ),
        throwsStateError,
      );

      final pedidoId = await repo.convertirReserva(r, vendedor);
      final pedido = (await repo.pedido(pedidoId).first)!;
      expect(pedido.estado, EstadoPedido.pendiente);
      expect(pedido.resumenItems, {'P005': 4});
      expect(pedido.reservaId, id);
      actual = (await repo.productos()).firstWhere((p) => p.id == 'P005');
      expect(actual.stockReservado, 0);
      expect(actual.stock, 6);
      final cerrada = (await repo.reservas().first).firstWhere(
        (r) => r.id == id,
      );
      expect(cerrada.estado, EstadoReserva.convertida);
      expect(cerrada.pedidoId, pedidoId);
      await expectLater(repo.convertirReserva(r, vendedor), throwsA(anything));
    });

    test('liberar devuelve el stock y solo lo hace vendedor o gerente', () async {
      final repo = DemoNinaRepository();
      final r = (await repo.reservas().first).single;
      final arroz = (await repo.productos()).firstWhere((p) => p.id == 'P001');
      expect(arroz.stockReservado, 4);
      final supervisor = usuariosDemo.singleWhere((u) => u.rol == Rol.supervisor);
      await expectLater(repo.liberarReserva(r, supervisor), throwsStateError);
      await repo.liberarReserva(r, usuariosDemo[3]);
      final despues = (await repo.productos()).firstWhere((p) => p.id == 'P001');
      expect(despues.stockReservado, 0);
      expect(
        (await repo.reservas().first).single.estado,
        EstadoReserva.liberada,
      );
    });
  });

  testWidgets('El vendedor ve el módulo de Reservas con el apartado demo', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      NinaApp(auth: DemoAuthRepository(), repo: DemoNinaRepository()),
    );
    await tester.pumpAndSettle();
    await _login(tester, 'vendedor@nina.pe');
    await tester.tap(find.text('Reservas'));
    await tester.pumpAndSettle();
    expect(find.text('Restaurante La Huerta'), findsOneWidget);
    expect(find.text('Convertir en pedido'), findsOneWidget);
    expect(find.byKey(const Key('boton_nueva_reserva')), findsOneWidget);
  });

  testWidgets('El Panel muestra los indicadores del informe', (tester) async {
    tester.view.physicalSize = const Size(420, 3200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      Provider<NinaRepository>.value(
        value: DemoNinaRepository(),
        child: MaterialApp(
          theme: NinaTema.claro,
          home: const Scaffold(body: Panel()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    // El modo demo simula 350 ms de red al leer el catálogo.
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    for (final titulo in [
      'Productividad',
      'Tasa de errores',
      'Tiempo de inducción',
      'Impacto por ausentismo',
      'Adopción de la app',
    ]) {
      expect(find.text(titulo), findsOneWidget, reason: titulo);
    }
    expect(find.textContaining('IND-04'), findsOneWidget);
  });
}
