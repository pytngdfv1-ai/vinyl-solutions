import 'dart:convert';

import 'koofr_settings.dart';
import 'fetch_bytes.dart';

/// Índice que el agente deja en la nube (_agente/indice.json): años de lanzamiento ya calculados.
class AgentIndex {
  static Map<String, int>? _years;

  static String fold(String s) {
    const from = 'áàäâãéèëêíìïîóòöôõúùüûñç';
    const to = 'aaaaaeeeeiiiiooooouuuunc';
    var t = s.toLowerCase();
    for (var i = 0; i < from.length; i++) {
      t = t.replaceAll(from[i], to[i]);
    }
    return t.replaceAll(RegExp(r'[^a-z0-9]'), '');
  }

  static String key(String artist, String title) => '${fold(artist)}|${fold(title)}';

  /// Mapa artista|título → año (vacío si el agente aún no lo generó).
  static Future<Map<String, int>> years() async {
    if (_years != null) return _years!;
    final out = <String, int>{};
    for (final a in KoofrAccounts.list) {
      final f = a.folder.trim();
      for (final folder in {f, f.replaceAll('ú', 'u'), f.replaceAll('u', 'ú'), 'Musica', 'Música'}) {
        try {
          final base = Uri.parse(a.baseUrl);
          final u = base.replace(pathSegments: [
            ...base.pathSegments.where((s) => s.isNotEmpty),
            ...folder.split('/').where((s) => s.isNotEmpty),
            '_agente',
            'indice.json',
          ]);
          final raw = utf8.decode(await fetchBytes(KoofrSettings.tag(u.toString(), a.id)));
          final j = jsonDecode(raw) as Map<String, dynamic>;
          for (final e in (j['albums'] as List? ?? const [])) {
            final y = (e['año'] as num?)?.toInt() ?? 0;
            if (y > 0) out[key('${e['artista']}', '${e['titulo']}')] = y;
          }
          _years = out;
          return out;
        } catch (_) {}
      }
    }
    return out;
  }
}
