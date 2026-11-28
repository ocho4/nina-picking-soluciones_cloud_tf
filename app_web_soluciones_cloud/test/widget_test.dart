import 'package:app_web_soluciones_cloud/app.dart';
import 'package:app_web_soluciones_cloud/data/demo_repositorios.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<void> _login(WidgetTester tester, String correo) async {
  await tester.enterText(find.byKey(const Key('login_correo')), correo);
  await tester.enterText(find.byKey(const Key('login_clave')), contrasenaDemo);
  await tester.tap(find.byKey(const Key('login_boton')));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {});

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
}
