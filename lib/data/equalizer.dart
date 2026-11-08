import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Ecualizador real (Android): actúa sobre todo lo que suena en el reproductor principal.
class Eq {
  static final AndroidEqualizer equalizer = AndroidEqualizer();
  static final AudioPipeline pipeline = AudioPipeline(androidAudioEffects: [equalizer]);

  static final ValueNotifier<bool> enabled = ValueNotifier<bool>(false);

  /// Ganancias guardadas (dB), una por banda.
  static List<double> gains = [];

  /// Bandas del dispositivo (null hasta que el reproductor las entrega).
  static AndroidEqualizerParameters? params;

  static const presets = <String, List<double>>{
    'Plano': [0, 0, 0, 0, 0],
    'Graves': [.8, .5, 0, 0, 0],
    'Agudos': [0, 0, 0, .5, .8],
    'Rock': [.6, .3, -.3, .3, .6],
    'Pop': [-.2, .3, .6, .3, -.2],
    'Vocal': [-.4, 0, .6, .5, -.1],
    'Clásica': [.4, .2, -.2, .2, .5],
    'Loudness': [.8, .2, -.1, .2, .8],
  };

  static Future<void> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      enabled.value = p.getBool('eq_on') ?? false;
      gains = (p.getString('eq_gains') ?? '')
          .split(',')
          .map((e) => double.tryParse(e))
          .whereType<double>()
          .toList();
    } catch (_) {}
  }

  static Future<void> _save() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setBool('eq_on', enabled.value);
      await p.setString('eq_gains', gains.join(','));
    } catch (_) {}
  }

  /// Pasa los ajustes guardados al reproductor (se llama al cargar audio y al abrir la pantalla).
  static Future<bool> apply() async {
    try {
      await equalizer.setEnabled(enabled.value);
      final pr = await equalizer.parameters.timeout(const Duration(seconds: 4));
      params = pr;
      for (var i = 0; i < pr.bands.length; i++) {
        final g = i < gains.length ? gains[i] : 0.0;
        await pr.bands[i].setGain(g.clamp(pr.minDecibels, pr.maxDecibels).toDouble());
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<void> setEnabled(bool v) async {
    enabled.value = v;
    try {
      await equalizer.setEnabled(v);
    } catch (_) {}
    await _save();
  }

  static Future<void> setGain(int i, double db) async {
    final pr = params;
    if (pr == null || i >= pr.bands.length) return;
    while (gains.length < pr.bands.length) {
      gains.add(0);
    }
    gains[i] = db;
    try {
      await pr.bands[i].setGain(db);
    } catch (_) {}
  }

  static Future<void> commit() => _save();

  /// Un preset (5 valores de -1 a 1) se reparte entre las bandas que tenga el dispositivo.
  static Future<void> preset(String name) async {
    final pr = params;
    final f = presets[name];
    if (pr == null || f == null) return;
    final n = pr.bands.length;
    for (var i = 0; i < n; i++) {
      final k = n == 1 ? 0 : (i * (f.length - 1) / (n - 1)).round();
      await setGain(i, (f[k] * pr.maxDecibels).clamp(pr.minDecibels, pr.maxDecibels).toDouble());
    }
    await _save();
  }
}
