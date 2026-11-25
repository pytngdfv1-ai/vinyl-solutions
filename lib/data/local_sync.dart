import 'dart:io';

import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/vinyl.dart';
import 'cloud_upload.dart';
import 'koofr_client.dart';
import 'koofr_settings.dart';
import 'library_sync.dart';
import 'local_scanner.dart';
import 'vinyl_store.dart';

/// Ajustes de «Subir lo nuevo»: carpeta del teléfono, cuenta y carpeta de destino en la nube.
class LocalSyncConfig {
  LocalSyncConfig({this.path, this.accountId, this.dest, this.deleteLocal = false, this.auto = false});

  String? path;
  String? accountId;
  String? dest;
  bool deleteLocal;
  bool auto;

  KoofrSettings? get account {
    if (KoofrAccounts.list.isEmpty) return null;
    for (final a in KoofrAccounts.list) {
      if (a.id == accountId) return a;
    }
    return accountId == null ? KoofrAccounts.list.first : null;
  }

  bool get ready {
    final a = account;
    if (a == null || (path ?? '').isEmpty) return false;
    return a.split != 'yes' || (dest ?? '').isNotEmpty;
  }

  static Future<LocalSyncConfig> load() async {
    final p = await SharedPreferences.getInstance();
    return LocalSyncConfig(
      path: p.getString('lsync_path'),
      accountId: p.getString('lsync_acct'),
      dest: p.getString('lsync_dest'),
      deleteLocal: p.getBool('lsync_del') ?? false,
      auto: p.getBool('lsync_auto') ?? false,
    );
  }

  Future<void> save() async {
    final p = await SharedPreferences.getInstance();
    Future<void> s(String k, String? v) async {
      if (v == null) {
        await p.remove(k);
      } else {
        await p.setString(k, v);
      }
    }

    await s('lsync_path', path);
    await s('lsync_acct', accountId);
    await s('lsync_dest', dest);
    await p.setBool('lsync_del', deleteLocal);
    await p.setBool('lsync_auto', auto);
  }
}

/// Un disco o tema del teléfono que aún no se subió.
class SyncItem {
  SyncItem(this.v, this.sig);
  final Vinyl v;
  final String sig;
}

class SyncReport {
  SyncReport(this.ok, this.files, this.errors);
  final int ok;
  final int files;
  final List<String> errors;

  String get text {
    final t = ok == 0 && errors.isEmpty ? 'No hay nada nuevo para subir' : '$ok disco(s) o tema(s) subidos ($files archivos)';
    return errors.isEmpty ? t : '$t. Con error (${errors.length}): ${errors.take(3).join(' · ')}';
  }
}

/// Revisa la carpeta del teléfono y sube a la nube lo que todavía no está.
/// Nunca pisa archivos que ya existen en la nube y verifica el tamaño de cada copia.
class LocalSync {
  static const _doneKey = 'lsync_done';
  static bool running = false;

  static String _sig(Vinyl v) {
    var size = 0;
    for (final u in v.trackUrls) {
      try {
        size += File(Uri.parse(u).toFilePath()).lengthSync();
      } catch (_) {}
    }
    return '${v.trackUrls.first}#${v.trackUrls.length}#$size';
  }

  static Future<bool> hasAccess() async =>
      await Permission.manageExternalStorage.isGranted || await Permission.audio.isGranted || await Permission.storage.isGranted;

  /// Lo nuevo de la carpeta (sin subir nada).
  static Future<List<SyncItem>> plan(LocalSyncConfig c, {void Function(String)? onProgress}) async {
    final prefs = await SharedPreferences.getInstance();
    final done = (prefs.getStringList(_doneKey) ?? const <String>[]).toSet();
    final res = await LocalScanner().scan(c.path!, onProgress: onProgress);
    return [
      for (final v in res.albums)
        if (v.trackUrls.isNotEmpty && !done.contains(_sig(v))) SyncItem(v, _sig(v)),
    ];
  }

  static Future<SyncReport> upload(
    LocalSyncConfig c,
    List<SyncItem> items,
    VinylStore store, {
    void Function(String msg, double progress)? onProgress,
  }) async {
    final acct = c.account!;
    final prefs = await SharedPreferences.getInstance();
    final done = (prefs.getStringList(_doneKey) ?? const <String>[]).toSet();
    var ok = 0, files = 0;
    final errors = <String>[];
    final removed = <String>[];
    for (var i = 0; i < items.length; i++) {
      final it = items[i];
      final v = it.v;
      try {
        final r = await CloudUpload.run(v, acct, dest: c.dest, cleanNames: true, flatSingles: true, onProgress: (m, p) {
          onProgress?.call('(${i + 1}/${items.length}) $m', (i + p) / items.length);
        });
        files += r.uploaded;
        final cv = v.coverUrl;
        await store.addCarry({
          r.firstKey: {
            'cover': cv != null && !cv.contains('koofr.net') ? cv : null,
            'owned': v.owned,
            'cassette': v.cassette,
            'coverManual': v.coverManual,
            'lang': v.lang,
            'langManual': v.langManual,
          },
        });
        done.add(it.sig);
        removed.add(v.id);
        ok++;
        if (c.deleteLocal) {
          try {
            await CloudUpload.deleteLocal(v);
          } catch (_) {}
        }
      } on KoofrException catch (e) {
        errors.add('${v.title}: ${e.message}');
      } catch (e) {
        errors.add('${v.title}: $e');
      }
    }
    await prefs.setStringList(_doneKey, done.toList());
    if (removed.isNotEmpty) {
      await store.removeMany(removed);
      LibrarySync.refresh(acct, store);
    }
    return SyncReport(ok, files, errors);
  }

  /// Al abrir la app (si está activado): sube lo nuevo en silencio. Devuelve un aviso o null.
  static Future<String?> auto(VinylStore store) async {
    if (running) return null;
    running = true;
    try {
      final c = await LocalSyncConfig.load();
      if (!c.auto || !c.ready || !await hasAccess() || !Directory(c.path!).existsSync()) return null;
      final items = await plan(c);
      if (items.isEmpty) return null;
      LibrarySync.busy.value = 'Subiendo ${items.length} a la nube…';
      final r = await upload(c, items, store);
      return r.text;
    } catch (e) {
      return 'No se pudo subir lo nuevo: $e';
    } finally {
      running = false;
      LibrarySync.busy.value = null;
    }
  }
}
