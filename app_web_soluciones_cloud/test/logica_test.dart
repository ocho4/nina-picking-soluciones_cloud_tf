import 'package:app_web_soluciones_cloud/core/errores.dart';
import 'package:app_web_soluciones_cloud/core/formato.dart';
import 'package:app_web_soluciones_cloud/core/validaciones.dart';
import 'package:app_web_soluciones_cloud/data/demo_repositorios.dart';
import 'package:app_web_soluciones_cloud/features/ventas/ventas_lista_screen.dart';
import 'package:app_web_soluciones_cloud/models/modelos.dart';
import 'package:flutter_test/flutter_test.dart';

const _producto = Producto(
  id: 'P1', codigo: 'NIN-001', nombre: 'Arroz', categoria: 'Abarrotes',
  precio: 10, stock: 5, stockMinimo: 1, ubicacionId: 'U1',
);

const _item = ItemPedido(
  id: 'i1', pedidoId: 'p1', productoId: 'P1', codigoProducto: 'NIN-001',
  nombreProducto: 'Arroz', cantidadSolicitada: 4, cantidadRecolectada: 1,
  precioUnitario: 10, ubicacionId: 'U1',
);

void main() {
  group('Validaciones de pedido', () {
    test('rechaza cantidades 0, negativas o mayores al stock', () {
      expect(Validaciones.cantidadPedido(0, _producto), isNotNull);
      expect(Validaciones.cantidadPedido(-2, _producto), isNotNull);
      expect(Validaciones.cantidadPedido(6, _producto), isNotNull);
      expect(Validaciones.cantidadPedido(5, _producto), isNull);
    });

    test('pedido sin cliente, sin productos o con hora pasada es inválido', () {
      final ahora = DateTime(2026, 11, 28, 10);
      NuevoPedido p({String cliente = 'Ana', List<LineaPedido>? lineas, DateTime? hora}) => NuevoPedido(
            cliente: cliente,
            canal: CanalVenta.presencial,
            prioridad: Prioridad.media,
            horaRecojo: hora ?? ahora.add(const Duration(hours: 1)),
            lineas: lineas ?? [LineaPedido(producto: _producto, cantidad: 2)],
          );
      expect(Validaciones.nuevoPedido(p(), ahora: ahora), isNull);
      expect(Validaciones.nuevoPedido(p(cliente: ' '), ahora: ahora), isNotNull);
      expect(Validaciones.nuevoPedido(p(lineas: []), ahora: ahora), isNotNull);
      expect(Validaciones.nuevoPedido(p(hora: ahora.subtract(const Duration(hours: 1))), ahora: ahora),
          isNotNull);
    });
  });

  group('Validaciones de picking', () {
    test('el código debe coincidir con el producto', () {
      expect(Validaciones.confirmacionRecoleccion(item: _item, codigoLeido: 'NIN-999', cantidad: 1),
          contains('no corresponde'));
      expect(Validaciones.confirmacionRecoleccion(item: _item, codigoLeido: 'nin-001', cantidad: 1), isNull);
    });

    test('no permite recolectar más de lo pendiente ni cantidades <= 0', () {
      expect(Validaciones.confirmacionRecoleccion(item: _item, codigoLeido: 'NIN-001', cantidad: 4), isNotNull);
      expect(Validaciones.confirmacionRecoleccion(item: _item, codigoLeido: 'NIN-001', cantidad: 0), isNotNull);
      expect(Validaciones.confirmacionRecoleccion(item: _item, codigoLeido: 'NIN-001', cantidad: 3), isNull);
    });

    test('no se puede finalizar con productos incompletos', () {
      expect(Validaciones.finalizarPreparacion([_item]), isNotNull);
      expect(Validaciones.finalizarPreparacion([_item.copyWith(cantidadRecolectada: 4)]), isNull);
    });
  });

  group('Flujo completo en el repositorio demo', () {
    test('vendedor registra → almacenero toma, recolecta y finaliza; stock baja una sola vez', () async {
      final repo = DemoNinaRepository();
      final vend = usuariosDemo[0];
      final alm = usuariosDemo[1];
      final otro = usuariosDemo[2];
      final productos = await repo.productos();
      final arroz = productos.firstWhere((p) => p.codigo == 'NIN-001');

      final id = await repo.registrarPedido(
        NuevoPedido(
          cliente: 'Cliente prueba',
          canal: CanalVenta.whatsapp,
          prioridad: Prioridad.alta,
          horaRecojo: DateTime.now().add(const Duration(hours: 2)),
          lineas: [LineaPedido(producto: arroz, cantidad: 2)],
        ),
        vend,
      );

      // Aparece en la lista del almacenero.
      final pendientes = await repo.pedidosPorEstado([EstadoPedido.pendiente]).first;
      expect(pendientes.any((p) => p.id == id), isTrue);

      await repo.tomarPedido(id, alm);
      // Otro usuario no puede tomarlo de nuevo.
      await expectLater(repo.tomarPedido(id, otro), throwsA(isA<NinaException>()));

      final item = (await repo.itemsDePedido(id).first).single;
      // Otro almacenero no puede confirmar.
      await expectLater(
        repo.confirmarRecoleccion(pedidoId: id, itemId: item.id, codigoLeido: 'NIN-001', cantidad: 1, almacenero: otro),
        throwsA(isA<NinaException>()),
      );
      // No puede finalizar incompleto.
      await expectLater(repo.finalizarPreparacion(id, alm), throwsA(isA<NinaException>()));

      await repo.confirmarRecoleccion(pedidoId: id, itemId: item.id, codigoLeido: 'NIN-001', cantidad: 2, almacenero: alm);
      // Un segundo intento (duplicado) se rechaza y no descuenta stock.
      await expectLater(
        repo.confirmarRecoleccion(pedidoId: id, itemId: item.id, codigoLeido: 'NIN-001', cantidad: 2, almacenero: alm),
        throwsA(isA<NinaException>()),
      );
      final arrozDespues = (await repo.productos()).firstWhere((p) => p.codigo == 'NIN-001');
      expect(arrozDespues.stock, arroz.stock - 2);

      await repo.finalizarPreparacion(id, alm);
      final pedido = await repo.pedido(id).first;
      expect(pedido!.estado, EstadoPedido.preparado);
    });
  });

  test('Filtro de ventas por texto, estado y prioridad', () {
    Pedido p(String id, String cliente, EstadoPedido e, Prioridad pr) => Pedido(
          id: id, codigo: 'PED-$id', cliente: cliente, canal: CanalVenta.presencial,
          prioridad: pr, horaRecojo: DateTime(2026), estado: e, vendedorId: 'v',
          vendedorNombre: 'V', total: 10, cantidadItems: 1, fechaCreacion: DateTime(2026),
        );
    final lista = [
      p('1', 'Bodega Lucho', EstadoPedido.pendiente, Prioridad.alta),
      p('2', 'Minimarket Rosa', EstadoPedido.despachado, Prioridad.baja),
    ];
    final f = FiltroVentas()..texto = 'lucho';
    expect(f.aplicar(lista, uid: 'v').map((e) => e.id), ['1']);
    f
      ..texto = ''
      ..estado = EstadoPedido.despachado;
    expect(f.aplicar(lista, uid: 'v').map((e) => e.id), ['2']);
    f
      ..estado = null
      ..prioridad = Prioridad.alta;
    expect(f.aplicar(lista, uid: 'v').map((e) => e.id), ['1']);
  });

  test('Montos en soles con formato peruano', () {
    expect(Formato.soles(424.9), 'S/ 424.90');
    expect(Formato.soles(1234.5), 'S/ 1,234.50');
  });
}
