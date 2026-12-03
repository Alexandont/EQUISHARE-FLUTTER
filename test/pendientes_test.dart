import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:equishare_flutter/data/cliente_api.dart';
import 'package:equishare_flutter/data/pendientes.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce_flutter/hive_ce_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test(
      'Borrador y foto sobreviven al reinicio, cambio de empresa y respuesta perdida',
      () async {
    final dir = await Directory.systemTemp.createTemp('eq');
    Hive.init(dir.path);
    addTearDown(() async {
      await Hive.close();
      await dir.delete(recursive: true);
    });
    var uid = 'empresa-a';
    var conectado = false;
    var perderRespuesta = true;
    var fotos = 0;
    final claves = <String>[];
    final cliente = ClienteApi(
        urlBase: () => 'http://local/',
        token: () async => 'demo:$uid',
        cliente: MockClient((req) async {
          if (!conectado) throw http.ClientException('offline');
          if (req.url.path.endsWith('health')) {
            return http.Response('{"operacionesIdempotentes":true}', 200);
          }
          expect(req.headers['Authorization'], 'Bearer demo:empresa-a');
          if (req.url.path.endsWith('fotos')) {
            fotos++;
            return http.Response('{"id":"foto-1"}', 201);
          }
          expect(jsonDecode(req.body)['fotoId'], 'foto-1');
          claves.add(req.headers['Idempotency-Key']!);
          if (perderRespuesta) {
            perderRespuesta = false;
            throw http.ClientException('respuesta perdida');
          }
          return http.Response('{"id":"equipo-1"}', 201);
        }));
    Future<Pendientes> abrir() async => Pendientes(
        await Hive.openBox<String>('cola'), cliente, () => uid, (_) async {});
    var cola = await abrir();
    await cola.guardar('crear', 'Taladro', {'nombre': 'Taladro'},
        foto: Uint8List.fromList([1, 2, 3]));
    await cola.sincronizar();
    await Hive.close();
    cola = await abrir();
    expect(base64Decode(cola.deMiCuenta.single['foto']), [1, 2, 3]);
    conectado = true;
    uid = 'empresa-b';
    expect(cola.deMiCuenta, isEmpty);
    await cola.sincronizar();
    expect(fotos, 0);
    uid = 'empresa-a';
    await cola.sincronizar();
    expect(cola.deMiCuenta.single['fotoEnviada'], true);
    await cola.sincronizar();
    expect(claves.length, 2);
    expect(claves.first, claves.last);
    expect(fotos, 1);
    expect(cola.deMiCuenta, isEmpty);
  });
}
