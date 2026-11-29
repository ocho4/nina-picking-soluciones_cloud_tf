import 'package:flutter_test/flutter_test.dart';
import 'package:app_web_soluciones_cloud/data/demo_repositorios.dart';
import 'package:app_web_soluciones_cloud/models/modelos.dart';
import 'package:app_web_soluciones_cloud/features/gestion/panel.dart';

void main() {
  test('Supervisor valida y despacha en orden', () async {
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
    await repo.avanzarPedido(p.id, EstadoPedido.validado, supervisor);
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
}
