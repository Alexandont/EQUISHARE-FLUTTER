import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:hive_ce_flutter/hive_ce_flutter.dart';
import 'package:http/http.dart' as http;

class FotosLocales {
  FotosLocales(this.caja);
  final Box<Uint8List> caja;
  final _activas = <String, Future<Uint8List>>{};
  final _cliente = http.Client();

  int _version = 0;
  Future<void> limpiarCuenta(String? uid) async {
    _version++;
    await caja.deleteAll(caja.keys
        .whereType<String>()
        .where((k) => jsonDecode(k)[0] == uid)
        .toList());
  }

  Future<Uint8List> leer(String url, String cuenta) {
    final clave = jsonEncode([cuenta, url]);
    // Las URL que exceden el límite de clave de Hive solo se muestran en línea.
    if (utf8.encode(clave).length > 250) return _descargar(url);
    final previa = caja.get(clave);
    if (previa != null) return Future.value(previa);
    final version = _version;
    return _activas.putIfAbsent(clave, () async {
      try {
        final bytes = await _descargar(url);
        if (version != _version) return bytes;
        if (caja.length >= 40) await caja.deleteAt(0);
        await caja.put(clave, bytes);
        return bytes;
      } finally {
        _activas.remove(clave);
      }
    });
  }

  Future<Uint8List> _descargar(String url) async {
    final respuesta =
        await _cliente.get(Uri.parse(url)).timeout(const Duration(seconds: 20));
    if (respuesta.statusCode != 200 ||
        respuesta.bodyBytes.length > 5 * 1024 * 1024) {
      throw const FormatException('Imagen no disponible');
    }
    return respuesta.bodyBytes;
  }
}
