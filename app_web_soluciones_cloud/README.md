# Nina Picking – App móvil (Flutter)

Aplicación de Negocios Nina S.A.C. para ventas y preparación de pedidos (picking guiado).
Plataformas: **Android** (APK) y **Web**.

Parte desarrollada por Ochoa: estructura base, tema visual, autenticación por roles,
módulo de ventas y módulo de picking guiado.

## Ejecutar

```
flutter pub get
flutter run -d chrome          # web
flutter run                    # Android (emulador o celular conectado)
flutter test                   # pruebas
```

Por defecto corre en **modo demo** (datos en memoria, sin Firebase). Usuarios de prueba
(contraseña `nina1234`): `vendedor@nina.pe`, `almacenero@nina.pe`, `supervisor@nina.pe`,
`gerente@nina.pe`. En la pantalla de login hay botones para rellenarlos.

## Conectar con Firebase

La entrega usa Firebase Authentication y Firestore directamente mediante el SDK. Las operaciones se rigen por `firestore.rules`.

1. Pedir a Favio que te agregue al proyecto de Firebase de Nina Picking.
2. Instalar herramientas y generar la configuración:
   ```
   npm install -g firebase-tools
   firebase login
   dart pub global activate flutterfire_cli
   flutterfire configure --platforms=android,web
   ```
   Esto reemplaza `lib/firebase_options.dart`.
3. Ejecutar con Firebase:
   ```
   flutter run -d chrome --dart-define=USAR_FIREBASE=true
   ```
   (o cambiar `defaultValue` de `usarFirebase` a `true` en `lib/config/app_config.dart`).

Lo que la app espera del backend está en [docs/CONTRATO_BACKEND.md](docs/CONTRATO_BACKEND.md).

## Estructura

```
lib/
  main.dart                  arranque: elige Firebase o modo demo
  app.dart                   MaterialApp, providers, login ↔ inicio
  config/app_config.dart     interruptores, nombres de colecciones y funciones
  firebase_options.dart      lo genera flutterfire configure
  core/                      tema (colores), widgets comunes, errores, validaciones, permisos
  models/                    Usuario, Producto, Ubicacion, Pedido, ItemPedido, Incidencia
  data/                      repositorios: interfaz, Firebase, demo
  features/
    auth/                    login y sesión
    home/                    navegación por rol (registro de módulos)
    ventas/                  listado + filtros, nuevo pedido, detalle
    picking/                 pedidos por preparar, picking guiado
    incidencias/             formulario rápido de incidencia
test/                        pruebas de validaciones, flujo completo y pantallas
```

## Para Martin (integrante 3)

- Sus módulos se registran en `lib/features/home/home_shell.dart` (lista `modulos`):
  reemplazar cada `_ModuloPendiente(...)` por su pantalla.
- Usar `NinaColores`, `NinaTema`, `Etiqueta`, `EtiquetaEstado`, `VistaMensaje`,
  `ejecutarConMensajes` y `mensajeDeError` (carpeta `core/`) para mantener el mismo diseño.
- Permisos de visibilidad por rol: `lib/core/permisos.dart`.
- Acceder a datos con `context.read<NinaRepository>()`; agregar sus métodos a la interfaz
  `lib/data/repositorios.dart` y a las dos implementaciones.
- APK: `flutter build apk --release --dart-define=USAR_FIREBASE=true`.
