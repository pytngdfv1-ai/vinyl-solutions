import 'dart:convert';
import 'dart:typed_data';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/vinyl.dart';
import '../widgets/collage.dart';
import 'cover_cache.dart';
import 'koofr_client.dart';
import 'koofr_settings.dart';
import 'studio_save.dart';
import 'vinyl_store.dart';

/// Un tema elegido de la biblioteca para un disco personalizado.
class PickedTrack {
  const PickedTrack(this.title, this.url, this.cover, this.artist);
  final String title;
  final String url;
  final String? cover;
  final String artist;
}

/// Diseño guardado de un disco personalizado.
class CustomMeta {
  CustomMeta({this.layers = const []});
  List<CollageLayer> layers;

  Map<String, dynamic> toJson() => {'layers': [for (final l in layers) l.toJson()]};

  factory CustomMeta.fromJson(Map<String, dynamic> j) => CustomMeta(layers: [
        for (final l in (j['layers'] as List? ?? const [])) CollageLayer.fromJson(Map<String, dynamic>.from(l as Map)),
      ]);
}

/// Discos y cassettes armados por el usuario: temas de cualquier disco + collage como portada.
class CustomDiscs {
  static const _key = 'custom_meta_v1';
  static Map<String, CustomMeta> _meta = {};

  static bool isCustom(Vinyl v) => v.id.startsWith('cust_');

  static Future<void> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      final raw = p.getString(_key);
      if (raw != null) {
        _meta = {
          for (final e in (jsonDecode(raw) as Map<String, dynamic>).entries)
            e.key: CustomMeta.fromJson(Map<String, dynamic>.from(e.value as Map)),
        };
      }
    } catch (_) {}
  }

  static CustomMeta? metaOf(String id) => _meta[id];

  static Future<void> _persist() async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_key, jsonEncode({for (final e in _meta.entries) e.key: e.value.toJson()}));
  }

  /// Crea o actualiza el disco. Devuelve un mensaje sobre la copia en la nube (o null).
  static Future<String?> save(
    VinylStore store, {
    String? id,
    required String title,
    required String artist,
    required bool cassette,
    required List<PickedTrack> tracks,
    required List<CollageLayer> layers,
  }) async {
    final vid = id ?? 'cust_${DateTime.now().microsecondsSinceEpoch}';
    String? cover;
    String? note;
    if (layers.isNotEmpty) {
      final png = await renderCollage(layers);
      cover = await CoverCache.save('$vid-${DateTime.now().millisecondsSinceEpoch}', png, 'image/png');
      note = await _toCloud(title, png, tracks, layers, cassette);
    }
    Vinyl? old;
    for (final v in store.items) {
      if (v.id == vid) old = v;
    }
    final v = Vinyl(
      id: vid,
      title: title,
      artist: artist,
      year: old?.year ?? DateTime.now().year,
      hue: (title.hashCode.abs() % 360).toDouble(),
      tracks: [for (final t in tracks) t.title],
      trackUrls: [for (final t in tracks) t.url],
      coverUrl: cover ?? old?.coverUrl,
      owned: true,
      genre: 'Personalizados',
      cassette: cassette,
      coverManual: true,
      coverLocked: true,
    );
    await store.putCustom(v);
    _meta[vid] = CustomMeta(layers: [for (final l in layers) l.copy()]);
    await _persist();
    return note;
  }

  static Future<void> delete(VinylStore store, String id) async {
    _meta.remove(id);
    await _persist();
    await store.remove(id);
  }

  /// Guarda la imagen y el diseño en la nube: _Personalizados/<nombre>/ (primera cuenta).
  static Future<String?> _toCloud(
      String title, Uint8List png, List<PickedTrack> tracks, List<CollageLayer> layers, bool cassette) async {
    if (KoofrAccounts.list.isEmpty) return null;
    try {
      final c = KoofrClient(KoofrAccounts.list.first);
      final dir = ['_Personalizados', StudioSave.safe(title)];
      await c.ensureDir(dir);
      final ok = await c.putBytes(dir, 'Portada.png', png, overwrite: true, type: 'image/png');
      final info = jsonEncode({
        'titulo': title,
        'tipo': cassette ? 'cassette' : 'vinilo',
        'temas': [for (final t in tracks) '${t.artist} – ${t.title}'],
        'collage': [for (final l in layers) l.toJson()],
      });
      await c.putBytes(dir, 'disco.json', Uint8List.fromList(utf8.encode(info)),
          overwrite: true, type: 'application/json');
      return ok ? 'Imagen guardada en la nube: _Personalizados/${dir.last}' : 'No se pudo guardar en la nube';
    } catch (_) {
      return 'No se pudo guardar en la nube';
    }
  }
}
