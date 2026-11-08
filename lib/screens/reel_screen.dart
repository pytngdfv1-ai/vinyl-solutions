import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../audio/player_service.dart';
import '../models/vinyl.dart';
import '../theme.dart';

/// Reproductor de cinta abierta (carrete): reproduce cualquier álbum o suelto.
class ReelScreen extends StatefulWidget {
  const ReelScreen({super.key, required this.vinyl});
  final Vinyl vinyl;

  @override
  State<ReelScreen> createState() => _ReelScreenState();
}

class _ReelScreenState extends State<ReelScreen> with SingleTickerProviderStateMixin {
  final _ps = PlayerService.instance;
  late final Ticker _tick;
  Duration _last = Duration.zero;
  double _angle = 0;
  double _speed = 0;
  double _vu = 0;
  final _t = ValueNotifier<int>(0);

  @override
  void initState() {
    super.initState();
    _tick = createTicker(_onTick)..start();
    _load();
  }

  Future<void> _load() async {
    try {
      await _ps.start(widget.vinyl);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No se pudo reproducir')));
      }
    }
  }

  void _onTick(Duration d) {
    final dt = (d - _last).inMicroseconds / 1e6;
    _last = d;
    final playing = _ps.player.playing && _ps.nowPlaying.value?.id == widget.vinyl.id;
    _speed += ((playing ? 1.0 : 0.0) - _speed) * math.min(1.0, dt * 2.5);
    _angle += _speed * dt * 3.2;
    final s = d.inMilliseconds / 1000.0;
    final target = playing ? 0.5 + 0.25 * math.sin(s * 7.3) * math.sin(s * 2.1) + 0.15 * math.sin(s * 13.0) : 0.0;
    _vu += (target - _vu) * math.min(1.0, dt * 9);
    _t.value++;
  }

  @override
  void dispose() {
    _tick.dispose();
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final v = widget.vinyl;
    return Scaffold(
      appBar: AppBar(title: Text(v.title, maxLines: 1, overflow: TextOverflow.ellipsis)),
      body: Column(
        children: [
          AspectRatio(
            aspectRatio: 1.05,
            child: ValueListenableBuilder<int>(
              valueListenable: _t,
              builder: (_, __, ___) {
                final dur = _ps.player.duration?.inMilliseconds ?? 0;
                final pos = _ps.player.position.inMilliseconds;
                final prog = dur > 0 ? (pos / dur).clamp(0.0, 1.0).toDouble() : 0.0;
                return CustomPaint(painter: _ReelPainter(_angle, _vu, prog));
              },
            ),
          ),
          StreamBuilder<bool>(
            stream: _ps.player.playingStream,
            builder: (_, snap) {
              final playing = snap.data ?? false;
              return Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton(
                    iconSize: 36,
                    icon: const Icon(Icons.skip_previous),
                    onPressed: () {
                      HapticFeedback.selectionClick();
                      _ps.goTrack((_ps.player.currentIndex ?? 0) - 1);
                    },
                  ),
                  IconButton.filled(
                    iconSize: 40,
                    icon: Icon(playing ? Icons.pause : Icons.play_arrow),
                    onPressed: () {
                      HapticFeedback.mediumImpact();
                      playing ? _ps.player.pause() : _ps.player.play();
                    },
                  ),
                  IconButton(
                    iconSize: 36,
                    icon: const Icon(Icons.skip_next),
                    onPressed: () {
                      HapticFeedback.selectionClick();
                      _ps.goTrack((_ps.player.currentIndex ?? 0) + 1);
                    },
                  ),
                ],
              );
            },
          ),
          Expanded(
            child: StreamBuilder<int?>(
              stream: _ps.player.currentIndexStream,
              builder: (_, snap) {
                final cur = snap.data ?? 0;
                return ListView.builder(
                  itemCount: v.tracks.length,
                  itemBuilder: (_, i) => ListTile(
                    dense: true,
                    leading: Text('${i + 1}', style: TextStyle(color: i == cur ? AppColors.gold : Colors.white54)),
                    title: Text(v.tracks[i],
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: i == cur ? AppColors.gold : null)),
                    onTap: () => _ps.goTrack(i),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _ReelPainter extends CustomPainter {
  _ReelPainter(this.angle, this.vu, this.progress);
  final double angle;
  final double vu;
  final double progress;

  @override
  void paint(Canvas c, Size s) {
    final w = s.width;
    final h = s.height;
    // cuerpo
    final body = RRect.fromRectAndRadius(Rect.fromLTWH(w * .06, h * .5, w * .88, h * .46), const Radius.circular(14));
    c.drawRRect(body, Paint()..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF34343B), Color(0xFF131316)]).createShader(body.outerRect));
    final reelR = w * .21;
    final centers = [Offset(w * .28, h * .3), Offset(w * .72, h * .3)];
    // cinta
    final tape = Paint()..color = const Color(0xFF3B2A1C)..strokeWidth = 2;
    c.drawLine(Offset(centers[0].dx + reelR * .9, centers[0].dy + reelR * .4), Offset(w * .4, h * .56), tape);
    c.drawLine(Offset(w * .4, h * .56), Offset(w * .6, h * .56), tape);
    c.drawLine(Offset(w * .6, h * .56), Offset(centers[1].dx - reelR * .9, centers[1].dy + reelR * .4), tape);
    for (var k = 0; k < 2; k++) {
      final o = centers[k];
      // cinta enrollada: la izquierda baja, la derecha sube con el avance
      final pack = reelR * (k == 0 ? 0.92 - 0.45 * progress : 0.47 + 0.45 * progress);
      c.drawCircle(o, reelR, Paint()..shader = RadialGradient(center: const Alignment(-.4, -.5), colors: const [Color(0xFFE4E4EA), Color(0xFF8C8C95), Color(0xFF55555C)]).createShader(Rect.fromCircle(center: o, radius: reelR)));
      c.drawCircle(o, pack, Paint()..color = const Color(0xFF4A3524));
      c.save();
      c.translate(o.dx, o.dy);
      c.rotate(angle);
      for (var i = 0; i < 3; i++) {
        c.rotate(2 * math.pi / 3);
        final p = Path()
          ..moveTo(-reelR * .12, -reelR * .3)
          ..lineTo(-reelR * .3, -reelR * .92 * (pack / reelR).clamp(0.55, 1.0))
          ..lineTo(reelR * .3, -reelR * .92 * (pack / reelR).clamp(0.55, 1.0))
          ..lineTo(reelR * .12, -reelR * .3)
          ..close();
        c.drawPath(p, Paint()..color = const Color(0xFF1B1B1F));
      }
      c.restore();
      c.drawCircle(o, reelR * .22, Paint()..color = const Color(0xFF2C2C32));
      c.drawCircle(o, reelR * .07, Paint()..color = Colors.white70);
    }
    // VU
    for (var k = 0; k < 2; k++) {
      final r = Rect.fromLTWH(w * (.12 + k * .27), h * .66, w * .23, h * .17);
      c.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(4)), Paint()..color = const Color(0xFFF08A2E));
      final pivot = Offset(r.center.dx, r.bottom - 3);
      final a = -math.pi * .8 + math.pi * .6 * (vu * (k == 0 ? 1.0 : 0.92)).clamp(0.0, 1.0);
      c.drawLine(pivot, pivot + Offset(math.cos(a), math.sin(a)) * r.height * .85, Paint()..color = Colors.black87..strokeWidth = 1.5);
    }
    // perillas
    for (final x in [.72, .85]) {
      final o = Offset(w * x, h * .75);
      c.drawCircle(o, w * .05, Paint()..shader = const RadialGradient(center: Alignment(-.4, -.5), colors: [Color(0xFFD0D0D6), Color(0xFF55555C)]).createShader(Rect.fromCircle(center: o, radius: w * .05)));
    }
  }

  @override
  bool shouldRepaint(covariant _ReelPainter old) => true;
}
