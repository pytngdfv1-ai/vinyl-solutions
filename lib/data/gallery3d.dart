import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fetch_bytes.dart';
import 'koofr_settings.dart';
import 'objetos3d_flag.dart';

/// Un álbum (o tema suelto) de la galería 3D, ya descargado en el teléfono.
class GalItem {
  GalItem(this.id, this.j, this.dir);
  final String id;
  final Map<String, dynamic> j;
  final Directory dir;

  String get artista => '${j['artista'] ?? ''}';
  String get album => '${j['album'] ?? ''}';
  bool get suelto => j['tipo'] == 'suelto';
  int get cuadros => (j['cuadros'] as num?)?.toInt() ?? 16;
  int get columnas => (j['columnas'] as num?)?.toInt() ?? 4;
  bool get traseraGenerada => j['trasera_generada'] == true;

  /// Objetos presentes (lp, 7, cassette) en orden fijo.
  List<String> get objetos {
    final o = (j['objetos'] as Map?) ?? const {};
    return [for (final k in const ['lp', '7', 'cassette']) if (o.containsKey(k)) k];
  }

  /// Hoja HD (súper zoom): se baja solo cuando se pide.
  Map<String, dynamic>? get hd => j['hd'] is Map ? (j['hd'] as Map).cast<String, dynamic>() : null;
  int get hdCuadros => (hd?['cuadros'] as num?)?.toInt() ?? 12;
  int get hdColumnas => (hd?['columnas'] as num?)?.toInt() ?? 4;
  String? hdName(String obj, bool abierto) => (((hd?['objetos'] as Map?)?[obj] as Map?)?[abierto ? 'abierto' : 'cerrado']) as String?;
  bool tieneHd(String obj) => hdName(obj, false) != null;
  File? hdFile(String obj, bool abierto) {
    final n = hdName(obj, abierto);
    if (n == null) return null;
    final f = File('${dir.path}/$n');
    return f.existsSync() ? f : null;
  }

  File? file(String obj, bool abierto) {
    final n = (((j['objetos'] as Map?)?[obj] as Map?)?[abierto ? 'abierto' : 'cerrado']) as String?;
    if (n == null) return null;
    final f = File('${dir.path}/$n');
    return f.existsSync() ? f : null;
  }
}

/// Galería 3D sin conexión: baja una vez los objetos que el agente 3D generó y los mantiene al día
/// comparando el índice (_agente3d/galeria3d.json) con lo guardado: baja lo nuevo, rehace lo cambiado y borra lo que ya no está.
class Gallery3d {
  static const _kAuto = 'g3d_auto', _kWifi = 'g3d_wifi';
  static final ValueNotifier<bool> auto = ValueNotifier(true);
  static final ValueNotifier<bool> wifiOnly = ValueNotifier(true);
  static final ValueNotifier<String> status = ValueNotifier('');
  static final ValueNotifier<bool> running = ValueNotifier(false);
  static final ValueNotifier<int> version = ValueNotifier(0); // sube cuando cambia lo descargado

  static Directory? _root;

  static Future<Directory> root() async {
    if (_root != null) return _root!;
    final d = Directory('${(await getApplicationSupportDirectory()).path}/gallery3d');
    await d.create(recursive: true);
    return _root = d;
  }

  static Future<void> loadPrefs() async {
    try {
      final p = await SharedPreferences.getInstance();
      auto.value = p.getBool(_kAuto) ?? true;
      wifiOnly.value = p.getBool(_kWifi) ?? true;
    } catch (_) {}
  }

  static Future<void> setAuto(bool v) async {
    auto.value = v;
    try {
      await (await SharedPreferences.getInstance()).setBool(_kAuto, v);
    } catch (_) {}
  }

  static Future<void> setWifiOnly(bool v) async {
    wifiOnly.value = v;
    try {
      await (await SharedPreferences.getInstance()).setBool(_kWifi, v);
    } catch (_) {}
  }

  static String _slug(String id) {
    final s = id.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_');
    return '${s.length > 40 ? s.substring(0, 40) : s}_${id.hashCode.toUnsigned(32).toRadixString(16)}';
  }

  static Future<Map<String, dynamic>> _localIndex() async {
    try {
      final f = File('${(await root()).path}/index.json');
      if (await f.exists()) return jsonDecode(await f.readAsString()) as Map<String, dynamic>;
    } catch (_) {}
    return {'items': <String, dynamic>{}};
  }

  static Future<void> _saveIndex(Map<String, dynamic> idx) async {
    final r = await root();
    final tmp = File('${r.path}/index.json.part');
    await tmp.writeAsString(jsonEncode(idx));
    await tmp.rename('${r.path}/index.json');
  }

  /// Lo descargado, listo para mostrar (sin red).
  static Future<List<GalItem>> items() async {
    final r = await root();
    final idx = await _localIndex();
    final out = <GalItem>[];
    for (final e in ((idx['items'] as Map?) ?? const {}).entries) {
      final m = e.value as Map<String, dynamic>;
      if (m['completo'] != true) continue;
      out.add(GalItem('${e.key}', m, Directory('${r.path}/${_slug('${e.key}')}')));
    }
    out.sort((a, b) => '${a.artista} ${a.album}'.toLowerCase().compareTo('${b.artista} ${b.album}'.toLowerCase()));
    return out;
  }

  static Future<int> bytesUsed() async {
    var n = 0;
    try {
      await for (final f in (await root()).list(recursive: true, followLinks: false)) {
        if (f is File) n += await f.length();
      }
    } catch (_) {}
    return n;
  }

  static Future<void> clear() async {
    final r = await root();
    try {
      await for (final f in r.list()) {
        await f.delete(recursive: true);
      }
    } catch (_) {}
    version.value++;
    status.value = 'Descargas borradas.';
  }

  static Future<bool> _onWifi() async {
    try {
      final c = await Connectivity().checkConnectivity();
      return c.contains(ConnectivityResult.wifi) || c.contains(ConnectivityResult.ethernet);
    } catch (_) {
      return true;
    }
  }

  static final Map<String, Future<void>> _hdBusy = {};
  static ({KoofrSettings acc, List<String> base, Map<String, dynamic> index})? _rem;

  /// Baja la hoja HD de un objeto (si aún no está) y devuelve el archivo; null si no existe o no hay conexión.
  static Future<File?> fetchHd(GalItem it, String obj, bool abierto) async {
    final name = it.hdName(obj, abierto);
    if (name == null) return null;
    final dest = File('${it.dir.path}/$name');
    if (await dest.exists()) return dest;
    final key = dest.path;
    try {
      await (_hdBusy[key] ??= () async {
        _rem ??= await _remote();
        final rem = _rem;
        if (rem == null) throw Exception('sin índice');
        final u = Uri.parse(rem.acc.baseUrl);
        final url = u.replace(pathSegments: [...rem.base, ...it.id.split('/').where((s) => s.isNotEmpty), name]);
        final bytes = await fetchBytes(KoofrSettings.tag(url.toString(), rem.acc.id));
        await it.dir.create(recursive: true);
        final tmp = File('${dest.path}.part');
        await tmp.writeAsBytes(bytes, flush: true);
        await tmp.rename(dest.path);
        version.value++;
      }());
    } catch (_) {
      _rem = null;
    } finally {
      _hdBusy.remove(key);
    }
    return await dest.exists() ? dest : null;
  }

  /// Al iniciar la app (si el interruptor de Objetos 3D y la descarga automática están activos).
  static Future<void> startup() async {
    await loadPrefs();
    if (!Objetos3dFlag.enabled.value || !auto.value) return;
    await sync();
  }

  /// Raíz remota donde está el índice: cuenta + carpeta (Música/Musica) donde se pudo leer.
  static Future<({KoofrSettings acc, List<String> base, Map<String, dynamic> index})?> _remote() async {
    for (final a in KoofrAccounts.list) {
      final f = a.folder.trim();
      for (final folder in {f, f.replaceAll('ú', 'u'), f.replaceAll('u', 'ú'), 'Musica', 'Música', ''}) {
        try {
          final base = Uri.parse(a.baseUrl);
          final segs = [
            ...base.pathSegments.where((s) => s.isNotEmpty),
            ...folder.split('/').where((s) => s.isNotEmpty),
          ];
          final u = base.replace(pathSegments: [...segs, '_agente3d', 'galeria3d.json']);
          final raw = utf8.decode(await fetchBytes(KoofrSettings.tag(u.toString(), a.id)));
          final j = jsonDecode(raw);
          if (j is Map<String, dynamic> && j['items'] is List) return (acc: a, base: segs, index: j);
        } catch (_) {}
      }
    }
    return null;
  }

  static List<String> _files(Map<String, dynamic> it) {
    final out = <String>[];
    for (final o in ((it['objetos'] as Map?) ?? const {}).values) {
      for (final n in (o as Map).values) {
        if (n is String) out.add(n);
      }
    }
    return out;
  }

  /// Compara con el índice de la nube y deja el teléfono igual. [manual]: ignora «solo Wi-Fi».
  static Future<void> sync({bool manual = false}) async {
    if (running.value) return;
    running.value = true;
    try {
      if (!manual && wifiOnly.value && !await _onWifi()) {
        status.value = 'Sin Wi-Fi: la galería se actualizará cuando te conectes.';
        return;
      }
      status.value = 'Buscando novedades…';
      final rem = await _remote();
      if (rem == null) {
        status.value = 'El agente 3D aún no publicó la galería (o no hay conexión).';
        return;
      }
      final r = await root();
      final idx = await _localIndex();
      final local = ((idx['items'] as Map?) ?? <String, dynamic>{}).cast<String, dynamic>();
      final remoteItems = {for (final it in (rem.index['items'] as List).cast<Map<String, dynamic>>()) '${it['id']}': it};

      // pendientes: nuevos o con huella distinta o incompletos
      final todo = <String>[];
      for (final e in remoteItems.entries) {
        final l = local[e.key] as Map<String, dynamic>?;
        if (l == null || l['huella'] != e.value['huella'] || l['completo'] != true) todo.add(e.key);
      }
      var hdCambio = false;
      for (final e in remoteItems.entries) {
        final l = local[e.key] as Map<String, dynamic>?;
        if (l != null && l['completo'] == true && l['huella'] == e.value['huella'] && jsonEncode(l['hd']) != jsonEncode(e.value['hd'])) {
          l['hd'] = e.value['hd'];
          hdCambio = true;
        }
      }
      if (hdCambio) {
        idx['items'] = local;
        await _saveIndex(idx);
        version.value++;
      }
      var done = 0, fallos = 0;
      for (final id in todo) {
        done++;
        final it = remoteItems[id]!;
        status.value = 'Descargando $done de ${todo.length}: ${it['album']}';
        final dir = Directory('${r.path}/${_slug(id)}');
        await dir.create(recursive: true);
        final names = _files(it);
        final cambio = local[id] != null && local[id]['huella'] != it['huella'];
        var ok = true;
        for (final n in names) {
          final dest = File('${dir.path}/$n');
          if (await dest.exists() && local[id]?['huella'] == it['huella']) continue; // ya estaba
          try {
            final u = Uri.parse(rem.acc.baseUrl);
            final url = u.replace(pathSegments: [...rem.base, ...id.split('/').where((s) => s.isNotEmpty), n]);
            final bytes = await fetchBytes(KoofrSettings.tag(url.toString(), rem.acc.id));
            final tmp = File('${dest.path}.part');
            await tmp.writeAsBytes(bytes, flush: true);
            await tmp.rename(dest.path);
          } catch (_) {
            ok = false;
            break;
          }
        }
        if (ok) {
          // borrar archivos viejos de ese álbum que ya no están en el índice
          try {
            await for (final f in dir.list()) {
              if (f is! File) continue;
              final n = f.uri.pathSegments.last;
              if (names.contains(n)) continue;
              if (n.contains('-hd.') && !cambio) continue;    // las hojas HD ya bajadas se conservan
              await f.delete();
            }
          } catch (_) {}
          local[id] = {...it, 'completo': true};
          idx['items'] = local;
          await _saveIndex(idx);
          version.value++;
        } else {
          fallos++;
        }
        if (!manual && !await _onWifi() && wifiOnly.value) {
          status.value = 'Se pausó (sin Wi-Fi). Sigue cuando te conectes.';
          return;
        }
      }

      // borrar lo que ya no existe en la nube (solo si el índice trae datos)
      var borrados = 0;
      if (remoteItems.isNotEmpty) {
        for (final id in local.keys.toList()) {
          if (remoteItems.containsKey(id)) continue;
          try {
            final d = Directory('${r.path}/${_slug(id)}');
            if (await d.exists()) await d.delete(recursive: true);
          } catch (_) {}
          local.remove(id);
          borrados++;
        }
        if (borrados > 0) {
          idx['items'] = local;
          await _saveIndex(idx);
          version.value++;
        }
      }
      final bajados = todo.length - fallos;
      status.value = todo.isEmpty && borrados == 0
          ? 'Galería al día (${remoteItems.length} álbumes).'
          : 'Listo: $bajados nuevos o actualizados${borrados > 0 ? ', $borrados quitados' : ''}${fallos > 0 ? ', $fallos con error (se reintentan)' : ''}.';
    } catch (e) {
      status.value = 'No se pudo actualizar la galería (se reintenta al abrir la app).';
    } finally {
      running.value = false;
    }
  }
}
