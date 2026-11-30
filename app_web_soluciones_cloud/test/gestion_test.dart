import 'package:flutter_test/flutter_test.dart';
import 'package:app_web_soluciones_cloud/data/demo_repositorios.dart';
import 'package:app_web_soluciones_cloud/models/modelos.dart';
import 'package:app_web_soluciones_cloud/features/gestion/panel.dart';

void main() {
  test('Lee fechas antiguas sin inventar cantidades', () {
    final fecha = DateTime(2026, 11, 25, 8);
    final pedido = Pedido.fromMap('NP-0247', {
      'creadoEn': fecha,
      'horaRecojo': '09:30',
      'inicioPicking': fecha.add(const Duration(minutes: 5)),
      'finPicking': fecha.add(const Duration(minutes: 22)),
    });
    expect(pedido.fechaCreacion, fecha);
    expect(pedido.cantidadItems, isNull);
    expect(pedido.horaRecojo, DateTime(2026, 11, 25, 9, 30));
    expect(
      pedido.fechaFinPicking!.difference(pedido.fechaInicioPicking!).inMinutes,
      17,
    );
  });

  test('Completa los datos del ítem y conserva precios ausentes', () {
    final producto = Producto.fromMap('P1', {
      'codigo': 'ARR-1',
      'nombre': 'Arroz',
      'ubicacionId': 'U1',
    });
    final linea = ItemPedido.fromMap('I1', {
      'productoId': 'P1',
      'cantidad': 2,
      'cantidadRecolectada': 1,
    }, producto: producto);
    expect(linea.codigoProducto, 'ARR-1');
    expect(linea.nombreProducto, 'Arroz');
    expect(linea.ubicacionId, 'U1');
    expect(linea.cantidadPendiente, 1);
    expect(linea.subtotal, isNull);
    expect(
      NuevoPedido.calcularTotal([LineaPedido(producto: producto, cantidad: 2)]),
      isNull,
    );
    expect(Pedido.fromMap('P2', {'total': 0}).total, 0);
  });

  test('Supervisor valida, embala y despacha en orden', () async {
    final repo = DemoNinaRepository();
    final p = (await repo.pedidosPorEstado([
      EstadoPedido.preparado,
    ]).first).single;
    final supervisor = usuariosDemo.singleWhere((u) => u.rol == Rol.supervisor);
    await expectLater(
      repo.avanzarPedido(p.id, p.estado, usuariosDemo.first),
      throwsStateError,
    );
    await repo.avanzarPedido(p.id, p.estado, supervisor);
    await expectLater(
      repo.avanzarPedido(p.id, p.estado, supervisor),
      throwsStateError,
    );
    // Un pedido validado no se despacha sin pasar por el embalaje.
    await repo.avanzarPedido(p.id, EstadoPedido.validado, supervisor);
    expect((await repo.pedido(p.id).first)!.estado, EstadoPedido.embalado);
    await expectLater(
      repo.avanzarPedido(p.id, EstadoPedido.validado, supervisor),
      throwsStateError,
    );
    await repo.avanzarPedido(p.id, EstadoPedido.embalado, supervisor);
    final actualizado = (await repo.pedido(p.id).first)!;
    expect(actualizado.estado, EstadoPedido.despachado);
    expect(csvPedidos([actualizado]), contains('"Despachado"'));
  });
  test('Resuelve una incidencia pasando por revisión', () async {
    final repo = DemoNinaRepository();
    final supervisor = usuariosDemo.singleWhere((u) => u.rol == Rol.supervisor);
    final abierta = (await repo.observarIncidencias().first).single;
    await repo.avanzarIncidencia(abierta, supervisor);
    await expectLater(
      repo.avanzarIncidencia(abierta, supervisor),
      throwsStateError,
    );
    final revision = (await repo.observarIncidencias().first).single;
    expect(revision.estado, 'en_revision');
    await repo.avanzarIncidencia(revision, supervisor);
    expect((await repo.observarIncidencias().first).single.estado, 'resuelta');
  });

  test(
    'Rechazar genera una incidencia y bloquea validación y despacho',
    () async {
      final repo = DemoNinaRepository();
      final p = (await repo.pedidosPorEstado([
        EstadoPedido.preparado,
      ]).first).single;
      final supervisor = usuariosDemo.singleWhere(
        (u) => u.rol == Rol.supervisor,
      );
      final incidencia = Incidencia(
        id: '',
        pedidoId: p.id,
        tipo: TipoIncidencia.incorrecto,
        descripcion: 'Producto distinto del solicitado.',
        reportadoPorId: supervisor.uid,
        reportadoPorNombre: supervisor.nombre,
        fecha: DateTime.now(),
      );
      await expectLater(
        repo.rechazarPedido(incidencia, usuariosDemo.first),
        throwsStateError,
      );
      await repo.rechazarPedido(incidencia, supervisor);
      expect((await repo.pedido(p.id).first)?.estado, EstadoPedido.rechazado);
      final vinculadas = (await repo.observarIncidencias().first).where(
        (i) => i.id == p.id,
      );
      expect(vinculadas.single.descripcion, incidencia.descripcion);
      await expectLater(
        repo.avanzarPedido(p.id, EstadoPedido.preparado, supervisor),
        throwsStateError,
      );
      await expectLater(
        repo.avanzarPedido(p.id, EstadoPedido.validado, supervisor),
        throwsStateError,
      );
    },
  );

  test(
    'Pondera métricas por volumen y deja pendiente una medición incompleta',
    () {
      final fecha = DateTime(2026, 11, 29);
      final (productividad, error) = indicadores([
        MetricasDiarias(fecha, 10, 1, 0),
        MetricasDiarias(fecha, 90, 3, 15),
      ]);
      expect(productividad, 25);
      expect(error, 15);
      expect(indicadores([MetricasDiarias(fecha, 10, null, 0)]), (null, 0.0));
      expect(indicadores([]), (null, null));
    },
  );
}
