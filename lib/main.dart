import 'data/objects3d.dart';
import 'data/objetos3d_flag.dart';
import 'data/objects3d_queue.dart';
import 'data/auto_backup.dart';
import 'screens/splash_screen.dart';
import 'data/local_sync.dart';
import 'data/upload_worker.dart';
import 'data/equalizer.dart';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

import 'audio/app_audio.dart';
import 'audio/dj_session.dart';
import 'audio/player_service.dart';
import 'data/booklet_lite.dart';
import 'data/custom_discs.dart';
import 'data/cajon.dart';
import 'data/discogs.dart';
import 'data/koofr_settings.dart';
import 'data/library_settings.dart';
import 'data/library_sync.dart';
import 'data/playlists.dart';
import 'data/ui_settings.dart';
import 'data/vinyl_store.dart';
import 'theme.dart';
import 'zoom_nav.dart';
import 'widgets/app_shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final store = VinylStore();
  await store.load();
  await LibrarySettings.load();
  await ChestNames.load();
  await UiSettings.load();
  await Eq.load();
  await Discogs.load();
  await BookletLite.load();
  await KoofrAccounts.load();
  await Objects3D.load();
  await Objetos3dFlag.load();
  await CustomDiscs.load();
  await AutoBackup.init(store);
  await Playlists.instance.load();
  try {
    await AppAudio.init();
  } catch (_) {}
  PlayerService.beforeStart = DjSession.stop;
  // Subida diaria en segundo plano (si está activada en Ajustes → Subida desde el teléfono).
  try {
    await UploadWorker.init();
    UploadWorker.apply(await LocalSyncConfig.load()).catchError((Object _) {});
  } catch (_) {}
  // Sincroniza las nubes al abrir (en segundo plano); el inicio espera a que termine.
  final sync = LibrarySync.syncAll(store);
  runApp(VinylApp(store: store, ready: sync));
  // Android 13+: permiso para mostrar los controles en la notificación.
  Permission.notification.request();
  sync.whenComplete(() async {
    await Objects3D.sync(store.items);
    // Lo elegido que aún no tiene objeto se genera solo, en segundo plano.
    final sel = Objects3D.selected.value;
    // Los objetos 3D ahora los hace el agente 3D; la generación en el teléfono queda apagada.
    if (sel.isNotEmpty && false) Objects3DQueue.add(todo: [for (final v in store.items) if (sel.contains(v.id) && !Objects3D.has(v.id)) v]);
  });
}

class VinylApp extends StatelessWidget {
  const VinylApp({super.key, required this.store, required this.ready});

  final VinylStore store;
  final Future<void> ready;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Mi Biblioteca',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      navigatorKey: AppShell.navKey,
      navigatorObservers: [AppShell.observer],
      builder: (context, child) => AppShell(child: ZoomNav.root(child ?? const SizedBox())),
      home: SplashScreen(store: store, ready: ready),
    );
  }
}
