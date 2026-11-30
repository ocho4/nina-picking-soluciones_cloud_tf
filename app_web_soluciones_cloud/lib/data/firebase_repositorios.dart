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
      _pedidos.doc(id).collection(Colecciones.itemsPedido);
  String _estado(EstadoPedido estado) =>
      estado == EstadoPedido.preparado ? 'Armado' : estado.etiqueta;
  CollectionReference<Map<String, dynamic>> get _productos =>
      _db.collection(Colecciones.productos);
  CollectionReference<Map<String, dynamic>> get _reservas =>
      _db.collection(Colecciones.reservas);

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

  @override
  Future<List<Usuario>> usuarios() async {
    final s = await _db
        .collection(Colecciones.usuarios)
        .get()
        .timeout(AppConfig.tiempoMaximoRed);
    return [
      for (final d in s.docs)
        if (Usuario.fromMap(d.id, d.data()) case final Usuario u) u,
    ];
  }

  // ---------------- Ventas ----------------

  /// Escribe el pedido y sus ítems dentro de [tx]. Conserva el precio del
  /// catálogo y guarda `resumenItems` para la priorización por stock.
  void _escribirPedido(
    Transaction tx,
    DocumentReference<Map<String, dynamic>> pedidoRef, {
    required String cliente,
    required String? telefono,
    required CanalVenta canal,
    required Prioridad prioridad,
    required DateTime horaRecojo,
    required Usuario vendedor,
    required List<Producto> productos,
    required List<int> cantidades,
    String? observaciones,
    String? reservaId,
  }) {
    tx.set(pedidoRef, {
      'codigo': codigoPorFecha('PED'),
      'cliente': cliente.trim(),
      'telefonoCliente': telefono,
      'canal': canal.valor,
      'prioridad': prioridad.valor,
      'horaRecojo': Timestamp.fromDate(horaRecojo),
      'estado': _estado(EstadoPedido.pendiente),
      'vendedorUid': vendedor.uid,
      'vendedorNombre': vendedor.nombre,
      'operarioUid': null,
      'almaceneroNombre': null,
      'total': NuevoPedido.calcularTotal([
        for (var i = 0; i < productos.length; i++)
          LineaPedido(producto: productos[i], cantidad: cantidades[i]),
      ]),
      'cantidadItems': productos.length,
      'resumenItems': {
        for (var i = 0; i < productos.length; i++)
          productos[i].id: cantidades[i],
      },
      'observaciones': observaciones,
      'reservaId': reservaId,
      'contingencia': false,
      'fechaCreacion': FieldValue.serverTimestamp(),
    });
    for (var i = 0; i < productos.length; i++) {
      final p = productos[i];
      tx.set(_itemsDe(pedidoRef.id).doc(), {
        'pedidoId': pedidoRef.id,
        'productoId': p.id,
        'codigoProducto': p.codigo,
        'nombreProducto': p.nombre,
        'cantidad': cantidades[i],
        'cantidadRecolectada': 0,
        'estado': 'Pendiente',
        'precioUnitario': p.precio,
        'ubicacionId': p.ubicacionId,
      });
    }
  }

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

    // Transacción que valida el stock disponible (descontando reservas) y
    // crea el pedido con sus ítems de forma atómica.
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
            if (p.disponible < l.cantidad) {
              throw NinaException(
                'Stock insuficiente de ${p.nombre} '
                '(disponible: ${p.disponible}).',
              );
            }
            productos.add(p);
          }
          _escribirPedido(
            tx,
            pedidoRef,
            cliente: pedido.cliente,
            telefono: pedido.telefonoCliente,
            canal: pedido.canal,
            prioridad: pedido.prioridad,
            horaRecojo: pedido.horaRecojo,
            vendedor: vendedor,
            productos: productos,
            cantidades: [for (final l in pedido.lineas) l.cantidad],
            observaciones: pedido.observaciones,
          );
        })
        .timeout(AppConfig.tiempoMaximoRed);
    return pedidoRef.id;
  }

  // ---------------- Picking ----------------

  @override
  Future<void> tomarPedido(
    String pedidoId,
    Usuario almacenero, {
    bool contingencia = false,
  }) async {
    if (usarFunciones) {
      await _llamar(Funciones.tomarPedido, {
        'pedidoId': pedidoId,
        'contingencia': contingencia,
      });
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
            'contingencia': contingencia,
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
      final campoFecha = switch (nuevo) {
        EstadoPedido.validado => 'fechaValidacion',
        EstadoPedido.embalado => 'fechaEmbalaje',
        _ => 'fechaDespacho',
      };
      tx.update(ref, {
        'estado': _estado(nuevo),
        'supervisorUid': u.uid,
        campoFecha: FieldValue.serverTimestamp(),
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

  // ---------------- Reservas ----------------

  @override
  Stream<List<Reserva>> reservas() => _reservas.snapshots().map(
    (s) =>
        s.docs.map((d) => Reserva.fromMap(d.id, d.data())).toList()
          ..sort((a, b) => b.fechaCreacion.compareTo(a.fechaCreacion)),
  );

  @override
  Future<String> registrarReserva(
    NuevaReserva reserva,
    Usuario vendedor,
  ) async {
    verificarVendedor(vendedor);
    final error = Validaciones.nuevaReserva(reserva);
    if (error != null) throw NinaException(error);
    final ref = _reservas.doc();
    final ahora = DateTime.now();
    await _db
        .runTransaction((tx) async {
          final productos = <Producto>[];
          for (final l in reserva.lineas) {
            final snap = await tx.get(_productos.doc(l.producto.id));
            if (!snap.exists) {
              throw NinaException('${l.producto.nombre} ya no existe.');
            }
            final p = Producto.fromMap(snap.id, snap.data()!);
            if (p.disponible < l.cantidad) {
              throw NinaException(
                'Stock insuficiente de ${p.nombre} '
                '(disponible: ${p.disponible}).',
              );
            }
            productos.add(p);
          }
          final total = NuevoPedido.calcularTotal([
            for (var i = 0; i < productos.length; i++)
              LineaPedido(
                producto: productos[i],
                cantidad: reserva.lineas[i].cantidad,
              ),
          ]);
          if (total == null ||
              reserva.adelanto + 0.005 < Validaciones.adelantoMinimo(total) ||
              reserva.adelanto > total) {
            throw const NinaException(
              'El adelanto debe ser al menos el 20 % del total.',
            );
          }
          for (var i = 0; i < productos.length; i++) {
            final p = productos[i];
            tx.update(_productos.doc(p.id), {
              'stockReservado': p.stockReservado + reserva.lineas[i].cantidad,
            });
          }
          tx.set(ref, {
            'codigo': codigoPorFecha('RES', ahora),
            'cliente': reserva.cliente.trim(),
            'telefonoCliente': reserva.telefonoCliente,
            'canal': reserva.canal.valor,
            'lineas': {
              for (final l in reserva.lineas) l.producto.id: l.cantidad,
            },
            'total': total,
            'adelanto': reserva.adelanto,
            'estado': EstadoReserva.activa.valor,
            'vendedorUid': vendedor.uid,
            'vendedorNombre': vendedor.nombre,
            'fechaCreacion': FieldValue.serverTimestamp(),
            'venceEn': Timestamp.fromDate(ahora.add(Reserva.duracion)),
          });
        })
        .timeout(AppConfig.tiempoMaximoRed);
    return ref.id;
  }

  /// Lee la reserva y sus productos dentro de [tx] y verifica que siga activa.
  Future<(Reserva, List<Producto>)> _leerReserva(
    Transaction tx,
    String id,
  ) async {
    final snap = await tx.get(_reservas.doc(id));
    if (!snap.exists) throw const NinaException('La reserva no existe.');
    final reserva = Reserva.fromMap(snap.id, snap.data()!);
    if (!reserva.abierta) {
      throw const NinaException('La reserva ya fue cerrada.');
    }
    final productos = <Producto>[];
    for (final productoId in reserva.lineas.keys) {
      final p = await tx.get(_productos.doc(productoId));
      if (!p.exists) throw const NinaException('Un producto ya no existe.');
      productos.add(Producto.fromMap(p.id, p.data()!));
    }
    return (reserva, productos);
  }

  @override
  Future<void> liberarReserva(Reserva reserva, Usuario usuario) async {
    verificarLiberacion(reserva, usuario);
    await _db
        .runTransaction((tx) async {
          final (actual, productos) = await _leerReserva(tx, reserva.id);
          for (final p in productos) {
            final restante = p.stockReservado - actual.lineas[p.id]!;
            tx.update(_productos.doc(p.id), {
              'stockReservado': restante < 0 ? 0 : restante,
            });
          }
          tx.update(_reservas.doc(reserva.id), {
            'estado': EstadoReserva.liberada.valor,
            'cerradoPor': usuario.uid,
            'fechaCierre': FieldValue.serverTimestamp(),
          });
        })
        .timeout(AppConfig.tiempoMaximoRed);
  }

  @override
  Future<String> convertirReserva(Reserva reserva, Usuario vendedor) async {
    verificarConversion(reserva, vendedor, DateTime.now());
    final pedidoRef = _pedidos.doc();
    await _db
        .runTransaction((tx) async {
          final (actual, productos) = await _leerReserva(tx, reserva.id);
          final cantidades = [for (final p in productos) actual.lineas[p.id]!];
          for (var i = 0; i < productos.length; i++) {
            final p = productos[i];
            final restante = p.stockReservado - cantidades[i];
            if (p.stock < cantidades[i]) {
              throw NinaException(
                'Stock insuficiente de ${p.nombre} (sistema: ${p.stock}).',
              );
            }
            tx.update(_productos.doc(p.id), {
              'stockReservado': restante < 0 ? 0 : restante,
            });
          }
          _escribirPedido(
            tx,
            pedidoRef,
            cliente: actual.cliente,
            telefono: actual.telefonoCliente,
            canal: actual.canal,
            prioridad: Prioridad.media,
            horaRecojo: DateTime.now().add(const Duration(hours: 1)),
            vendedor: vendedor,
            productos: productos,
            cantidades: cantidades,
            observaciones:
                'Reserva ${actual.codigo} · adelanto '
                'S/ ${actual.adelanto.toStringAsFixed(2)}',
            reservaId: actual.id,
          );
          tx.update(_reservas.doc(reserva.id), {
            'estado': EstadoReserva.convertida.valor,
            'pedidoId': pedidoRef.id,
            'cerradoPor': vendedor.uid,
            'fechaCierre': FieldValue.serverTimestamp(),
          });
        })
        .timeout(AppConfig.tiempoMaximoRed);
    return pedidoRef.id;
  }
}
