import 'package:app_web_soluciones_cloud/app.dart';
import 'package:app_web_soluciones_cloud/data/demo_repositorios.dart';
import 'package:app_web_soluciones_cloud/features/ventas/pedido_detalle_screen.dart';
import 'package:app_web_soluciones_cloud/models/modelos.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:app_web_soluciones_cloud/data/repositorios.dart';

class _PedidoSinDatos extends DemoNinaRepository {
  @override
  Stream<Pedido?> pedido(String pedidoId) => Stream.value(
    Pedido.fromMap(pedidoId, {
      'cliente': 'Restaurante de prueba',
      'creadoEn': DateTime(2026, 11, 25, 8, 45),
      'horaRecojo': '12:00',
      'total': 0,
    }),
  );

  @override
  Stream<List<ItemPedido>> itemsDePedido(String pedidoId) => Stream.value([]);
}

Future<void> _login(WidgetTester tester, String correo) async {
  await tester.enterText(find.byKey(const Key('login_correo')), correo);
  await tester.enterText(find.byKey(const Key('login_clave')), contrasenaDemo);
  await tester.tap(find.byKey(const Key('login_boton')));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {});

  testWidgets('Detalle distingue datos ausentes de un importe de cero', (tester) async {
    tester.view.physicalSize = const Size(380, 850);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      Provider<NinaRepository>.value(
        value: _PedidoSinDatos(),
        child: const MaterialApp(home: PedidoDetalleScreen(pedidoId: 'NP-TEST')),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('25/11/2026 08:45'), findsOneWidget);
    expect(find.text('No registrado'), findsOneWidget);
    expect(find.text('Este pedido no tiene productos registrados'), findsOneWidget);
    expect(find.text('Importe no registrado'), findsOneWidget);
    expect(find.text('S/ 0.00'), findsNothing);
  });

  testWidgets('Login incorrecto muestra error', (tester) async {
    await tester.pumpWidget(NinaApp(auth: DemoAuthRepository(), repo: DemoNinaRepository()));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('login_correo')), 'vendedor@nina.pe');
    await tester.enterText(find.byKey(const Key('login_clave')), 'claveMala');
    await tester.tap(find.byKey(const Key('login_boton')));
    await tester.pumpAndSettle();
    expect(find.text('Correo o contraseña incorrectos.'), findsOneWidget);
  });

  testWidgets('Vendedor ve Ventas pero no Picking, y cierra sesión', (tester) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(NinaApp(auth: DemoAuthRepository(), repo: DemoNinaRepository()));
    await tester.pumpAndSettle();
    await _login(tester, 'vendedor@nina.pe');

    expect(find.byKey(const Key('boton_nuevo_pedido')), findsOneWidget);
    expect(find.text('Bodega Don Lucho'), findsOneWidget);
    expect(find.text('Picking'), findsNothing);

    await tester.tap(find.byKey(const Key('boton_salir')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Salir'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('login_boton')), findsOneWidget);
  });

  testWidgets('Almacenero ve Picking y no puede registrar pedidos', (tester) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(NinaApp(auth: DemoAuthRepository(), repo: DemoNinaRepository()));
    await tester.pumpAndSettle();
    await _login(tester, 'almacenero@nina.pe');

    expect(find.text('Por preparar'), findsOneWidget);
    expect(find.byKey(const Key('boton_nuevo_pedido')), findsNothing);
    // El pedido de prioridad alta aparece primero.
    expect(find.text('Bodega Don Lucho'), findsOneWidget);
  });

  testWidgets('Inventario muestra la edición al volver a la lista', (tester) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(NinaApp(auth: DemoAuthRepository(), repo: DemoNinaRepository()));
    await tester.pumpAndSettle();
    await _login(tester, 'gerente@nina.pe');
    await tester.tap(find.text('Inventario'));
    await tester.pumpAndSettle();
    final producto = find.text('Arroz extra 5 kg');
    await tester.ensureVisible(producto);
    await tester.tap(producto);
    await tester.pumpAndSettle();
    final nombre = find.byWidgetPredicate(
      (widget) => widget is TextField && widget.decoration?.labelText == 'Nombre',
    );
    await tester.enterText(nombre, 'Arroz extra actualizado');
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(find.text('Arroz extra actualizado'), findsOneWidget);
    expect(producto, findsNothing);
  });

  testWidgets('El código de cámara llega a la confirmación de picking', (tester) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const canal = MethodChannel('nina_picking/escaner');
    final mensajero = tester.binding.defaultBinaryMessenger;
    mensajero.setMockMethodCallHandler(canal, (llamada) async {
      expect(llamada.method, 'escanear');
      return 'NIN-002';
    });
    addTearDown(() => mensajero.setMockMethodCallHandler(canal, null));

    await tester.pumpWidget(NinaApp(auth: DemoAuthRepository(), repo: DemoNinaRepository()));
    await tester.pumpAndSettle();
    await _login(tester, 'almacenero@nina.pe');
    await tester.tap(find.text('Mis pedidos'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continuar'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Escanear con la cámara'));
    await tester.pumpAndSettle();

    final campo = tester.widget<TextField>(find.byKey(const Key('dialogo_codigo')));
    expect(campo.controller?.text, 'NIN-002');
  });
}
