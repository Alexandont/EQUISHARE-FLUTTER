import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:hive_ce_flutter/hive_ce_flutter.dart';

import '../domain/resultado.dart';
import 'cliente_api.dart';
import 'repositorios_api.dart';

class Pendientes extends ChangeNotifier {
  Pendientes(this.caja, this.api, this.usuario, this.actualizar);

  final Box<String> caja;
  final ClienteApi api;
  final String? Function() usuario;
  final Future<void> Function(String accion) actualizar;
  final _azar = Random.secure();
  Future<void>? _envio;
  String? enviando;
  int confirmaciones = 0;

  List<Map<String, dynamic>> get deMiCuenta {
    final uid = usuario();
    final base = api.urlBase();
    return caja.values
        .map((s) => jsonDecode(s) as Map<String, dynamic>)
        .where((op) => op['uid'] == uid && op['base'] == base)
        .toList()
      ..sort((a, b) => (a['id'] as String).compareTo(b['id'] as String));
  }

  Future<void> guardar(String accion, String nombre, Map<String, dynamic> datos,
      {String? entidad, Uint8List? foto, String? corregir}) async {
    final uid = usuario();
    if (uid == null) throw StateError('Inicia sesión para guardar.');
    if (foto != null && (foto.isEmpty || foto.length > 5 * 1024 * 1024)) {
      throw const FormatException('Selecciona una foto válida de hasta 5 MB.');
    }
    final azar = base64UrlEncode(List.generate(18, (_) => _azar.nextInt(256)));
    final id = '${DateTime.now().microsecondsSinceEpoch}_$azar';
    // Un registro Hive reúne el borrador, la imagen y la intención de enviarlo.
    if (corregir != null &&
        !deMiCuenta.any((op) => op['id'] == corregir && op['error'] != null)) {
      throw StateError('El borrador ya cambió.');
    }
    final registro = corregir ?? id;
    await caja.put(
        registro,
        jsonEncode({
          'id': registro,
          'clave': id,
          'uid': uid,
          'base': api.urlBase(),
          'accion': accion,
          'nombre': nombre,
          'entidad': entidad,
          'datos': datos,
          'intentos': 0,
          if (foto != null) 'foto': base64Encode(foto),
        }));
    notifyListeners();
    unawaited(sincronizar());
  }

  Future<void> borrarCuenta() async {
    final uid = usuario();
    if (uid == null) return;
    final claves =
        caja.keys.where((k) => jsonDecode(caja.get(k)!)['uid'] == uid).toList();
    await caja.deleteAll(claves);
    notifyListeners();
  }

  Future<void> descartar(String id) async {
    if (enviando == id || !deMiCuenta.any((op) => op['id'] == id)) return;
    await caja.delete(id);
    notifyListeners();
  }

  Future<void> sincronizar() =>
      _envio ??= _procesar().whenComplete(() => _envio = null);

  Future<void> _procesar() async {
    try {
      for (final op in deMiCuenta) {
        if (op['error'] != null) continue;
        final id = op['id'] as String;
        if (!caja.containsKey(id)) continue;
        bool vigente() =>
            usuario() == op['uid'] &&
            api.urlBase() == op['base'] &&
            caja.containsKey(id);
        if (!vigente()) return;
        enviando = id;
        notifyListeners();
        if (op['confirmada'] == true) {
          await actualizar(op['accion']);
          if (!vigente()) return;
          await caja.delete(id);
          confirmaciones++;
          continue;
        }
        final credencial = await api.token();
        if (credencial == null || !vigente()) return;
        final cliente =
            api.paraOperacion(op['base'], credencial, op['clave'] ?? id);
        final resultado = await cliente.llamar<void>(() async {
          final salud = await cliente.get('api/health');
          if (salud is! Map || salud['operacionesIdempotentes'] != true) {
            throw ApiExcepcion(
                503, null, 'Actualiza el servidor para sincronizar.', []);
          }
          if (!vigente()) return;
          final datos = Map<String, dynamic>.from(op['datos']);
          if (op['foto'] != null && op['fotoEnviada'] != true) {
            final bytes = base64Decode(op['foto']);
            final formato = formatoDeImagen(bytes);
            final foto = await cliente.subirArchivo(
                'api/equipos/fotos', 'foto', bytes, formato.nombre,
                tipoContenido: formato.tipo);
            if (!vigente()) return;
            datos['fotoId'] = foto['id'];
            op['datos'] = datos;
            op['fotoEnviada'] = true;
            await caja.put(id, jsonEncode(op));
          }
          if (!vigente()) return;
          final entidad = Uri.encodeComponent(op['entidad'] ?? '');
          switch (op['accion']) {
            case 'crear':
              await cliente.post('api/equipos', datos);
            case 'editar':
              await cliente.put('api/equipos/$entidad', datos);
            case 'retirar':
              await cliente.delete('api/equipos/$entidad');
            case 'reservar':
              await cliente.post('api/reservas', datos);
            default:
              throw const FormatException('Operación desconocida');
          }
        });
        if (!vigente()) return;
        if (resultado.esExito) {
          op['confirmada'] = true;
          await caja.put(id, jsonEncode(op));
          await actualizar(op['accion']);
          if (!vigente()) return;
          await caja.delete(id);
          confirmaciones++;
        } else {
          final fallo = resultado.errorONull!;
          op['intentos'] = (op['intentos'] as int) + 1;
          op['ultimoError'] = [fallo.mensaje, ...fallo.detalles].join(' ');
          final temporal = [
            TipoError.sinConexion,
            TipoError.tiempoAgotado,
            TipoError.servidor,
            TipoError.noAutenticado
          ].contains(fallo.tipo);
          if (!temporal) op['error'] = op['ultimoError'];
          await caja.put(id, jsonEncode(op));
          if (temporal) return;
        }
      }
    } catch (e) {
      debugPrint('Sincronización pospuesta: ${e.runtimeType}');
    } finally {
      enviando = null;
      notifyListeners();
    }
  }
}
