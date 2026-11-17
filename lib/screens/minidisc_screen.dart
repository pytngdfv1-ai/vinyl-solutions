import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../audio/player_service.dart';
import '../models/vinyl.dart';

String _fmt(Duration d) =>
    '${d.inMinutes.toString().padLeft(2, '0')}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

/// Reproductor de mini disc: cartucho translúcido con el disco girando, pantalla con el nombre
/// del tema que se desplaza, y botones de anterior / reproducir / detener / siguiente.
class MiniDiscScreen extends StatefulWidget {
  const MiniDiscScreen({super.key, required this.vinyl});
  final Vinyl vinyl;

  @override
  State<MiniDiscScreen> createState() => _MiniDiscScreenState();
}

class _MiniDiscScreenState extends State<MiniDiscScreen> with SingleTickerProviderStateMixin {
  final _ps = PlayerService.instance;
  late final Ticker _tick;
  Duration _last = Duration.zero;
  double _angle = 0, _omega = 0, _t = 0;

  Vinyl get v => widget.vinyl;

  @override
  void initState() {
    super.initState();
    _tick = createTicker(_onTick)..start();
    _start();
  }

  Future<void> _start() async {
    try {
      await _ps.start(v);
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No se pudo reproducir')));
    }
  }

  bool get _playing => _ps.player.playing && _ps.nowPlaying.value?.id == v.id;

  void _onTick(Duration d) {
    final dt = ((d - _last).inMicroseconds / 1e6).clamp(0.0, .1);
    _last = d;
    _t += dt;
    _omega += ((_playing ? 9.0 : 0.0) - _omega) * math.min(1.0, dt * 2.2);
    _angle += _omega * dt;
    setState(() {});
  }

  @override
  void dispose() {
    _tick.dispose();
    super.dispose();
  }

  Future<void> _toggle() async {
    HapticFeedback.selectionClick();
    if (_ps.player.playing) {
      await _ps.player.pause();
    } else {
      await _ps.player.play();
    }
  }

  @override
  Widget build(BuildContext context) {
    final idx = (_ps.player.currentIndex ?? 0).clamp(0, math.max(0, v.tracks.length - 1)).toInt();
    final title = v.tracks.isEmpty ? v.title : v.tracks[idx];
    final pos = _ps.player.position;
    final tint = HSLColor.fromAHSL(1, v.hue % 360, .55, .5).toColor();
    return Scaffold(
      backgroundColor: const Color(0xFF101014),
      appBar: AppBar(backgroundColor: Colors.transparent, title: Text(v.title, maxLines: 1, overflow: TextOverflow.ellipsis)),
      body: Center(
        child: LayoutBuilder(builder: (context, c) {
          final w = math.min(c.maxWidth - 32, 420.0);
          return Container(
            width: w,
            padding: EdgeInsets.all(w * .05),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(w * .08),
              gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF9EA3AD), Color(0xFF50545E), Color(0xFF8B909B)]),
              boxShadow: const [BoxShadow(color: Colors.black87, blurRadius: 24, offset: Offset(0, 12))],
            ),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              // Cartucho con ventana
              Container(
                height: w * .62,
                decoration: BoxDecoration(
                  color: const Color(0xFF1A1B20),
                  borderRadius: BorderRadius.circular(w * .04),
                  border: Border.all(color: Colors.black54, width: 3),
                ),
                child: CustomPaint(painter: _MdPainter(_angle, tint, title), size: Size.infinite),
              ),
              SizedBox(height: w * .04),
              // Pantalla
              Container(
                height: w * .17,
                padding: EdgeInsets.symmetric(horizontal: w * .03),
                decoration: BoxDecoration(
                  color: const Color(0xFF0E2A33),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.black87, width: 2),
                ),
                child: Row(children: [
                  Text('TRK ${(idx + 1).toString().padLeft(2, '0')}', style: const TextStyle(color: Color(0xFF7CF2D2), fontFamily: 'monospace', fontWeight: FontWeight.w700)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ClipRect(
                      child: LayoutBuilder(builder: (_, cc) {
                        final text = '$title   ·   ${v.artist}   ·   ';
                        final len = text.length * 9.0;
                        final off = len > cc.maxWidth ? -((_t * 40) % len) : 0.0;
                        return OverflowBox(
                          alignment: Alignment.centerLeft,
                          maxWidth: double.infinity,
                          child: Transform.translate(
                            offset: Offset(off, 0),
                            child: Text(len > cc.maxWidth ? text + text : text,
                                maxLines: 1, softWrap: false, style: const TextStyle(color: Color(0xFF7CF2D2), fontFamily: 'monospace', fontSize: 15)),
                          ),
                        );
                      }),
                    ),
                  ),
                  Text(_fmt(pos), style: const TextStyle(color: Color(0xFF7CF2D2), fontFamily: 'monospace', fontWeight: FontWeight.w700)),
                ]),
              ),
              SizedBox(height: w * .04),
              Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                _btn(Icons.skip_previous, () => _ps.goTrack(idx - 1)),
                _btn(_playing ? Icons.pause : Icons.play_arrow, _toggle, big: true),
                _btn(Icons.stop, () async {
                  await _ps.player.pause();
                  await _ps.player.seek(Duration.zero);
                }),
                _btn(Icons.skip_next, () => _ps.goTrack(idx + 1)),
              ]),
            ]),
          );
        }),
      ),
    );
  }

  Widget _btn(IconData i, VoidCallback f, {bool big = false}) => Material(
        color: const Color(0xFF2B2D34),
        shape: const CircleBorder(side: BorderSide(color: Colors.black54, width: 2)),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: () {
            HapticFeedback.selectionClick();
            f();
          },
          child: Padding(padding: EdgeInsets.all(big ? 16 : 12), child: Icon(i, color: Colors.white, size: big ? 30 : 22)),
        ),
      );
}

class _MdPainter extends CustomPainter {
  _MdPainter(this.angle, this.tint, this.title);
  final double angle;
  final Color tint;
  final String title;

  @override
  void paint(Canvas c, Size s) {
    final side = math.min(s.width, s.height) * .9;
    final o = Offset(s.width / 2, s.height / 2);
    final cart = Rect.fromCenter(center: o, width: side, height: side);
    // Cartucho translúcido
    final rr = RRect.fromRectAndRadius(cart, Radius.circular(side * .06));
    c.drawRRect(rr, Paint()..shader = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [tint.withOpacity(.55), tint.withOpacity(.2)]).createShader(cart));
    // Disco
    final r = side * .42;
    c.save();
    c.translate(o.dx, o.dy - side * .02);
    c.rotate(angle);
    c.drawCircle(Offset.zero, r, Paint()..shader = SweepGradient(colors: const [Color(0xFFEDEFF4), Color(0xFF8E94A3), Color(0xFFFFFFFF), Color(0xFF7C8294), Color(0xFFEDEFF4)]).createShader(Rect.fromCircle(center: Offset.zero, radius: r)));
    for (var k = .55; k < .98; k += .09) {
      c.drawCircle(Offset.zero, r * k, Paint()..style = PaintingStyle.stroke..strokeWidth = 1..color = const Color(0x22000000));
    }
    c.drawCircle(Offset.zero, r * .26, Paint()..color = const Color(0xFFB9BDC9));
    c.drawCircle(Offset.zero, r * .08, Paint()..color = const Color(0xFF1A1B20));
    c.restore();
    // Obturador metálico
    final sh = Rect.fromLTWH(cart.left + side * .28, cart.top, side * .44, side * .14);
    c.drawRRect(RRect.fromRectAndRadius(sh, Radius.circular(4)), Paint()..shader = const LinearGradient(colors: [Color(0xFFD9DCE3), Color(0xFF9A9FAB)]).createShader(sh));
    // Etiqueta
    final lab = Rect.fromLTWH(cart.left + side * .08, cart.bottom - side * .14, side * .84, side * .1);
    c.drawRRect(RRect.fromRectAndRadius(lab, const Radius.circular(3)), Paint()..color = const Color(0xFFF4EFE0));
    final tp = TextPainter(
      text: TextSpan(text: title, style: TextStyle(color: const Color(0xFF222222), fontSize: side * .05, fontWeight: FontWeight.w700)),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: lab.width - 12);
    tp.paint(c, Offset(lab.left + 6, lab.center.dy - tp.height / 2));
  }

  @override
  bool shouldRepaint(covariant _MdPainter old) => true;
}
