import 'package:flutter/material.dart';

import '../data/agent_index.dart';

/// Discografías: lista desplegable por artista con todos sus álbumes (✓ lo tienes, ✗ te falta)
/// y sus temas. Los datos los deja el agente 3D en _agente3d/discografias.json.
class DiscografiasScreen extends StatefulWidget {
  const DiscografiasScreen({super.key});

  @override
  State<DiscografiasScreen> createState() => _DiscografiasScreenState();
}

class _DiscografiasScreenState extends State<DiscografiasScreen> {
  bool _loading = true;
  List<Map<String, dynamic>> _artists = [];
  String _q = '';
  bool _soloFaltan = false;
  String _actualizado = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final j = await AgentFiles.readJson('discografias.json', dir: '_agente3d');
    final list = ((j?['artistas'] as List?) ?? const []).whereType<Map>().map((e) => e.cast<String, dynamic>()).toList();
    list.sort((a, b) => AgentIndex.fold('${a['artista']}').compareTo(AgentIndex.fold('${b['artista']}')));
    if (!mounted) return;
    setState(() {
      _artists = list;
      _actualizado = '${j?['actualizado'] ?? ''}';
      _loading = false;
    });
  }

  // ---- Buscador inteligente: sin tildes ni símbolos, por palabras, tolera errores de tipeo ----
  static int _dist(String a, String b) {
    if (a == b) return 0;
    final p = List<int>.generate(b.length + 1, (i) => i);
    for (var i = 1; i <= a.length; i++) {
      var prev = p[0];
      p[0] = i;
      for (var j = 1; j <= b.length; j++) {
        final tmp = p[j];
        p[j] = [p[j] + 1, p[j - 1] + 1, prev + (a[i - 1] == b[j - 1] ? 0 : 1)].reduce((x, y) => x < y ? x : y);
        prev = tmp;
      }
    }
    return p[b.length];
  }

  static String _f(String s) => AgentIndex.fold(s);

  static List<String> _words(String s) {
    const from = 'áàäâãéèëêíìïîóòöôõúùüûñç';
    const to = 'aaaaaeeeeiiiiooooouuuunc';
    var t = s.toLowerCase();
    for (var i = 0; i < from.length; i++) {
      t = t.replaceAll(from[i], to[i]);
    }
    return t.split(RegExp(r'[^a-z0-9]+')).where((w) => w.isNotEmpty).toList();
  }

  /// ¿Coincide la palabra de búsqueda con alguna palabra del texto? (prefijo, contenida o a 1–2 letras de distancia)
  static bool _hit(String w, List<String> words, String folded) {
    if (folded.contains(w)) return true;
    if (w.length < 4) return false;
    final tol = w.length >= 7 ? 2 : 1;
    for (final x in words) {
      if ((x.length - w.length).abs() <= tol && _dist(w, x) <= tol) return true;
      if (x.length > w.length && _dist(w, x.substring(0, w.length)) <= (w.length >= 6 ? 1 : 0)) return true;
    }
    return false;
  }

  static bool _match(List<String> qs, String text) {
    final words = _words(text);
    final folded = _f(text);
    return qs.every((w) => _hit(w, words, folded));
  }

  /// Devuelve el artista filtrado (null si no coincide). Si la búsqueda acierta en un álbum o tema, solo deja esos.
  Map<String, dynamic>? _filtrar(Map<String, dynamic> a) {
    final albums = ((a['albumes'] as List?) ?? const []).whereType<Map>().map((e) => e.cast<String, dynamic>()).toList();
    var base = _soloFaltan ? albums.where((x) => x['tengo'] != true).toList() : albums;
    if (_soloFaltan && base.isEmpty) return null;
    final qs = _words(_q);
    if (qs.isEmpty) return {...a, 'albumes': base};
    final nombre = '${a['artista']}';
    if (_match(qs, nombre)) return {...a, 'albumes': base};
    final hit = <Map<String, dynamic>>[];
    for (final al in base) {
      final temas = ((al['temas'] as List?) ?? const []).map((e) => '$e').toList();
      final t = '${al['titulo']} ${al['año'] ?? ''} $nombre';
      if (_match(qs, t) || temas.any((x) => _match(qs, '$x $nombre'))) hit.add(al);
    }
    return hit.isEmpty ? null : {...a, 'albumes': hit};
  }

  @override
  Widget build(BuildContext context) {
    final shown = <Map<String, dynamic>>[];
    for (final a in _artists) {
      final f = _filtrar(a);
      if (f != null) shown.add(f);
    }
    final searching = _q.trim().isNotEmpty;
    final falta = _artists.fold<int>(0, (s, a) => s + (((a['total'] as num?) ?? 0).toInt() - ((a['tienes'] as num?) ?? 0).toInt()));
    return Scaffold(
      appBar: AppBar(title: const Text('Discografías')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _artists.isEmpty
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Text('Aún no hay discografías. El agente las va generando poco a poco en cada corrida.', textAlign: TextAlign.center),
                  ),
                )
              : Column(children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                    child: TextField(
                      decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.search),
                        hintText: 'Artista, álbum, tema o año',
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                      onChanged: (t) => setState(() => _q = t),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Row(children: [
                      FilterChip(label: const Text('Solo lo que me falta'), selected: _soloFaltan, onSelected: (v) => setState(() => _soloFaltan = v)),
                      const Spacer(),
                      Text('${_artists.length} artistas · faltan $falta', style: const TextStyle(fontSize: 12, color: Colors.white60)),
                    ]),
                  ),
                  Expanded(
                    child: shown.isEmpty
                        ? const Center(child: Text('Sin resultados'))
                        : ListView.builder(
                            itemCount: shown.length,
                            itemBuilder: (_, i) => _ArtistTile(a: shown[i], open: searching),
                          ),
                  ),
                  if (_actualizado.isNotEmpty)
                    Padding(padding: const EdgeInsets.all(4), child: Text('Actualizado $_actualizado', style: const TextStyle(fontSize: 10, color: Colors.white38))),
                ]),
    );
  }
}

class _ArtistTile extends StatelessWidget {
  const _ArtistTile({required this.a, required this.open});
  final Map<String, dynamic> a;
  final bool open;

  @override
  Widget build(BuildContext context) {
    final albums = ((a['albumes'] as List?) ?? const []).whereType<Map>().map((e) => e.cast<String, dynamic>()).toList();
    final tienes = (a['tienes'] as num?)?.toInt() ?? 0;
    final total = (a['total'] as num?)?.toInt() ?? albums.length;
    final parcial = a['parcial'] == true;
    return ExpansionTile(
      key: PageStorageKey('${a['artista']}$open'),
      initiallyExpanded: open,
      title: Text('${a['artista']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
      subtitle: Text('Tienes $tienes de $total${parcial ? ' (en proceso)' : ''}', style: const TextStyle(fontSize: 12)),
      children: [
        for (final al in albums)
          ExpansionTile(
            tilePadding: const EdgeInsets.only(left: 24, right: 16),
            leading: Icon(al['tengo'] == true ? Icons.check_circle : Icons.cancel_outlined,
                color: al['tengo'] == true ? const Color(0xFF7BD88F) : const Color(0xFFFF8A80), size: 20),
            title: Text('${al['titulo']}', maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14)),
            subtitle: Text('${al['año'] ?? ''}${al['tipo'] == 'ep' ? ' · EP' : al['tipo'] == 'single' ? ' · single' : ''}', style: const TextStyle(fontSize: 11)),
            children: [
              for (final (i, t) in ((al['temas'] as List?) ?? const []).indexed)
                ListTile(dense: true, contentPadding: const EdgeInsets.only(left: 64, right: 16), title: Text('${i + 1}. $t', style: const TextStyle(fontSize: 13))),
              if (((al['temas'] as List?) ?? const []).isEmpty)
                const ListTile(dense: true, contentPadding: EdgeInsets.only(left: 64), title: Text('Temas pendientes de cargar', style: TextStyle(fontSize: 12, color: Colors.white38))),
            ],
          ),
      ],
    );
  }
}
