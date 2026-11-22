import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../audio/player_service.dart';
import '../models/vinyl.dart';

String _fmt(Duration d) {
  final m = d.inMinutes, s = d.inSeconds % 60;
  return '$m:${s.toString().padLeft(2, '0')}';
}

/// Walkman portátil (Sony TPS-L2): modelo 3D de frente, carretes que giran en la ventana,
/// teclas de cassette (rebobinar y avanzar mantenidos), contador y pilas que se gastan al escuchar.
class WalkmanScreen extends StatefulWidget {
  const WalkmanScreen({super.key, required this.vinyl});
  final Vinyl vinyl;

  @override
  State<WalkmanScreen> createState() => _WalkmanScreenState();
}

class _WalkmanScreenState extends State<WalkmanScreen> with SingleTickerProviderStateMixin {
  static const _kBattery = 'walkman_battery_v1';
  final _ps = PlayerService.instance;
  late final AnimationController _spin = AnimationController(vsync: this, duration: const Duration(seconds: 3));
  Timer? _timer;
  Timer? _seek;
  double _battery = 1;
  int _tick = 0;
  bool _seeking = false;

  Vinyl get v => widget.vinyl;
  bool get _playing => _ps.player.playing && _ps.nowPlaying.value?.id == v.id;

  @override
  void initState() {
    super.initState();
    _loadBattery();
    _timer = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (!mounted) return;
      if (_playing || _seeking) {
        if (!_spin.isAnimating) _spin.repeat();
        // Las pilas se gastan escuchando: ~1 % cada 2 minutos.
        if (_playing && ++_tick % 480 == 0) _drain(.01);
      } else if (_spin.isAnimating) {
        _spin.stop();
      }
      setState(() {});
    });
    _start();
  }

  Future<void> _start() async {
    try {
      await _ps.start(v);
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No se pudo reproducir')));
    }
  }

  Future<void> _loadBattery() async {
    try {
      final p = await SharedPreferences.getInstance();
      final b = p.getDouble(_kBattery);
      if (b != null && mounted) setState(() => _battery = b.clamp(0.0, 1.0));
    } catch (_) {}
  }

  Future<void> _drain(double by) async {
    _battery = (_battery - by).clamp(0.0, 1.0);
    try {
      (await SharedPreferences.getInstance()).setDouble(_kBattery, _battery);
    } catch (_) {}
  }

  Future<void> _newBatteries() async {
    HapticFeedback.mediumImpact();
    setState(() => _battery = 1);
    try {
      (await SharedPreferences.getInstance()).setDouble(_kBattery, 1);
    } catch (_) {}
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Pilas nuevas puestas')));
  }

  @override
  void dispose() {
    _timer?.cancel();
    _seek?.cancel();
    _spin.dispose();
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

  void _startSeek(int dir) {
    HapticFeedback.selectionClick();
    _seeking = true;
    _seek?.cancel();
    _seek = Timer.periodic(const Duration(milliseconds: 140), (_) {
      final dur = _ps.player.duration ?? Duration.zero;
      var t = _ps.player.position + Duration(seconds: 4 * dir);
      if (t < Duration.zero) t = Duration.zero;
      if (dur > Duration.zero && t > dur) t = dur;
      _ps.player.seek(t);
    });
  }

  void _stopSeek() {
    _seek?.cancel();
    _seeking = false;
  }

  @override
  Widget build(BuildContext context) {
    final idx = (_ps.player.currentIndex ?? 0).clamp(0, math.max(0, v.tracks.length - 1)).toInt();
    final title = v.tracks.isEmpty ? v.title : v.tracks[idx];
    final pos = _ps.player.position;
    final dur = _ps.player.duration ?? Duration.zero;
    final prog = dur.inMilliseconds > 0 ? (pos.inMilliseconds / dur.inMilliseconds).clamp(0.0, 1.0) : 0.0;
    final low = _battery < .15;
    return Scaffold(
      backgroundColor: const Color(0xFF101014),
      appBar: AppBar(backgroundColor: Colors.transparent, title: Text(v.title, maxLines: 1, overflow: TextOverflow.ellipsis)),
      body: Column(children: [
        Expanded(
          child: Center(
            child: LayoutBuilder(builder: (context, c) {
              const ar = 720 / 980;
              final w = math.min(c.maxWidth - 60, (c.maxHeight - 10) * ar);
              final h = w / ar;
              return SizedBox(
                width: w,
                height: h,
                child: Stack(children: [
                  Positioned.fill(child: Image.asset('assets/models3d/walkman_front.webp', fit: BoxFit.fill, filterQuality: FilterQuality.high)),
                  // Ventana del cassette: carretes que giran y contador
                  Positioned(
                    left: w * .326,
                    top: h * .487,
                    width: w * .146,
                    height: h * .182,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(w * .01),
                      child: Container(
                        color: const Color(0xFF1B1B1E),
                        child: AnimatedBuilder(
                          animation: _spin,
                          builder: (_, __) => CustomPaint(
                            painter: _WindowPainter(_spin.value * 2 * math.pi * (_seeking ? 3 : 1), prog, '${idx + 1}/${v.tracks.length}'),
                          ),
                        ),
                      ),
                    ),
                  ),
                ]),
              );
            }),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 4, 24, 0),
          child: Column(children: [
            Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16)),
            Text(v.artist, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70, fontSize: 12)),
            const SizedBox(height: 6),
            Row(children: [
              Text(_fmt(pos), style: const TextStyle(color: Colors.white70, fontSize: 11)),
              const SizedBox(width: 8),
              Expanded(child: LinearProgressIndicator(value: prog, minHeight: 4, color: const Color(0xFFF0A540), backgroundColor: Colors.white12)),
              const SizedBox(width: 8),
              Text(_fmt(dur), style: const TextStyle(color: Colors.white70, fontSize: 11)),
            ]),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
          child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
            _Key(icon: Icons.skip_previous, onTap: () => _ps.goTrack(idx - 1)),
            _Key(icon: Icons.fast_rewind, onHoldStart: () => _startSeek(-1), onHoldEnd: _stopSeek),
            _Key(icon: _playing ? Icons.pause : Icons.play_arrow, onTap: _toggle, hot: true),
            _Key(icon: Icons.fast_forward, onHoldStart: () => _startSeek(1), onHoldEnd: _stopSeek),
            _Key(icon: Icons.skip_next, onTap: () => _ps.goTrack(idx + 1)),
            InkWell(
              onTap: _newBatteries,
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.all(6),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Icon(low ? Icons.battery_alert : Icons.battery_full, color: low ? Colors.redAccent : Colors.white70),
                  Text('${(_battery * 100).round()}%', style: TextStyle(color: low ? Colors.redAccent : Colors.white54, fontSize: 10)),
                ]),
              ),
            ),
          ]),
        ),
      ]),
    );
  }
}

class _Key extends StatelessWidget {
  const _Key({required this.icon, this.onTap, this.onHoldStart, this.onHoldEnd, this.hot = false});
  final IconData icon;
  final VoidCallback? onTap, onHoldStart, onHoldEnd;
  final bool hot;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      onLongPressStart: onHoldStart == null ? null : (_) => onHoldStart!(),
      onLongPressEnd: onHoldEnd == null ? null : (_) => onHoldEnd!(),
      onLongPressCancel: onHoldEnd,
      child: Container(
        width: 46,
        height: 46,
        decoration: BoxDecoration(
          color: hot ? const Color(0xFFF0A540) : const Color(0xFF2A2F3A),
          borderRadius: BorderRadius.circular(10),
          boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 4, offset: Offset(0, 2))],
        ),
        child: Icon(icon, color: hot ? Colors.black87 : Colors.white70),
      ),
    );
  }
}

class _WindowPainter extends CustomPainter {
  _WindowPainter(this.angle, this.prog, this.counter);
  final double angle, prog;
  final String counter;

  @override
  void paint(Canvas c, Size s) {
    // Dos carretes en vertical; el de arriba se vacía y el de abajo se llena según el avance.
    final r1 = s.width * (.34 - .1 * prog), r2 = s.width * (.24 + .1 * prog);
    final p1 = Offset(s.width / 2, s.height * .27), p2 = Offset(s.width / 2, s.height * .73);
    final tape = Paint()..color = const Color(0xFF4A3426);
    c.drawCircle(p1, r1, tape);
    c.drawCircle(p2, r2, tape);
    for (final p in [p1, p2]) {
      c.drawCircle(p, s.width * .17, Paint()..color = const Color(0xFFE9E9EC));
      c.drawCircle(p, s.width * .11, Paint()..color = const Color(0xFF111114));
      for (var i = 0; i < 6; i++) {
        final a = angle + i * math.pi / 3;
        c.drawLine(p + Offset(math.cos(a), math.sin(a)) * s.width * .11, p + Offset(math.cos(a), math.sin(a)) * s.width * .165,
            Paint()..color = const Color(0xFFE9E9EC)..strokeWidth = 2);
      }
    }
    final tp = TextPainter(
      text: TextSpan(text: counter, style: TextStyle(color: const Color(0xAAFFFFFF), fontSize: s.width * .14, fontWeight: FontWeight.w800)),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(c, Offset((s.width - tp.width) / 2, s.height * .47));
  }

  @override
  bool shouldRepaint(covariant _WindowPainter o) => o.angle != angle || o.prog != prog || o.counter != counter;
}
