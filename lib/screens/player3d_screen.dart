import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../audio/player_service.dart';
import '../data/objects3d.dart';
import '../data/ui_settings.dart';
import '../models/vinyl.dart';
import '../widgets/mini3d.dart';
import '../widgets/scene_parts.dart';

/// Escena 3D del reproductor (tocadiscos o deck de cassette) que reacciona al audio real:
/// el plato / los carretes giran solo si suena, el brazo avanza con la posición del tema.
/// Cámara libre (arrastrar = orbitar, pellizcar = zoom), balanceo suave y vista ampliada
/// de la aguja (o de los carretes).
class Player3DScreen extends StatefulWidget {
  const Player3DScreen({super.key, required this.vinyl, this.reel = false});
  final Vinyl vinyl;

  /// Cinta abierta (dos carretes grandes) en vez del deck de cassette.
  final bool reel;

  @override
  State<Player3DScreen> createState() => _Player3DScreenState();
}

class _Player3DScreenState extends State<Player3DScreen> with SingleTickerProviderStateMixin {
  late final Ticker _tick;
  Duration _last = Duration.zero;
  double _t = 0;

  double _yaw = 0, _pitch = .62, _zoom = 1, _z0 = 1;
  bool _touch = false;
  double _focus = 0, _focusTarget = 0; // 0 vista general, 1 aguja / carretes

  double _spin = 0, _omega = 0, _arm = 0, _prog = 0, _spinL = 0, _spinR = 0;
  ui.Image? _face, _label, _reel;
  bool _ready = false;

  Vinyl get v => widget.vinyl;
  bool get _tape => v.isTape && !widget.reel;

  late final double _phiOut = _phiFor(.86), _phiIn = _phiFor(.34), _phiRest = _phiFor(1.35);
  static const _pivot = V3(1.4, -.12, .85);
  static const _armLen = 2.0;
  static const _platter = V3(-.45, 0, 0);

  /// Ángulo del brazo para que la aguja quede a [rho] del centro del disco.
  double _phiFor(double rho) {
    var best = .4, bd = 9.0;
    for (var p = .05; p < 1.2; p += .002) {
      final tx = _pivot.x - _armLen * math.cos(p), tz = _pivot.z - _armLen * math.sin(p);
      final d = ((math.sqrt((tx - _platter.x) * (tx - _platter.x) + (tz - _platter.z) * (tz - _platter.z))) - rho).abs();
      if (d < bd) {
        bd = d;
        best = p;
      }
    }
    return best;
  }

  @override
  void initState() {
    super.initState();
    _load();
    _tick = createTicker(_onTick)..start();
  }

  Future<void> _load() async {
    try {
      _label = await Objects3D.labelImage(v, tape: _tape);
      _reel = await reelImage();
      if (!_tape && !widget.reel) _face = await _discFace(_label);
    } catch (_) {}
    if (mounted) setState(() => _ready = true);
  }

  Future<ui.Image> _discFace(ui.Image? label) async {
    const s = 512.0;
    final rec = ui.PictureRecorder();
    final c = Canvas(rec);
    const o = Offset(s / 2, s / 2);
    c.drawCircle(o, s / 2, Paint()..color = const Color(0xFF0C0C0F));
    for (var r = .46; r < .98; r += .035) {
      c.drawCircle(o, s / 2 * r, Paint()..style = PaintingStyle.stroke..strokeWidth = 1..color = const Color(0x1AFFFFFF));
    }
    c.drawCircle(
      o,
      s / 2,
      Paint()
        ..shader = const SweepGradient(
          colors: [Color(0x00FFFFFF), Color(0x30FFFFFF), Color(0x00FFFFFF), Color(0x30FFFFFF), Color(0x00FFFFFF)],
        ).createShader(Rect.fromCircle(center: o, radius: s / 2)),
    );
    if (label != null) {
      c.save();
      c.clipPath(Path()..addOval(Rect.fromCircle(center: o, radius: s * .2)));
      c.drawImageRect(label, Rect.fromLTWH(0, 0, label.width.toDouble(), label.height.toDouble()),
          Rect.fromCircle(center: o, radius: s * .2), Paint()..filterQuality = FilterQuality.medium);
      c.restore();
    }
    c.drawCircle(o, s * .012, Paint()..color = const Color(0xFF050506));
    return rec.endRecording().toImage(s.round(), s.round());
  }

  bool get _playing {
    final a = PlayerService.instance;
    return a.nowPlaying.value?.id == v.id && a.player.playing;
  }

  int _frame = 0;

  void _onTick(Duration d) {
    final dt = ((d - _last).inMicroseconds / 1e6).clamp(0.0, .1);
    _last = d;
    // Modo ahorro: 30 cuadros por segundo.
    if (UiSettings.powerSave.value && (++_frame).isOdd) return;
    _t += dt;
    final playing = _playing;
    _omega += ((playing ? 3.49 : 0.0) - _omega) * math.min(1.0, dt * (playing ? 1.4 : .9));
    _spin += _omega * dt;
    // Cinta abierta: la cinta pasa a ritmo constante; el carrete casi vacío gira más rápido.
    final w = _omega / 3.49;
    _spinL += w * dt * 3.2 * (0.7 / (0.92 - 0.45 * _prog));
    _spinR += w * dt * 3.2 * (0.7 / (0.47 + 0.45 * _prog));
    _arm += ((playing ? 1.0 : 0.0) - _arm) * math.min(1.0, dt * 2.2);
    _focus += (_focusTarget - _focus) * math.min(1.0, dt * 4);
    final pl = PlayerService.instance.player;
    final dur = pl.duration?.inMilliseconds ?? 0;
    if (dur > 0) _prog = (pl.position.inMilliseconds / dur).clamp(0.0, 1.0);
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _tick.dispose();
    super.dispose();
  }

  Future<void> _toggle() async {
    final a = PlayerService.instance;
    if (v.trackUrls.isEmpty) return;
    if (a.nowPlaying.value?.id != v.id) {
      await a.start(v);
    } else if (a.player.playing) {
      await a.player.pause();
    } else {
      await a.player.play();
    }
  }

  // ------------------------------------------------------------- escena

  List<Face3> _turntable(bool fine) {
    final wood = UiSettings.plinthColors.first;
    final n = fine ? 40 : 24;
    final arm = _arm;
    final rho = _phiOut == 0 ? .86 : .86 + (.34 - .86) * _prog;
    final phiPlay = _phiFor(rho);
    final phi = _phiRest + (phiPlay - _phiRest) * arm;
    final lift = -.09 * (1 - arm);
    final dir = V3(-math.cos(phi), 0, -math.sin(phi));
    final tip = V3(_pivot.x + dir.x * _armLen, _pivot.y + lift, _pivot.z + dir.z * _armLen);
    // brazo: caja desde el pivote hasta la punta (se arma alineada con x y se gira)
    final armBox = box3(V3(_pivot.x - _armLen / 2, _pivot.y + lift, _pivot.z), _armLen, .05, .06,
        side: const Color(0xFFC9C9D0));
    final head = box3(V3(_pivot.x - _armLen - .08, _pivot.y + lift, _pivot.z), .24, .06, .13, side: const Color(0xFF2A2A30));
    final needle = box3(V3(_pivot.x - _armLen - .16, _pivot.y + lift + .05, _pivot.z), .02, .06, .02, side: const Color(0xFFEFEFF3));
    final swing = rotateY([...armBox, ...head, ...needle], _pivot, -(phi - 0)) ;
    return [
      ...box3(V3(0, .13, 0), 3.7, .26, 2.7, side: Color.lerp(wood, Colors.black, .25)!),
      topFace(const V3(0, 0, 0), 3.7, 2.7, null, wood),
      ...cyl(_platter + const V3(0, -.05, 0), .98, .08, side: const Color(0xFFB5B5BD), top: const Color(0xFF4A4A52), n: n),
      ...cyl(_platter + const V3(0, -.11, 0), .92, .03, side: const Color(0xFF050506), top: const Color(0xFF101013), image: _face, spin: _spin, n: n),
      ...cyl(_platter + const V3(0, -.17, 0), .03, .1, side: const Color(0xFFDADAE0), top: const Color(0xFFEFEFF3), n: 10),
      ...cyl(_pivot + const V3(0, -.04, 0), .17, .16, side: const Color(0xFF8E8E96), top: const Color(0xFFD5D5DB), n: 20),
      ...swing,
      // botón de encendido y regulador de velocidad
      ...cyl(const V3(1.3, -.03, -.95), .1, .06, side: const Color(0xFF8E8E96), top: playingColor(), n: 14),
      ..._tip(tip),
    ];
  }

  Color playingColor() => _playing ? const Color(0xFF4CAF50) : const Color(0xFF7A2A2A);

  // Sombra suave de la aguja sobre el disco (marca de contacto).
  List<Face3> _tip(V3 tip) => _arm > .6
      ? cyl(V3(tip.x, -.13, tip.z), .035, .004, side: const Color(0x00000000), top: const Color(0x66000000), n: 10)
      : const [];

  List<Face3> _reel3d(bool fine) {
    final n = fine ? 36 : 22;
    final body = UiSettings.plinthColors.first;
    const brown = Color(0xFF4A3220);
    final rl = .34 + .55 * (1 - _prog), rr = .34 + .55 * _prog;
    return [
      ...box3(const V3(0, .16, 0), 3.9, .32, 2.5, side: const Color(0xFF2C2C32)),
      topFace(const V3(0, 0, 0), 3.9, 2.5, null, Color.lerp(body, const Color(0xFF3A3A42), .6)!),
      ...cyl(const V3(-1.0, -.05, .2), rl, .06, side: brown, top: brown, n: n),
      ...cyl(const V3(1.0, -.05, .2), rr, .06, side: brown, top: brown, n: n),
      ...cyl(const V3(-1.0, -.1, .2), .3, .04, side: const Color(0xFF1A1A1E), top: const Color(0xFF1A1A1E), image: _reel, spin: _spinL, n: n),
      ...cyl(const V3(1.0, -.1, .2), .3, .04, side: const Color(0xFF1A1A1E), top: const Color(0xFF1A1A1E), image: _reel, spin: _spinR, n: n),
      // recorrido de la cinta y cabezales
      ...box3(const V3(0, -.06, -.55), 2.0 * 1.0, .012, .02, side: brown),
      ...box3(const V3(-.35, -.08, -.7), .22, .1, .18, side: const Color(0xFFB5B5BD)),
      ...box3(const V3(0, -.08, -.7), .22, .1, .18, side: const Color(0xFF8E8E96)),
      ...box3(const V3(.35, -.08, -.7), .22, .1, .18, side: const Color(0xFFB5B5BD)),
    ];
  }

  List<Face3> _deck(bool fine) {
    final n = fine ? 32 : 20;
    final body = UiSettings.plinthColors.first;
    final r = _spin;
    return [
      ...box3(const V3(0, .2, 0), 3.4, .4, 2.5, side: Color.lerp(body, Colors.black, .35)!),
      topFace(const V3(0, -.0, 0), 3.4, 2.5, null, Color.lerp(body, Colors.black, .2)!),
      // cassette tumbado
      ...box3(const V3(0, -.09, 0), 2.2, .16, 1.45, side: const Color(0xFF26262C)),
      topFace(const V3(0, -.175, 0), 2.2, 1.45, _label, const Color(0xFFEDE6D2)),
      ...cyl(const V3(-.55, -.2, -.05), .27, .03, side: const Color(0xFF1A1A1E), top: const Color(0xFF1A1A1E), image: _reel, spin: r * 1.4, n: n),
      ...cyl(const V3(.55, -.2, -.05), .27, .03, side: const Color(0xFF1A1A1E), top: const Color(0xFF1A1A1E), image: _reel, spin: r, n: n),
      // medidor
      ...box3(V3(0, -.03, -1.0), 1.4 * (.2 + .8 * _omega / 3.49), .05, .1, side: const Color(0xFF4CAF50)),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final fine = !UiSettings.powerSave.value;
    final sway = _touch ? 0.0 : math.sin(_t * .5) * .035;
    final yaw = _yaw + sway;
    final pitch = (_pitch + _focus * .3).clamp(-.2, 1.3);
    final zoom = _zoom * (1 + 1.6 * _focus);
    final size = MediaQuery.of(context).size;
    final k = size.shortestSide * .26 * zoom;
    final focusPt = widget.reel ? const V3(0, -.08, -.6) : _tape ? const V3(0, -.2, 0) : V3(_pivot.x - 1.8, -.1, -.1);
    final pan = -ScenePan.project(focusPt, yaw, pitch, k) * _focus;
    final title = v.single && v.tracks.isNotEmpty ? v.tracks.first : v.title;
    return Scaffold(
      backgroundColor: const Color(0xFF08080B),
      appBar: AppBar(backgroundColor: Colors.transparent, title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis)),
      body: Column(children: [
        Expanded(
          child: !_ready
              ? const Center(child: CircularProgressIndicator())
              : GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onScaleStart: (_) {
                    _touch = true;
                    _z0 = _zoom;
                  },
                  onScaleUpdate: (d) {
                    if (d.pointerCount >= 2) {
                      _zoom = (_z0 * d.scale).clamp(.6, 2.5);
                    } else {
                      _yaw += d.focalPointDelta.dx * .01;
                      _pitch = (_pitch - d.focalPointDelta.dy * .006).clamp(.1, 1.3);
                    }
                  },
                  onScaleEnd: (_) => _touch = false,
                  onDoubleTap: () => setState(() {
                    _yaw = 0;
                    _pitch = .62;
                    _zoom = 1;
                  }),
                  child: SizedBox.expand(
                    child: CustomPaint(
                      painter: Scene3DPainter(widget.reel ? _reel3d(fine) : (_tape ? _deck(fine) : _turntable(fine)), yaw, pitch, scale: .26 * zoom, pan: pan, topLight: true),
                    ),
                  ),
                ),
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              FilledButton.icon(
                onPressed: v.trackUrls.isEmpty ? null : _toggle,
                icon: Icon(_playing ? Icons.pause : Icons.play_arrow),
                label: Text(_playing ? 'Pausa' : 'Reproducir'),
              ),
              const SizedBox(width: 12),
              OutlinedButton.icon(
                onPressed: () => setState(() => _focusTarget = _focusTarget == 0 ? 1 : 0),
                icon: const Icon(Icons.zoom_in),
                label: Text(_focusTarget == 0 ? (widget.reel ? 'Ver cabezales' : (_tape ? 'Ver carretes' : 'Ver aguja')) : 'Vista general'),
              ),
            ]),
          ),
        ),
      ]),
    );
  }
}

/// Proyección usada para centrar la cámara en un punto de la escena.
class ScenePan {
  static Offset project(V3 p, double yaw, double pitch, double k) => Scene3DPainter.project(p, yaw, pitch, k);
}
