import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../config/app_config.dart';
import '../core/errores.dart';
import '../core/validaciones.dart';
import '../models/modelos.dart';
import 'repositorios.dart';

/// Autenticación con Firebase Authentication (correo y contraseña).
/// El rol se lee del documento `usuarios/{uid}` en Firestore.
class FirebaseAuthRepository implements AuthRepository {
  FirebaseAuthRepository({FirebaseAuth? auth, FirebaseFirestore? db})
    : _auth = auth ?? FirebaseAuth.instance,
      _db = db ?? FirebaseFirestore.instance;

  final FirebaseAuth _auth;
  final FirebaseFirestore _db;

  DocumentReference<Map<String, dynamic>> _perfil(String uid) =>
      _db.collection(Colecciones.usuarios).doc(uid);

  @override
  Stream<Usuario?> sesion() {
    return _auth.authStateChanges().asyncMap((user) async {
      if (user == null) return null;
      final doc = await _perfil(user.uid).get();
      final data = doc.data();
      final perfil = data == null ? null : Usuario.fromMap(user.uid, data);
      return perfil?.activo == true ? perfil : null;
    });
  }

  @override
  Future<Usuario> iniciarSesion(String correo, String contrasena) async {
    final cred = await _auth
        .signInWithEmailAndPassword(email: correo.trim(), password: contrasena)
        .timeout(AppConfig.tiempoMaximoRed);
    final uid = cred.user!.uid;
    final doc = await _perfil(uid).get().timeout(AppConfig.tiempoMaximoRed);
    final data = doc.data();
    final usuario = data == null ? null : Usuario.fromMap(uid, data);
    if (usuario == null) {
      await _auth.signOut();
      throw const NinaException(
        'Tu cuenta no tiene un rol asignado. Contacta al supervisor.',
      );
    }
    if (!usuario.activo) {
      await _auth.signOut();
      throw const NinaException('Tu cuenta está desactivada.');
    }
    return usuario;
  }

  @override
  Future<void> cerrarSesion() => _auth.signOut();
}

/// Acceso a Firestore y Cloud Functions para ventas y picking.
class FirebaseNinaRepository implements NinaRepository {
  FirebaseNinaRepository({
    FirebaseFirestore? db,
    FirebaseFunctions? functions,
    this.usarFunciones = AppConfig.usarCloudFunctions,
  }) : _db = db ?? FirebaseFirestore.instance,
       _fn =
           functions ??
           FirebaseFunctions.instanceFor(region: AppConfig.regionFunciones);

  final FirebaseFirestore _db;
  final FirebaseFunctions _fn;
  final bool usarFunciones;

  CollectionReference<Map<String, dynamic>> get _pedidos =>
      _db.collection(Colecciones.pedidos);
  CollectionReference<Map<String, dynamic>> _itemsDe(String id) =>
      _pedidos.doc(id).collection('items');
  String _estado(EstadoPedido estado) =>
      estado == EstadoPedido.preparado ? 'Armado' : estado.etiqueta;
  CollectionReference<Map<String, dynamic>> get _productos =>
      _db.collection(Colecciones.productos);

  Future<Map<String, dynamic>> _llamar(
    String nombre,
    Map<String, dynamic> datos,
  ) async {
    final res = await _fn
        .httpsCallable(nombre)
        .call<dynamic>(datos)
        .timeout(AppConfig.tiempoMaximoRed);
    final d = res.data;
    return d is Map ? Map<String, dynamic>.from(d) : <String, dynamic>{};
  }

  // ---------------- Consultas ----------------

  @override
  Stream<List<Pedido>> pedidos() => _pedidos.snapshots().map(
    (s) =>
        s.docs.map((d) => Pedido.fromMap(d.id, d.data())).toList()
          ..sort((a, b) => b.fechaCreacion.compareTo(a.fechaCreacion)),
  );

  @override
  Stream<List<Pedido>> pedidosPorEstado(List<EstadoPedido> estados) => _pedidos
      .where(
        'estado',
        whereIn: estados.expand((e) => [e.valor, _estado(e)]).toSet().toList(),
      )
      .snapshots()
      .map(
        (s) =>
            s.docs.map((d) => Pedido.fromMap(d.id, d.data())).toList()
              ..sort(Pedido.compararParaPicking),
      );

  @override
  Stream<Pedido?> pedido(String pedidoId) => _pedidos
      .doc(pedidoId)
      .snapshots()
      .map((d) => d.data() == null ? null : Pedido.fromMap(d.id, d.data()!));

  @override
  Stream<List<ItemPedido>> itemsDePedido(String pedidoId) =>
      _itemsDe(pedidoId).snapshots().asyncMap((s) async {
        final necesitaCatalogo = s.docs.any((d) {
          final datos = d.data();
          return datos['codigoProducto'] == null ||
              datos['nombreProducto'] == null ||
              datos['ubicacionId'] == null;
        });
        final catalogo = necesitaCatalogo
            ? {for (final p in await productos()) p.id: p}
            : const <String, Producto>{};
        return [
          for (final d in s.docs)
            ItemPedido.fromMap(
              d.id,
              d.data(),
              producto: catalogo[d.data()['productoId']],
            ),
        ];
      });

  @override
  Future<List<Producto>> productos() async {
    final s = await _productos.get().timeout(AppConfig.tiempoMaximoRed);
    return s.docs.map((d) => Producto.fromMap(d.id, d.data())).toList()
      ..sort((a, b) => a.nombre.compareTo(b.nombre));
  }

  @override
  Future<Map<String, Ubicacion>> ubicaciones() async {
    final s = await _db
        .collection(Colecciones.ubicaciones)
        .get()
        .timeout(AppConfig.tiempoMaximoRed);
    return {for (final d in s.docs) d.id: Ubicacion.fromMap(d.id, d.data())};
  }

  @override
  Stream<List<Producto>> observarProductos() => _productos.snapshots().map(
    (s) =>
        s.docs.map((d) => Producto.fromMap(d.id, d.data())).toList()
          ..sort((a, b) => a.nombre.compareTo(b.nombre)),
  );

  @override
  Stream<Map<String, Ubicacion>> observarUbicaciones() => _db
      .collection(Colecciones.ubicaciones)
      .snapshots()
      .map(
        (s) => {
          for (final d in s.docs) d.id: Ubicacion.fromMap(d.id, d.data()),
        },
      );

  @override
  Future<void> guardarProducto(Producto producto, Usuario usuario) async {
    verificarGerente(usuario);
    final valores = producto.toMap();
    if (producto.id.isEmpty) {
      await _productos
          .add({...valores, 'stock': producto.stock})
          .timeout(AppConfig.tiempoMaximoRed);
    } else {
      await _productos
          .doc(producto.id)
          .update(valores)
          .timeout(AppConfig.tiempoMaximoRed);
    }
  }

  @override
  Future<void> guardarUbicacion(
    Ubicacion ubicacion,
    Usuario usuario, {
    required bool nueva,
  }) async {
    verificarGerente(usuario);
    final ref = _db.collection(Colecciones.ubicaciones).doc(ubicacion.id);
    await _db
        .runTransaction((tx) async {
          final existe = (await tx.get(ref)).exists;
          if (existe == nueva) {
            throw const NinaException(
              'El código de ubicación ya existe o dejó de estar disponible.',
            );
          }
          tx.set(ref, ubicacion.toMap(), SetOptions(merge: true));
        })
        .timeout(AppConfig.tiempoMaximoRed);
  }

  @override
  Stream<List<MetricasDiarias>> metricas() => _db
      .collection(Colecciones.metricas)
      .snapshots()
      .map(
        (snap) => [
          for (final doc in snap.docs)
            if (leerFecha(doc.data()['fecha']) ?? DateTime.tryParse(doc.id)
                case final DateTime fecha)
              MetricasDiarias(
                fecha,
                (doc.data()['pedidosArmados'] as num?)?.toDouble(),
                (doc.data()['horasDespacho'] as num?)?.toDouble(),
                (doc.data()['pedidosConError'] as num?)?.toDouble(),
              ),
        ],
      );

  // ---------------- Ventas ----------------

  @override
  Future<String> registrarPedido(NuevoPedido pedido, Usuario vendedor) async {
    final error = Validaciones.nuevoPedido(pedido);
    if (error != null) throw NinaException(error);

    if (usarFunciones) {
      final r = await _llamar(Funciones.registrarPedido, {
        ...pedido.toPayload(),
        'operacionId': nuevoIdOperacion(vendedor.uid),
      });
      return '${r['pedidoId'] ?? ''}';
    }

    // Modo directo (desarrollo): transacción que valida stock y crea
    // el pedido con sus ítems de forma atómica.
    final pedidoRef = _pedidos.doc();
    await _db
        .runTransaction((tx) async {
          final productos = <Producto>[];
          for (final l in pedido.lineas) {
            final snap = await tx.get(_productos.doc(l.producto.id));
            if (!snap.exists) {
              throw NinaException('${l.producto.nombre} ya no existe.');
            }
            final p = Producto.fromMap(snap.id, snap.data()!);
            if (p.stock < l.cantidad) {
              throw NinaException(
                'Stock insuficiente de ${p.nombre} '
                '(disponible: ${p.stock}).',
              );
            }
            productos.add(p);
          }
          tx.set(pedidoRef, {
            'codigo': _codigoPedido(),
            'cliente': pedido.cliente.trim(),
            'telefonoCliente': pedido.telefonoCliente,
            'canal': pedido.canal.valor,
            'prioridad': pedido.prioridad.valor,
            'horaRecojo': Timestamp.fromDate(pedido.horaRecojo),
            'estado': _estado(EstadoPedido.pendiente),
            'vendedorUid': vendedor.uid,
            'vendedorNombre': vendedor.nombre,
            'operarioUid': null,
            'almaceneroNombre': null,
            'total': NuevoPedido.calcularTotal([
              for (var i = 0; i < pedido.lineas.length; i++)
                LineaPedido(
                  producto: productos[i],
                  cantidad: pedido.lineas[i].cantidad,
                ),
            ]),
            'cantidadItems': pedido.lineas.length,
            'observaciones': pedido.observaciones,
            'fechaCreacion': FieldValue.serverTimestamp(),
          });
          for (var i = 0; i < pedido.lineas.length; i++) {
            final l = pedido.lineas[i];
            final p = productos[i];
            tx.set(_itemsDe(pedidoRef.id).doc(), {
              'pedidoId': pedidoRef.id,
              'productoId': p.id,
              'codigoProducto': p.codigo,
              'nombreProducto': p.nombre,
              'cantidad': l.cantidad,
              'cantidadRecolectada': 0,
              'estado': 'Pendiente',
              'precioUnitario': p.precio,
              'ubicacionId': p.ubicacionId,
            });
          }
        })
        .timeout(AppConfig.tiempoMaximoRed);
    return pedidoRef.id;
  }

  String _codigoPedido() {
    final n = DateTime.now();
    String d(int v) => v.toString().padLeft(2, '0');
    return 'PED-${n.year % 100}${d(n.month)}${d(n.day)}-'
        '${d(n.hour)}${d(n.minute)}${d(n.second)}';
  }

  // ---------------- Picking ----------------

  @override
  Future<void> tomarPedido(String pedidoId, Usuario almacenero) async {
    if (usarFunciones) {
      await _llamar(Funciones.tomarPedido, {'pedidoId': pedidoId});
      return;
    }
    await _db
        .runTransaction((tx) async {
          final ref = _pedidos.doc(pedidoId);
          final snap = await tx.get(ref);
          if (!snap.exists) throw const NinaException('El pedido no existe.');
          final p = Pedido.fromMap(snap.id, snap.data()!);
          if (p.estado != EstadoPedido.pendiente) {
            throw const NinaException(
              'Este pedido ya fue tomado por otro almacenero.',
            );
          }
          tx.update(ref, {
            'estado': _estado(EstadoPedido.enPreparacion),
            'operarioUid': almacenero.uid,
            'almaceneroNombre': almacenero.nombre,
            'fechaInicioPicking': FieldValue.serverTimestamp(),
          });
        })
        .timeout(AppConfig.tiempoMaximoRed);
  }

  @override
  Future<void> confirmarRecoleccion({
    required String pedidoId,
    required String itemId,
    required String codigoLeido,
    required int cantidad,
    required Usuario almacenero,
  }) async {
    if (usarFunciones) {
      await _llamar(Funciones.confirmarRecoleccion, {
        'pedidoId': pedidoId,
        'itemId': itemId,
        'codigoProducto': codigoLeido.trim().toUpperCase(),
        'cantidad': cantidad,
        'operacionId': nuevoIdOperacion(almacenero.uid),
      });
      return;
    }
    // Modo directo: transacción que suma lo recolectado y descuenta el stock
    // una sola vez (nunca supera la cantidad solicitada).
    await _db
        .runTransaction((tx) async {
          final pedidoSnap = await tx.get(_pedidos.doc(pedidoId));
          final itemRef = _itemsDe(pedidoId).doc(itemId);
          final itemSnap = await tx.get(itemRef);
          if (!pedidoSnap.exists || !itemSnap.exists) {
            throw const NinaException('El pedido o el producto ya no existe.');
          }
          final p = Pedido.fromMap(pedidoSnap.id, pedidoSnap.data()!);
          _verificarResponsable(p, almacenero);
          final itemDatos = itemSnap.data()!;
          final prodRef = _productos.doc('${itemDatos['productoId']}');
          final prodSnap = await tx.get(prodRef);
          if (!prodSnap.exists) {
            throw const NinaException('El producto no existe.');
          }
          final prod = Producto.fromMap(prodSnap.id, prodSnap.data()!);
          final item = ItemPedido.fromMap(
            itemSnap.id,
            itemDatos,
            producto: prod,
          );
          final error = Validaciones.confirmacionRecoleccion(
            item: item,
            codigoLeido: codigoLeido,
            cantidad: cantidad,
          );
          if (error != null) throw NinaException(error);

          if (prod.stock < cantidad) {
            throw NinaException(
              'Stock insuficiente de ${item.nombreProducto} '
              '(sistema: ${prod.stock}). Registra una incidencia.',
            );
          }
          final recolectada = item.cantidadRecolectada + cantidad;
          tx.update(itemRef, {
            'cantidadRecolectada': recolectada,
            'estado': recolectada == item.cantidadSolicitada
                ? 'Recolectado'
                : 'Pendiente',
          });
          tx.update(prodRef, {'stock': FieldValue.increment(-cantidad)});
        })
        .timeout(AppConfig.tiempoMaximoRed);
  }

  @override
  Future<void> finalizarPreparacion(String pedidoId, Usuario almacenero) async {
    if (usarFunciones) {
      await _llamar(Funciones.finalizarPreparacion, {'pedidoId': pedidoId});
      return;
    }
    final itemsSnap = await _itemsDe(pedidoId)
        .get()
        .timeout(AppConfig.tiempoMaximoRed);
    await _db
        .runTransaction((tx) async {
          final ref = _pedidos.doc(pedidoId);
          final snap = await tx.get(ref);
          if (!snap.exists) throw const NinaException('El pedido no existe.');
          _verificarResponsable(
            Pedido.fromMap(snap.id, snap.data()!),
            almacenero,
          );
          final items = <ItemPedido>[];
          for (final d in itemsSnap.docs) {
            final s = await tx.get(d.reference);
            items.add(ItemPedido.fromMap(s.id, s.data()!));
          }
          final error = Validaciones.finalizarPreparacion(items);
          if (error != null) throw NinaException(error);
          tx.update(ref, {
            'estado': _estado(EstadoPedido.preparado),
            'fechaFinPicking': FieldValue.serverTimestamp(),
          });
        })
        .timeout(AppConfig.tiempoMaximoRed);
  }

  void _verificarResponsable(Pedido p, Usuario u) {
    if (p.estado != EstadoPedido.enPreparacion) {
      throw NinaException(
        'El pedido está "${p.estado.etiqueta}" y ya no '
        'puede modificarse.',
      );
    }
    if (p.almaceneroId != u.uid) {
      throw const NinaException('Este pedido está asignado a otro almacenero.');
    }
  }

  // ---------------- Incidencias ----------------

  @override
  Future<void> registrarIncidencia(Incidencia incidencia) async {
    await _db
        .collection(Colecciones.incidencias)
        .add({
          ...incidencia.toMap(),
          'reportadoPor': incidencia.reportadoPorId,
          'fecha': FieldValue.serverTimestamp(),
        })
        .timeout(AppConfig.tiempoMaximoRed);
  }

  @override
  Stream<List<Incidencia>> observarIncidencias() => _db
      .collection(Colecciones.incidencias)
      .snapshots()
      .map(
        (s) =>
            s.docs.map((d) => Incidencia.fromMap(d.id, d.data())).toList()
              ..sort((a, b) => b.fecha.compareTo(a.fecha)),
      );

  @override
  Future<void> avanzarIncidencia(Incidencia incidencia, Usuario u) async {
    final nuevo = siguienteIncidencia(incidencia.estado, u);
    final ref = _db.collection(Colecciones.incidencias).doc(incidencia.id);
    await _db.runTransaction((tx) async {
      final datos = (await tx.get(ref)).data();
      if (datos == null ||
          Incidencia.fromMap(ref.id, datos).estado != incidencia.estado) {
        throw StateError('La incidencia cambió.');
      }
      tx.update(ref, {
        'estado': nuevo,
        'atendidoPor': u.uid,
        'fechaActualizacion': FieldValue.serverTimestamp(),
      });
    });
  }

  @override
  Future<void> avanzarPedido(String id, EstadoPedido origen, Usuario u) async {
    final nuevo = siguientePedido(origen, u);
    final ref = _pedidos.doc(id);
    final lineas = origen == EstadoPedido.preparado
        ? await _itemsDe(id).get()
        : null;
    await _db.runTransaction((tx) async {
      final datos = (await tx.get(ref)).data();
      if (datos == null || Pedido.fromMap(id, datos).estado != origen) {
        throw StateError('El pedido cambió.');
      }
      if (lineas != null) {
        final items = <ItemPedido>[];
        for (final d in lineas.docs) {
          final actual = (await tx.get(d.reference)).data();
          if (actual == null) {
            throw StateError('Las líneas del pedido cambiaron.');
          }
          items.add(ItemPedido.fromMap(d.id, actual));
        }
        verificarCantidades(items);
      }
      tx.update(ref, {
        'estado': _estado(nuevo),
        'supervisorUid': u.uid,
        (nuevo == EstadoPedido.validado ? 'fechaValidacion' : 'fechaDespacho'):
            FieldValue.serverTimestamp(),
      });
    });
  }

  @override
  Future<void> rechazarPedido(Incidencia incidencia, Usuario usuario) async {
    verificarRechazo(incidencia, usuario);
    final pedido = _pedidos.doc(incidencia.pedidoId);
    final reporte = _db.collection(Colecciones.incidencias).doc(pedido.id);
    await _db
        .runTransaction((tx) async {
          final datos = (await tx.get(pedido)).data();
          final registrada = await tx.get(reporte);
          if (datos == null ||
              Pedido.fromMap(pedido.id, datos).estado !=
                  EstadoPedido.preparado ||
              registrada.exists) {
            throw const NinaException('El pedido ya no admite el rechazo.');
          }
          tx.set(reporte, {
            ...incidencia.toMap(),
            'reportadoPor': usuario.uid,
            'fecha': FieldValue.serverTimestamp(),
          });
          tx.update(pedido, {
            'estado': _estado(EstadoPedido.rechazado),
            'supervisorUid': usuario.uid,
            'fechaRechazo': FieldValue.serverTimestamp(),
            'incidenciaRechazoId': reporte.id,
          });
        })
        .timeout(AppConfig.tiempoMaximoRed);
  }
}
