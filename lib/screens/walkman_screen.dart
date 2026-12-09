import '../widgets/app_shell.dart';
import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../audio/player_service.dart';
import '../data/cassette_face.dart';
import '../data/objects3d.dart';
import '../models/vinyl.dart';
import 'play_error.dart';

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
  late final Ticker _ticker = createTicker(_onTick);
  Duration _last = Duration.zero;
  double _angL = 0, _angR = 0, _prog = 0;
  Timer? _timer;
  Timer? _seek;
  double _battery = 1;
  int _tick = 0;
  bool _seeking = false;
  ui.Image? _face;
  ui.Image? _cover;

  Vinyl get v => widget.vinyl;
  bool get _playing => _ps.player.playing && _ps.nowPlaying.value?.id == v.id;

  @override
  void initState() {
    super.initState();
    AppShell.hide();
    SystemChrome.setPreferredOrientations([DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    _loadBattery();
    _loadFace();
    _timer = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (!mounted) return;
      if (_playing || _seeking) {
        if (!_ticker.isActive) {
          _last = Duration.zero;
          _ticker.start();
        }
        // Las pilas se gastan escuchando: ~1 % cada 2 minutos.
        if (_playing && ++_tick % 480 == 0) _drain(.01);
      } else if (_ticker.isActive) {
        _ticker.stop();
      }
      setState(() {});
    });
    _start();
  }

  /// Gira los carretes: el que recoge cinta gira más lento cuanto más grande es su rollo (como en un cassette real).
  void _onTick(Duration t) {
    final dt = (t - _last).inMicroseconds / 1e6;
    _last = t;
    if (dt <= 0 || dt > .2) return;
    final k = _seeking ? 7.0 : 1.0;
    final rs = 1 - .55 * _prog, rr = .45 + .55 * _prog; // radios relativos de los rollos (suministro / recogida)
    _angL += 2.6 * k * dt / rs.clamp(.3, 1.0);
    _angR += 2.6 * k * dt / rr.clamp(.3, 1.0);
    if (mounted) setState(() {});
  }

  Future<void> _start() async {
    try {
      await _ps.start(v);
    } catch (_) {
      if (mounted) showPlayError(context, v);
    }
  }

  /// Cassette que está sonando: se dibuja entero y la ventana del Walkman muestra solo su parte central.
  Future<void> _loadFace() async {
    try {
      ui.Image? cover;
      try {
        cover = await Objects3D.loadImage(v.coverUrl);
      } catch (_) {}
      final f = await CassetteFace.build(v, cover: cover, w: 700);
      if (mounted) setState(() { _face = f; _cover = cover; });
    } catch (_) {}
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
    _ticker.dispose();
    SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    AppShell.show();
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
    _prog = prog;
    final keys = Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
      _Key(icon: Icons.skip_previous, onTap: () => _ps.goTrack(idx - 1)),
      _Key(icon: Icons.fast_rewind, onHoldStart: () => _startSeek(-1), onHoldEnd: _stopSeek),
      _Key(icon: _playing ? Icons.pause : Icons.play_arrow, onTap: _toggle, hot: true),
      _Key(icon: Icons.fast_forward, onHoldStart: () => _startSeek(1), onHoldEnd: _stopSeek),
      _Key(icon: Icons.skip_next, onTap: () => _ps.goTrack(idx + 1)),
    ]);
    final cassette = LayoutBuilder(builder: (context, c) {
      const ar = 1.6;
      final w = math.min(c.maxWidth, c.maxHeight * ar), h = w / ar;
      return Center(
        child: SizedBox(
          width: w,
          height: h,
          child: CustomPaint(painter: _CassettePainter(_angL, _angR, prog, v.hue, _cover, '${v.title} – ${v.artist}', '${idx + 1}/${v.tracks.length}')),
        ),
      );
    });
    final panel = Column(mainAxisAlignment: MainAxisAlignment.center, children: [
      Text(title, maxLines: 2, textAlign: TextAlign.center, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 17)),
      Text(v.artist, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70, fontSize: 12)),
      const SizedBox(height: 10),
      Row(children: [
        Text(_fmt(pos), style: const TextStyle(color: Colors.white70, fontSize: 11)),
        const SizedBox(width: 8),
        Expanded(child: LinearProgressIndicator(value: prog, minHeight: 4, color: const Color(0xFFF0A540), backgroundColor: Colors.white12)),
        const SizedBox(width: 8),
        Text(_fmt(dur), style: const TextStyle(color: Colors.white70, fontSize: 11)),
      ]),
      const SizedBox(height: 14),
      keys,
      const SizedBox(height: 10),
      InkWell(
        onTap: _newBatteries,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(low ? Icons.battery_alert : Icons.battery_full, size: 18, color: low ? Colors.redAccent : Colors.white70),
            const SizedBox(width: 4),
            Text('${(_battery * 100).round()}%', style: TextStyle(color: low ? Colors.redAccent : Colors.white54, fontSize: 11)),
          ]),
        ),
      ),
    ]);
    return Scaffold(
      backgroundColor: const Color(0xFF101014),
      body: SafeArea(
        child: Stack(children: [
          Row(children: [
            Expanded(flex: 6, child: Padding(padding: const EdgeInsets.fromLTRB(56, 8, 8, 8), child: cassette)),
            Expanded(flex: 5, child: Padding(padding: const EdgeInsets.fromLTRB(8, 8, 24, 8), child: panel)),
          ]),
          Positioned(left: 4, top: 4, child: IconButton(icon: const Icon(Icons.arrow_back, color: Colors.white70), onPressed: () => Navigator.of(context).maybePop())),
        ]),
      ),
    );
  }
}

/// Cassette de frente en horizontal: etiqueta arriba, ventana con los dos carretes girando y la cinta entre ellos.
class _CassettePainter extends CustomPainter {
  _CassettePainter(this.angL, this.angR, this.prog, this.hue, this.cover, this.label, this.counter);
  final double angL, angR, prog, hue;
  final ui.Image? cover;
  final String label, counter;

  @override
  void paint(Canvas c, Size s) {
    final W = s.width, H = s.height;
    final body = RRect.fromRectAndRadius(Offset.zero & s, Radius.circular(W * .03));
    final tint = HSLColor.fromAHSL(1, hue % 360, .35, .22).toColor();
    c.drawRRect(body, Paint()..shader = LinearGradient(colors: [tint.withOpacity(1), const Color(0xFF0E0E11)], begin: Alignment.topLeft, end: Alignment.bottomRight).createShader(Offset.zero & s));
    c.drawRRect(body, Paint()..style = PaintingStyle.stroke..strokeWidth = 1.5..color = const Color(0xFF55555C));
    // etiqueta
    final lab = RRect.fromRectAndRadius(Rect.fromLTWH(W * .07, H * .06, W * .86, H * .26), Radius.circular(W * .012));
    c.drawRRect(lab, Paint()..color = HSLColor.fromAHSL(1, hue % 360, .28, .9).toColor());
    if (cover != null) {
      c.save();
      c.clipRRect(lab);
      final box = Rect.fromLTWH(W * .07, H * .06, W * .20, H * .26);
      final k = math.max(box.width / cover!.width, box.height / cover!.height);
      c.drawImageRect(cover!, Rect.fromLTWH(0, 0, cover!.width.toDouble(), cover!.height.toDouble()),
          Rect.fromCenter(center: box.center, width: cover!.width * k, height: cover!.height * k), Paint()..filterQuality = FilterQuality.medium);
      c.restore();
    }
    c.drawLine(Offset(W * .30, H * .06), Offset(W * .30, H * .32), Paint()..color = const Color(0x66D04040)..strokeWidth = 1);
    final tp = TextPainter(
      text: TextSpan(text: label, style: TextStyle(fontSize: H * .075, fontFamily: 'cursive', fontWeight: FontWeight.w700, color: const Color(0xFF1F3C88))),
      textDirection: TextDirection.ltr,
      maxLines: 2,
      ellipsis: '…',
    )..layout(maxWidth: W * .58);
    tp.paint(c, Offset(W * .33, H * .19 - tp.height / 2));
    final ct = TextPainter(text: TextSpan(text: counter, style: TextStyle(color: const Color(0xFF3B3B3B), fontSize: H * .06, fontWeight: FontWeight.w800)), textDirection: TextDirection.ltr)..layout();
    ct.paint(c, Offset(W * .91 - ct.width, H * .09));
    // ventana
    final win = Rect.fromLTWH(W * .16, H * .38, W * .68, H * .42);
    final wr = RRect.fromRectAndRadius(win, Radius.circular(H * .05));
    c.drawRRect(wr, Paint()..shader = const LinearGradient(colors: [Color(0xFF2B2B31), Color(0xFF0A0A0D)], begin: Alignment.topLeft, end: Alignment.bottomRight).createShader(win));
    c.save();
    c.clipRRect(wr);
    final cy = win.center.dy;
    final hub = H * .075;
    final rMin = hub * 1.35, rMax = win.height * .48;
    final rs = rMax - (rMax - rMin) * prog; // suministro (izquierda) se vacía
    final rr = rMin + (rMax - rMin) * prog; // recogida (derecha) se llena
    final pl = Offset(W * .31, cy), pr = Offset(W * .69, cy);
    final tape = Paint()..color = const Color(0xFF3B2A20);
    c.drawCircle(pl, rs, tape);
    c.drawCircle(pr, rr, tape);
    // cinta tensa entre los rollos (parte baja)
    c.drawLine(Offset(pl.dx, pl.dy + rs), Offset(pr.dx, pr.dy + rr), Paint()..color = const Color(0xFF3B2A20)..strokeWidth = 2.5);
    void reel(Offset p, double ang) {
      c.drawCircle(p, hub * 1.18, Paint()..color = const Color(0xFFE9E9EC));
      c.drawCircle(p, hub * .92, Paint()..color = const Color(0xFF0A0A0C));
      for (var i = 0; i < 6; i++) {
        final a = ang + i * math.pi / 3;
        c.drawLine(p + Offset(math.cos(a), math.sin(a)) * hub * .55, p + Offset(math.cos(a), math.sin(a)) * hub * 1.0,
            Paint()..color = const Color(0xFFE9E9EC)..strokeWidth = math.max(2.0, hub * .22)..strokeCap = StrokeCap.butt);
      }
      c.drawCircle(p, hub * .22, Paint()..color = const Color(0xFF55555C));
    }
    reel(pl, angL);
    reel(pr, angR);
    c.drawPath(
        Path()
          ..moveTo(win.left, win.top + win.height * .35)
          ..lineTo(win.right, win.top)
          ..lineTo(win.right, win.top + win.height * .2)
          ..lineTo(win.left, win.top + win.height * .6)
          ..close(),
        Paint()..color = const Color(0x14FFFFFF));
    c.restore();
    c.drawRRect(wr, Paint()..style = PaintingStyle.stroke..strokeWidth = 1.2..color = const Color(0xFF55555C));
    // base trapezoidal
    final base = Path()
      ..moveTo(W * .22, H * .86)
      ..lineTo(W * .78, H * .86)
      ..lineTo(W * .72, H * .97)
      ..lineTo(W * .28, H * .97)
      ..close();
    c.drawPath(base, Paint()..color = const Color(0xFF0E0E11));
    c.drawPath(base, Paint()..style = PaintingStyle.stroke..strokeWidth = 1..color = const Color(0xFF44444A));
    for (final p in [Offset(W * .05, H * .06), Offset(W * .95, H * .06), Offset(W * .05, H * .94), Offset(W * .95, H * .94)]) {
      c.drawCircle(p, H * .018, Paint()..color = const Color(0xFF7A7A82));
    }
  }

  @override
  bool shouldRepaint(covariant _CassettePainter o) => o.angL != angL || o.angR != angR || o.prog != prog || o.counter != counter || o.label != label || o.cover != cover || o.hue != hue;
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
