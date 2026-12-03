import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../contenedor.dart';
import 'publicar/publicar_page.dart';

class ListaPendientes extends StatelessWidget {
  const ListaPendientes({super.key, this.reservas = false});
  final bool reservas;

  @override
  Widget build(BuildContext context) {
    final cola = context.read<Contenedor>().pendientes;
    if (cola == null) return const SizedBox.shrink();
    return ListenableBuilder(
        listenable: cola,
        builder: (context, _) {
          final items = cola.deMiCuenta
              .where((op) => (op['accion'] == 'reservar') == reservas)
              .toList();
          if (items.isEmpty) return const SizedBox.shrink();
          return ConstrainedBox(
            constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(context).height * .28),
            child: ListView(shrinkWrap: true, children: [
              for (final op in items)
                ListTile(
                  title: Text('${op['nombre']}'),
                  onTap: () => showDialog<void>(
                      context: context,
                      builder: (dialogo) {
                        final datos = op['datos'] as Map;
                        return AlertDialog(
                            title: Text(op['nombre']),
                            content: SingleChildScrollView(
                                child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                  if (op['foto'] != null)
                                    Image.memory(base64Decode(op['foto']),
                                        height: 120,
                                        errorBuilder: (_, error, stack) =>
                                            const Text('Foto guardada')),
                                  if (datos['descripcion'] != null)
                                    Text(datos['descripcion']),
                                  if (datos['precioDia'] != null)
                                    Text(
                                        'Tarifa diaria: S/ ${datos['precioDia']}'),
                                  if (datos['direccion'] != null)
                                    Text(datos['direccion']),
                                  if (reservas)
                                    Text(
                                        "${datos['fechaInicio']} – ${datos['fechaFin']}"),
                                  if (reservas)
                                    Text(
                                        "Total aceptado: S/ ${datos['totalAceptado']}"),
                                ])),
                            actions: [
                              TextButton(
                                  onPressed: () => Navigator.pop(dialogo),
                                  child: const Text('Cerrar'))
                            ]);
                      }),
                  subtitle: Text(op['confirmada'] == true
                      ? 'Recibido por el servidor. Actualizando lista…'
                      : cola.enviando == op['id']
                          ? 'Enviando…'
                          : op['error'] != null
                              ? 'Rechazado: ${op['error']}'
                              : 'Pendiente de envío. ${op['ultimoError'] ?? ''}'),
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    if (op['error'] == null)
                      IconButton(
                          tooltip: 'Reintentar envío',
                          onPressed: cola.sincronizar,
                          icon: const Icon(Icons.sync)),
                    if (op['error'] != null &&
                        ['crear', 'editar'].contains(op['accion']))
                      IconButton(
                          tooltip: 'Corregir borrador',
                          icon: const Icon(Icons.edit),
                          onPressed: () => Navigator.push(
                              context,
                              MaterialPageRoute<void>(
                                  builder: (_) => PublicarPage(
                                      equipoId: op['entidad'], borrador: op)))),
                    if (op['error'] != null)
                      IconButton(
                          tooltip: 'Quitar operación rechazada',
                          onPressed: () => cola.descartar(op['id']),
                          icon: const Icon(Icons.clear)),
                  ]),
                ),
            ]),
          );
        });
  }
}
