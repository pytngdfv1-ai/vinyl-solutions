import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';
import 'package:permission_handler/permission_handler.dart';

/// Nivel real del audio (0..1) leído de la sesión del reproductor (Android Visualizer).
/// Si no hay permiso o falla, [real] queda en false y las pantallas usan su animación.
class Levels {
  static const _ctl = MethodChannel('vinyl/levels_ctl');
  static const _ev = EventChannel('vinyl/levels');

  /// Nivel suavizado (RMS) y pico, 0..1.
  static final ValueNotifier<double> level = ValueNotifier<double>(0);
  static double peak = 0;
  static bool real = false;
  static StreamSubscription? _sub, _sess, _fft;
  static const _evFft = EventChannel('vinyl/spectrum');

  /// Espectro real (32 bandas log, 0..1), suavizado. Vacío hasta que llegan datos.
  static final ValueNotifier<List<double>> bands = ValueNotifier<List<double>>(const []);
  static DateTime _lastFft = DateTime.fromMillisecondsSinceEpoch(0);

  /// true si llegó espectro real hace menos de 1 s.
  static bool get liveFft => DateTime.now().difference(_lastFft).inMilliseconds < 1000;
  static DateTime _lastData = DateTime.fromMillisecondsSinceEpoch(0);

  /// true si llegaron datos reales hace menos de 1 s.
  static bool get live => real && DateTime.now().difference(_lastData).inMilliseconds < 1000;

  static Future<void> init(AudioPlayer p) async {
    try {
      if (!await Permission.microphone.isGranted) {
        // Solo pide permiso una vez; si lo niegan, se queda la animación.
        if (!(await Permission.microphone.request()).isGranted) return;
      }
      _sub ??= _ev.receiveBroadcastStream().listen((e) {
        if (e is List && e.length >= 2) {
          final rms = (e[0] as num).toDouble();
          final pk = (e[1] as num).toDouble();
          // RMS típico de música 0.05–0.3 → escala visual 0..1.
          final v = (rms * 3.2).clamp(0.0, 1.0);
          level.value = level.value + (v - level.value) * .5;
          peak = pk;
          _lastData = DateTime.now();
        }
      }, onError: (_) {});
      _fft ??= _evFft.receiveBroadcastStream().listen((e) {
        if (e is! List) return;
        final nw = [for (final x in e) (x as num).toDouble()];
        final old = bands.value;
        // sube rápido, baja suave
        bands.value = [
          for (var i = 0; i < nw.length; i++) (old.length == nw.length && nw[i] < old[i]) ? old[i] * .72 + nw[i] * .28 : nw[i],
        ];
        _lastFft = DateTime.now();
      }, onError: (_) {});
      _sess ??= p.androidAudioSessionIdStream.listen((id) async {
        if (id == null) return;
        try {
          real = await _ctl.invokeMethod<bool>('start', {'session': id}) ?? false;
        } catch (_) {
          real = false;
        }
      });
    } catch (_) {
      real = false;
    }
  }
}
