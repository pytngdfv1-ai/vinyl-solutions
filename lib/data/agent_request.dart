import 'dart:convert';

import 'package:http/http.dart' as http;

import 'koofr_settings.dart';

/// Pide a los agentes una corrida de revisión (deja _agente/orden.json; el agente lo toma en su próxima pasada).
class AgentRequest {
  static Future<String> pedir(KoofrSettings a) async {
    final f = a.folder.trim();
    final folders = {f, f.replaceAll('ú', 'u').replaceAll('Ú', 'U'), f.replaceAll('u', 'ú'), 'Musica', 'Música'}.toList();
    final base = Uri.parse(a.baseUrl);
    final body = utf8.encode(jsonEncode({'pendiente': true, 'dry': false, 'pedido': DateTime.now().toUtc().toIso8601String()}));
    try {
      for (final folder in folders) {
        final u = base.replace(pathSegments: [
          ...base.pathSegments.where((s) => s.isNotEmpty),
          ...folder.split('/').where((s) => s.isNotEmpty),
          '_agente',
          'orden.json',
        ]);
        final r = await http.put(u, headers: {...a.headers, 'Content-Type': 'application/json'}, body: body);
        if (r.statusCode >= 200 && r.statusCode < 300) {
          return 'Revisión pedida. Los agentes la toman en su próxima pasada (cada 3 horas) y revisan los discos; luego sincroniza.';
        }
      }
      return 'No se pudo guardar el pedido.';
    } catch (_) {
      return 'Sin conexión.';
    }
  }
}
