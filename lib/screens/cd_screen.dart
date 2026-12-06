import 'dart:math' as math;
import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../audio/player_service.dart';
import '../models/vinyl.dart';
import '../models/vinyl_extras.dart';
import '../widgets/cover_art.dart';
import 'play_error.dart';

String _fmt(Duration d) {
  final m = d.inMinutes, s = d.inSeconds % 60;
  return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
}

/// Reproductor de CD: el disco lleva la portada a toda su superficie y gira (con inercia al pausar), con rayas
/// radiales estroboscópicas sutiles y reflejos fijos de arcoíris. Pantalla LCD con número de tema y tiempos.
class CdScreen extends StatefulWidget {
  const CdScreen({super.key, required this.vinyl});
  final Vinyl vinyl;

  @override
  State<CdScreen> createState() => _CdScreenState();
}

class _CdScreenState extends State<CdScreen> with SingleTickerProviderStateMixin {
  final _ps = PlayerService.instance;
  late final Ticker _ticker;
  Duration _last = Duration.zero;
  double _angle = 0;
  double _vel = 0; // rad/s
  static const _maxVel = 2 * math.pi * 2.2; // ≈ 2,2 vueltas por segundo
  bool _shuffle = false;
  bool _repeat = false;
  bool _loaded = false;
  bool _gone = false;

  void _load() {
    if (_loaded) return;
    setState(() => _gone = false);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _loaded = true);
    });
  }

  void _eject() {
    if (!mounted) return;
    setState(() => _loaded = false);
    Future.delayed(const Duration(milliseconds: 850), () {
      if (mounted && !_loaded) setState(() => _gone = true);
    });
  }

  Vinyl get v => widget.vinyl;
  bool get _playing => _ps.player.playing && _ps.nowPlaying.value?.id == v.id;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((t) {
      final dt = (t - _last).inMicroseconds / 1e6;
      _last = t;
      final target = _playing ? _maxVel : 0.0;
      // Acelera en ~0,8 s y frena con inercia en ~1,6 s.
      _vel += (target - _vel) * (1 - math.exp(-dt * (target > _vel ? 3.5 : 1.8)));
      if (_vel < .02 && target == 0) _vel = 0;
      _angle = (_angle + _vel * dt) % (2 * math.pi);
      setState(() {});
    })..start();
    _start();
    // Al abrir, el disco se coloca con zoom (de grande a su lugar).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _load();
    });
  }

  Future<void> _start() async {
    try {
      await _ps.start(v);
    } catch (_) {
      if (mounted) showPlayError(context, v);
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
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

  void _go(int d) {
    HapticFeedback.selectionClick();
    final n = v.tracks.length;
    if (n == 0) return;
    var i = (_ps.player.currentIndex ?? 0) + d;
    if (_shuffle && d > 0) i = math.Random().nextInt(n);
    if (_repeat) i = (i + n) % n;
    _ps.goTrack(i.clamp(0, n - 1));
  }

  @override
  Widget build(BuildContext context) {
    final n = v.tracks.length;
    final idx = (_ps.player.currentIndex ?? 0).clamp(0, math.max(0, n - 1)).toInt();
    final title = n == 0 ? v.title : v.tracks[idx];
    final pos = _ps.player.position;
    final dur = _ps.player.duration ?? Duration.zero;
    final prog = dur.inMilliseconds > 0 ? (pos.inMilliseconds / dur.inMilliseconds).clamp(0.0, 1.0) : 0.0;
    const gold = Color(0xFFE0B94A), cream = Color(0xFFEFE6D0), mute = Color(0xFFBDB39A);
    final secs = pos.inSeconds;
    final lcd = '${idx + 1}'.padLeft(2, '0');
    final tm = '${secs ~/ 60}:${(secs % 60).toString().padLeft(2, '0')}';
    return Scaffold(
      backgroundColor: const Color(0xFF0B0C0D),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: const Text('Reproductor CD', style: TextStyle(fontSize: 15, letterSpacing: 2.5, color: mute)),
        centerTitle: true,
      ),
      body: SafeArea(
        child: LayoutBuilder(builder: (context, c) {
          final pw = c.maxWidth - 32;
          final ph = math.min(pw * 1.04, c.maxHeight * .6);
          return SingleChildScrollView(
            child: Column(children: [
              const SizedBox(height: 6),
              Container(
                width: pw,
                height: ph,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(22),
                  gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF39424A), Color(0xFF1B2127), Color(0xFF2E373E)]),
                  border: Border.all(color: const Color(0xAAFFFFFF), width: 1.4),
                  boxShadow: const [BoxShadow(color: Color(0xCC000000), blurRadius: 26, offset: Offset(0, 14))],
                ),
                padding: const EdgeInsets.all(9),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: Stack(children: [
                    Positioned.fill(child: CustomPaint(painter: _PcbPainter())),
                    // Barra de LEDs verdes + POWER / PAIR.
                    Positioned(
                      left: 14,
                      right: 14,
                      top: 12,
                      child: Row(children: [
                        const _Silk('POWER'),
                        const SizedBox(width: 8),
                        Expanded(child: SizedBox(height: 10, child: CustomPaint(painter: _LedBar(_playing ? math.max(.08, prog.toDouble()) : 0)))),
                        const SizedBox(width: 8),
                        const _Silk('PAIR'),
                      ]),
                    ),
                    // Pantalla LCD azul de 7 segmentos.
                    Positioned(
                      left: 14,
                      top: 38,
                      width: (pw - 18 - 28) * .58,
                      height: (ph - 18) * .17,
                      child: CustomPaint(painter: _Lcd(lcd, tm, _loaded && _playing)),
                    ),
                    Positioned(
                      left: 14 + (pw - 18 - 28) * .60,
                      right: 14,
                      top: 38,
                      height: (ph - 18) * .17,
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, height: 1.15, color: Color(0xFFD9DEE2), fontWeight: FontWeight.w600)),
                        Text(v.artist, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10, color: Color(0xFF8FA0AC))),
                      ]),
                    ),
                    // Mecanismo transparente (abajo a la izquierda) y el disco encima.
                    Positioned(
                      left: 10,
                      bottom: 10,
                      width: (pw - 18) * .80,
                      height: (pw - 18) * .80,
                      child: GestureDetector(
                        onTap: () {
                          if (!_loaded) {
                            _load();
                            _ps.player.play();
                          }
                        },
                        child: Stack(alignment: Alignment.center, children: [
                          CustomPaint(size: Size.infinite, painter: _Mechanism()),
                          IgnorePointer(
                            child: Visibility(
                              visible: !_gone,
                              child: AnimatedScale(
                              scale: _loaded ? 1 : 18,
                              duration: const Duration(milliseconds: 800),
                              curve: _loaded ? Curves.easeOutCubic : Curves.easeInCubic,
                              child: AnimatedOpacity(
                                opacity: 1,
                                duration: Duration.zero,
                                child: FractionallySizedBox(
                                  widthFactor: .86,
                                  heightFactor: .86,
                                  child: _Disc(vinyl: v, size: (pw - 18) * .80 * .86, angle: _angle),
                                ),
                              ),
                            ),
                            ),
                          ),
                        ]),
                      ),
                    ),
                  ]),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                child: Column(children: [
                  SliderTheme(
                    data: SliderTheme.of(context).copyWith(trackHeight: 4, thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7), activeTrackColor: gold, inactiveTrackColor: const Color(0xFF2A2D30), thumbColor: cream),
                    child: Slider(
                      value: prog.toDouble(),
                      onChanged: dur.inMilliseconds > 0 ? (x) => _ps.player.seek(Duration(milliseconds: (x * dur.inMilliseconds).round())) : null,
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                      Text(_fmt(pos), style: const TextStyle(fontSize: 12, color: mute)),
                      Text('-${_fmt(dur - pos < Duration.zero ? Duration.zero : dur - pos)}', style: const TextStyle(fontSize: 12, color: mute)),
                    ]),
                  ),
                ]),
              ),
              const SizedBox(height: 8),
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                _RoundBtn(icon: Icons.skip_previous_rounded, label: 'Tema anterior', size: 56, onTap: () => _go(-1)),
                const SizedBox(width: 26),
                Semantics(
                  button: true,
                  label: _playing ? 'Pausa' : 'Reproducir',
                  child: GestureDetector(
                    onTap: () {
                      if (!_loaded) _load();
                      _toggle();
                    },
                    child: Container(
                      width: 80,
                      height: 80,
                      decoration: BoxDecoration(shape: BoxShape.circle, color: gold, boxShadow: [BoxShadow(color: gold.withOpacity(.28), blurRadius: 22, offset: const Offset(0, 8))]),
                      child: Icon(_playing ? Icons.pause_rounded : Icons.play_arrow_rounded, size: 42, color: const Color(0xFF1A1608)),
                    ),
                  ),
                ),
                const SizedBox(width: 26),
                _RoundBtn(icon: Icons.skip_next_rounded, label: 'Tema siguiente', size: 56, onTap: () => _go(1)),
              ]),
              const SizedBox(height: 14),
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                _Pill(label: 'Aleatorio', on: _shuffle, onTap: () => setState(() => _shuffle = !_shuffle)),
                const SizedBox(width: 12),
                _Pill(label: 'Repetir', on: _repeat, onTap: () => setState(() => _repeat = !_repeat)),
                const SizedBox(width: 12),
                _Pill(
                    label: _loaded ? 'Expulsar' : 'Cargar',
                    on: false,
                    onTap: () async {
                      if (_loaded) {
                        await _ps.player.pause();
                        _eject();
                      } else {
                        _load();
                      }
                    }),
              ]),
              const SizedBox(height: 16),
            ]),
          );
        }),
      ),
    );
  }
}

class _Silk extends StatelessWidget {
  const _Silk(this.t);
  final String t;
  @override
  Widget build(BuildContext context) => Text(t, style: const TextStyle(fontSize: 9, letterSpacing: 1.2, fontWeight: FontWeight.w700, color: Color(0xFFE9ECEE)));
}

/// Placa negra con pistas, chips y condensadores (serigrafía).
class _PcbPainter extends CustomPainter {
  @override
  void paint(Canvas c, Size s) {
    c.drawRect(Offset.zero & s, Paint()..color = const Color(0xFF08090A));
    final tr = Paint()..style = PaintingStyle.stroke..strokeWidth = 1..color = const Color(0xFF1B1F22);
    final rnd = math.Random(7);
    for (var i = 0; i < 22; i++) {
      final y = s.height * (.2 + rnd.nextDouble() * .75), x = s.width * rnd.nextDouble();
      c.drawPath(Path()..moveTo(x, y)..lineTo(x + 30 + rnd.nextDouble() * 50, y)..lineTo(x + 50 + rnd.nextDouble() * 50, y + 14), tr);
    }
    final chip = Paint()..color = const Color(0xFF15181A);
    final pin = Paint()..color = const Color(0xFF6A727A);
    void ic(double x, double y, double w, double h) {
      c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), const Radius.circular(2)), chip);
      for (var i = 0; i < 6; i++) {
        c.drawRect(Rect.fromLTWH(x + 3 + i * (w - 6) / 6, y - 2, 2, 2), pin);
        c.drawRect(Rect.fromLTWH(x + 3 + i * (w - 6) / 6, y + h, 2, 2), pin);
      }
    }
    ic(s.width * .70, s.height * .40, 38, 16);
    ic(s.width * .78, s.height * .56, 30, 14);
    for (var i = 0; i < 4; i++) {
      final o = Offset(s.width * .72 + i * 16, s.height * .80);
      c.drawCircle(o, 6, Paint()..color = const Color(0xFF23282B));
      c.drawCircle(o, 6, Paint()..style = PaintingStyle.stroke..color = const Color(0xFF3A4146));
    }
    c.drawRect(Rect.fromLTWH(s.width * .88, s.height * .30, 10, 22), Paint()..color = const Color(0xFFB9A24A));
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

class _LedBar extends CustomPainter {
  _LedBar(this.f);
  final double f;
  @override
  void paint(Canvas c, Size s) {
    const n = 14;
    final w = (s.width - (n - 1) * 3) / n;
    for (var i = 0; i < n; i++) {
      final on = i < (f * n).ceil();
      final r = RRect.fromRectAndRadius(Rect.fromLTWH(i * (w + 3), 0, w, s.height), const Radius.circular(2));
      if (on) c.drawRRect(r.inflate(2), Paint()..color = const Color(0x5539E36B)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4));
      c.drawRRect(r, Paint()..color = on ? const Color(0xFF39E36B) : const Color(0xFF123A1E));
    }
  }

  @override
  bool shouldRepaint(covariant _LedBar old) => old.f != f;
}

/// Pantalla azul con dígitos de 7 segmentos: número de tema, tiempo y batería.
class _Lcd extends CustomPainter {
  _Lcd(this.track, this.time, this.on);
  final String track, time;
  final bool on;
  static const _seg = {
    '0': 'abcdef', '1': 'bc', '2': 'abdeg', '3': 'abcdg', '4': 'bcfg', '5': 'acdfg', '6': 'acdefg', '7': 'abc', '8': 'abcdefg', '9': 'abcdfg',
  };

  void _digit(Canvas c, String ch, Rect r, Paint p) {
    final on = _seg[ch] ?? '';
    final t = r.width * .17, w = r.width, h = r.height;
    final hz = [Rect.fromLTWH(r.left + t * .6, r.top, w - t * 1.2, t), Rect.fromLTWH(r.left + t * .6, r.top + h / 2 - t / 2, w - t * 1.2, t), Rect.fromLTWH(r.left + t * .6, r.bottom - t, w - t * 1.2, t)];
    final vt = (double x, double y) => Rect.fromLTWH(x, y, t, h / 2 - t * 1.1);
    final segs = {
      'a': hz[0], 'g': hz[1], 'd': hz[2],
      'f': vt(r.left, r.top + t * .6), 'b': vt(r.right - t, r.top + t * .6),
      'e': vt(r.left, r.top + h / 2 + t * .5), 'c': vt(r.right - t, r.top + h / 2 + t * .5),
    };
    final dim = Paint()..color = const Color(0x22FFFFFF);
    segs.forEach((k, rect) => c.drawRRect(RRect.fromRectAndRadius(rect, Radius.circular(t / 2)), on.contains(k) ? p : dim));
  }

  @override
  void paint(Canvas c, Size s) {
    final bg = RRect.fromRectAndRadius(Offset.zero & s, const Radius.circular(6));
    c.drawRRect(bg, Paint()..color = const Color(0xFF1F6FE0));
    c.drawRRect(bg, Paint()..style = PaintingStyle.stroke..strokeWidth = 2..color = const Color(0xFF0B2A5C));
    final ink = Paint()..color = const Color(0xFFF2F8FF);
    final dh = s.height * .62, dw = dh * .52, top = (s.height - dh) / 2;
    var x = 10.0;
    for (final ch in track.split('')) {
      _digit(c, ch, Rect.fromLTWH(x, top, dw, dh), ink);
      x += dw + 5;
    }
    x += dw * .5;
    for (final ch in time.split('')) {
      if (ch == ':') {
        c.drawCircle(Offset(x + 2, top + dh * .32), 1.8, ink);
        c.drawCircle(Offset(x + 2, top + dh * .70), 1.8, ink);
        x += 8;
      } else {
        _digit(c, ch, Rect.fromLTWH(x, top, dw, dh), ink);
        x += dw + 5;
      }
    }
    // Batería.
    final bx = s.width - 26, by = 6.0;
    c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(bx, by, 16, 8), const Radius.circular(1.5)), Paint()..style = PaintingStyle.stroke..color = const Color(0xFFF2F8FF));
    c.drawRect(Rect.fromLTWH(bx + 16, by + 2.5, 2, 3), ink);
    c.drawRect(Rect.fromLTWH(bx + 2, by + 2, 9, 4), ink);
  }

  @override
  bool shouldRepaint(covariant _Lcd old) => old.track != track || old.time != time;
}

/// Mecanismo transparente de la unidad: bandeja circular de acrílico, eje central y brazo del láser.
class _Mechanism extends CustomPainter {
  @override
  void paint(Canvas c, Size s) {
    final ctr = s.center(Offset.zero);
    final r = s.width / 2;
    c.drawCircle(ctr, r * .97, Paint()..color = const Color(0x1AFFFFFF));
    c.drawCircle(ctr, r * .97, Paint()..style = PaintingStyle.stroke..strokeWidth = 1.5..color = const Color(0x66FFFFFF));
    c.drawCircle(ctr, r * .90, Paint()..style = PaintingStyle.stroke..color = const Color(0x33FFFFFF));
    // Brazo / carro del láser.
    c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(ctr.dx - 5, ctr.dy - r * .95, 10, r * .95), const Radius.circular(4)), Paint()..color = const Color(0x55B9C2CA));
    c.drawCircle(ctr.translate(0, -r * .5), 7, Paint()..color = const Color(0xAA7B858D));
    // Motor y eje.
    c.drawCircle(ctr, r * .2, Paint()..color = const Color(0xCC1A1E22));
    c.drawCircle(ctr, r * .2, Paint()..style = PaintingStyle.stroke..strokeWidth = 1.5..color = const Color(0x99C7CED4));
    c.drawCircle(ctr, r * .055, Paint()..color = const Color(0xFFB9C2CA));
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

class _RoundBtn extends StatelessWidget {
  const _RoundBtn({required this.icon, required this.label, required this.size, required this.onTap});
  final IconData icon;
  final String label;
  final double size;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: label,
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(shape: BoxShape.circle, color: const Color(0xFF17191B), border: Border.all(color: const Color(0xFF3A3D40))),
            child: Icon(icon, size: 28, color: const Color(0xFFEFE6D0)),
          ),
        ),
      );
}

class _Pill extends StatelessWidget {
  const _Pill({required this.label, required this.on, required this.onTap});
  final String label;
  final bool on;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: Container(
          height: 44,
          padding: const EdgeInsets.symmetric(horizontal: 18),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: on ? const Color(0xFFE0B94A) : const Color(0xFF3A3D40)),
          ),
          child: Text(label, style: TextStyle(fontSize: 13, color: on ? const Color(0xFFE0B94A) : const Color(0xFFBDB39A))),
        ),
      );
}

/// Disco: portada recortada en círculo que gira; reflejos y agujero fijos encima.
class _Disc extends StatelessWidget {
  const _Disc({required this.vinyl, required this.size, required this.angle});
  final Vinyl vinyl;
  final double size;
  final double angle;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: const BoxDecoration(shape: BoxShape.circle, boxShadow: [BoxShadow(color: Color(0xA6000000), blurRadius: 30, offset: Offset(0, 16))]),
      child: Stack(alignment: Alignment.center, children: [
        Transform.rotate(
          angle: angle,
          child: ClipOval(
            child: SizedBox(
              width: size,
              height: size,
              child: Stack(fit: StackFit.expand, children: [
                vinyl.labelUrl != null
                    ? buildCoverImage(vinyl.labelUrl!, cacheWidth: 800, fallback: CoverArt(vinyl: vinyl, radius: 0))
                    : CoverArt(vinyl: vinyl, radius: 0),
                CustomPaint(painter: _StrobePainter()),
              ]),
            ),
          ),
        ),
        IgnorePointer(child: CustomPaint(size: Size(size, size), painter: _SheenPainter())),
      ]),
    );
  }
}

class _StrobePainter extends CustomPainter {
  @override
  void paint(Canvas c, Size s) {
    final ctr = s.center(Offset.zero);
    final r = s.width / 2;
    // Rayas radiales finas: hacen visible el giro (efecto estroboscópico).
    final p = Paint()..color = const Color(0x1AFFFFFF);
    const n = 30;
    for (var i = 0; i < n; i++) {
      final a0 = i * 2 * math.pi / n;
      final path = Path()
        ..moveTo(ctr.dx, ctr.dy)
        ..arcTo(Rect.fromCircle(center: ctr, radius: r), a0, math.pi / n * .8, false)
        ..close();
      c.drawPath(path, p);
    }
    final ring = Paint()..style = PaintingStyle.stroke..strokeWidth = 1..color = const Color(0x2EFFFFFF);
    c.drawCircle(ctr, r * .8, ring);
    c.drawCircle(ctr, r * .45, ring);
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

class _SheenPainter extends CustomPainter {
  @override
  void paint(Canvas c, Size s) {
    final ctr = s.center(Offset.zero);
    final r = s.width / 2;
    final rect = Rect.fromCircle(center: ctr, radius: r);
    c.drawCircle(
      ctr,
      r,
      Paint()
        ..shader = SweepGradient(startAngle: 3.5, endAngle: 3.5 + 2 * math.pi, colors: const [
          Color(0x00FFFFFF), Color(0x47FFFFFF), Color(0x00FFFFFF), Color(0x2E78C8FF), Color(0x29FF78C8), Color(0x00FFFFFF), Color(0x38FFFFFF), Color(0x00FFFFFF),
        ], stops: const [0, .06, .15, .33, .42, .53, .7, .8]).createShader(rect),
    );
    // Aro transparente del centro y agujero.
    c.drawCircle(ctr, r * .32, Paint()..color = const Color(0x38D2D7DC));
    c.drawCircle(ctr, r * .32, Paint()..style = PaintingStyle.stroke..strokeWidth = 1..color = const Color(0x59FFFFFF));
    c.drawCircle(ctr, r * .147, Paint()..color = const Color(0xFF0B0C0D));
    c.drawCircle(ctr, r * .147, Paint()..style = PaintingStyle.stroke..strokeWidth = 2..color = const Color(0x40FFFFFF));
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}
