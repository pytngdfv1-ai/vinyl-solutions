import 'package:flutter/material.dart';

import '../data/equalizer.dart';
import '../theme.dart';

/// Ecualizador funcional: interruptor, deslizadores por banda y presets.
class EqualizerScreen extends StatefulWidget {
  const EqualizerScreen({super.key});

  @override
  State<EqualizerScreen> createState() => _EqualizerScreenState();
}

class _EqualizerScreenState extends State<EqualizerScreen> {
  late final Future<bool> _ready = Eq.apply();

  String _hz(double f) => f >= 1000 ? '${(f / 1000).toStringAsFixed(f >= 10000 ? 0 : 1)} kHz' : '${f.round()} Hz';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Ecualizador')),
      body: FutureBuilder<bool>(
        future: _ready,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          final pr = Eq.params;
          if (snap.data != true || pr == null) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: Text(
                  'Reproduce algo y vuelve a abrir el ecualizador.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white70),
                ),
              ),
            );
          }
          return ValueListenableBuilder<bool>(
            valueListenable: Eq.enabled,
            builder: (context, on, _) => Column(
              children: [
                SwitchListTile(
                  title: const Text('Activar ecualizador'),
                  value: on,
                  onChanged: (v) => Eq.setEnabled(v),
                ),
                SizedBox(
                  height: 44,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    children: [
                      for (final n in Eq.presets.keys)
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ActionChip(
                            label: Text(n),
                            onPressed: () async {
                              if (!Eq.enabled.value) await Eq.setEnabled(true);
                              await Eq.preset(n);
                              if (mounted) setState(() {});
                            },
                          ),
                        ),
                    ],
                  ),
                ),
                Expanded(
                  child: Opacity(
                    opacity: on ? 1 : 0.4,
                    child: IgnorePointer(
                      ignoring: !on,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(8, 12, 8, 24),
                        child: Row(
                          children: [
                            for (var i = 0; i < pr.bands.length; i++)
                              Expanded(
                                child: Column(
                                  children: [
                                    Text(
                                      '${(i < Eq.gains.length ? Eq.gains[i] : 0).toStringAsFixed(1)} dB',
                                      style: const TextStyle(fontSize: 11, color: AppColors.gold),
                                    ),
                                    Expanded(
                                      child: RotatedBox(
                                        quarterTurns: 3,
                                        child: Slider(
                                          min: pr.minDecibels,
                                          max: pr.maxDecibels,
                                          value: (i < Eq.gains.length ? Eq.gains[i] : 0.0)
                                              .clamp(pr.minDecibels, pr.maxDecibels)
                                              .toDouble(),
                                          onChanged: (v) {
                                            Eq.setGain(i, v);
                                            setState(() {});
                                          },
                                          onChangeEnd: (_) => Eq.commit(),
                                        ),
                                      ),
                                    ),
                                    Text(_hz(pr.bands[i].centerFrequency),
                                        style: const TextStyle(fontSize: 11, color: Colors.white60)),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
