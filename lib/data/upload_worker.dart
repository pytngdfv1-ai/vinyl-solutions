import 'dart:ui' show DartPluginRegistrant;

import 'package:flutter/widgets.dart';
import 'package:workmanager/workmanager.dart';

import 'koofr_settings.dart';
import 'local_sync.dart';

const _daily = 'lsync-daily';

/// Punto de entrada de la tarea en segundo plano (corre sin abrir la app).
@pragma('vm:entry-point')
void uploadCallbackDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    try {
      WidgetsFlutterBinding.ensureInitialized();
      DartPluginRegistrant.ensureInitialized();
      await KoofrAccounts.load();
      final c = await LocalSyncConfig.load();
      if (c.paused || !c.ready) return true;
      if (!await LocalSync.hasAccess()) return true;
      final r = await LocalSync.runAll(c, limit: const Duration(minutes: 8));
      // false = Android vuelve a intentarlo con espera creciente (quedaron discos sin subir).
      return r.left == 0;
    } catch (_) {
      return false;
    }
  });
}

/// Programa o cancela la revisión diaria de la carpeta del teléfono.
class UploadWorker {
  static Future<void> init() => Workmanager().initialize(uploadCallbackDispatcher, isInDebugMode: false);

  static Future<void> apply(LocalSyncConfig c, {bool reset = false}) async {
    final on = c.daily && c.ready && !c.paused;
    if (!on || reset) await Workmanager().cancelByUniqueName(_daily);
    if (!on) return;
    await Workmanager().registerPeriodicTask(
      _daily,
      'lsyncDaily',
      frequency: const Duration(hours: 24),
      initialDelay: const Duration(hours: 1),
      constraints: Constraints(
        networkType: c.wifiOnly ? NetworkType.unmetered : NetworkType.connected,
        requiresBatteryNotLow: true,
      ),
      backoffPolicy: BackoffPolicy.exponential,
      backoffPolicyDelay: const Duration(minutes: 15),
    );
  }
}
