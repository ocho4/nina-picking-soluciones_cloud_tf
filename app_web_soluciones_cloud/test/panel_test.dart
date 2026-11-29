import 'package:app_web_soluciones_cloud/core/tema.dart';
import 'package:app_web_soluciones_cloud/data/demo_repositorios.dart';
import 'package:app_web_soluciones_cloud/data/repositorios.dart';
import 'package:app_web_soluciones_cloud/features/gestion/panel.dart';
import 'package:app_web_soluciones_cloud/models/modelos.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

class _PedidosDePrueba extends DemoNinaRepository {
  @override
  Stream<List<Pedido>> pedidos() {
    final hoy = DateTime.now();
    final anterior = hoy.subtract(const Duration(days: 40));
    return Stream.value([
      Pedido.fromMap('PED-HOY', {
        'cliente': 'Pedido actual',
        'fechaCreacion': hoy,
        'estado': 'Pendiente',
      }),
      Pedido.fromMap('PED-ANTIGUO', {
        'cliente': 'Pedido anterior',
        'fechaCreacion': anterior,
        'estado': 'Despachado',
      }),
    ]);
  }
}

void main() {
  testWidgets('Panel móvil filtra estados y copia el mismo período en CSV', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    String? csv;
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        csv = call.arguments['text'] as String;
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );

    await tester.pumpWidget(
      Provider<NinaRepository>.value(
        value: _PedidosDePrueba(),
        child: MaterialApp(
          theme: NinaTema.claro,
          home: const Scaffold(body: Panel()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Despachado'), findsWidgets);
    await tester.tap(find.text('Hoy'));
    await tester.pumpAndSettle();

    expect(find.text('Despachado'), findsNothing);
    expect(find.text('Incidencias sin resolver'), findsOneWidget);
    await tester.tap(find.text('Copiar CSV'));
    await tester.pumpAndSettle();
    expect(csv, contains('PED-HOY'));
    expect(csv, isNot(contains('PED-ANTIGUO')));
    expect(find.text('Reporte copiado.'), findsOneWidget);
  });
}
