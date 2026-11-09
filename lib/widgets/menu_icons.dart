import 'dart:math' as math;

import 'package:flutter/material.dart';

enum MenuIconKind { turntable, deck, dj, reel, equalizer, gear, covers, search }

/// Icono 3D del carrusel principal: objeto dibujado con volumen, luz y sombra, sin recuadro.
class MenuIconCard extends StatelessWidget {
  const MenuIconCard({super.key, required this.kind, required this.label, this.sub});

  final MenuIconKind kind;
  final String label;
  final String? sub;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Expanded(child: CustomPaint(painter: _IconPainter(kind), size: Size.infinite)),
        const SizedBox(height: 6),
        Text(label,
            maxLines: 2,
            textAlign: TextAlign.center,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
      ],
    );
  }
}

class _IconPainter extends CustomPainter {
  _IconPainter(this.kind);
  final MenuIconKind kind;

  static const _gold = Color(0xFFE8C14A);
  static const _steel = Color(0xFFB9BCC6);

  @override
  void paint(Canvas c, Size s) {
    final side = math.min(s.width, s.height);
    c.translate((s.width - side) / 2, (s.height - side) / 2);
    c.scale(side / 100);
    // Suelo: halo suave detrás del objeto.
    c.drawCircle(
      const Offset(50, 54),
      46,
      Paint()
        ..shader = const RadialGradient(colors: [Color(0x33FFFFFF), Color(0x00FFFFFF)])
            .createShader(Rect.fromCircle(center: const Offset(50, 54), radius: 46)),
    );
    switch (kind) {
      case MenuIconKind.turntable:
        _turntable(c);
      case MenuIconKind.deck:
        _deck(c);
      case MenuIconKind.dj:
        _dj(c);
      case MenuIconKind.reel:
        _reel(c);
      case MenuIconKind.equalizer:
        _eq(c);
      case MenuIconKind.gear:
        _gear(c);
      case MenuIconKind.covers:
        _covers(c);
      case MenuIconKind.search:
        _search(c);
    }
  }

  // ───────── utilidades de volumen ─────────
  Color _l(Color a, double t) => Color.lerp(a, Colors.white, t)!;
  Color _d(Color a, double t) => Color.lerp(a, Colors.black, t)!;

  void _ground(Canvas c, double cx, double cy, double rx, double ry) {
    c.drawOval(
      Rect.fromCenter(center: Offset(cx, cy), width: rx * 2, height: ry * 2),
      Paint()..color = const Color(0xB0000000)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
    );
  }

  /// Caja vista desde arriba y un poco de frente: cara superior + frente con grosor.
  void _box(Canvas c, Rect top, double depth, Color base, {double rad = 5, bool grain = false}) {
    final front = RRect.fromLTRBR(top.left, top.top + rad, top.right, top.bottom + depth, Radius.circular(rad));
    c.drawRRect(
      front,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [_d(base, .25), _d(base, .62)],
        ).createShader(front.outerRect),
    );
    final face = RRect.fromRectAndRadius(top, Radius.circular(rad));
    c.drawRRect(
      face,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [_l(base, .30), base, _d(base, .30)],
          stops: const [0, .45, 1],
        ).createShader(top),
    );
    if (grain) {
      c.save();
      c.clipRRect(face);
      for (var i = 0; i < 26; i++) {
        final y = top.top + (i + .5) * top.height / 26;
        final w = math.sin(i * 12.9898) * 43758.5453;
        final f = w - w.floorToDouble();
        c.drawPath(
          Path()
            ..moveTo(top.left, y)
            ..cubicTo(top.left + top.width * .3, y + f * 2.5 - 1.2, top.left + top.width * .65, y - f * 2.5 + 1.2, top.right, y + f - .5),
          Paint()..style = PaintingStyle.stroke..strokeWidth = .35 + f * .5..color = Colors.black.withOpacity(.10 + f * .16),
        );
      }
      c.restore();
    }
    // sombra interior inferior y brillo de borde superior
    c.drawRRect(face.deflate(.5), Paint()..style = PaintingStyle.stroke..strokeWidth = .9..color = _l(base, .55).withOpacity(.7));
    c.drawLine(Offset(top.left + rad, top.top + .8), Offset(top.right - rad, top.top + .8), Paint()..strokeWidth = .7..color = Colors.white54);
    c.drawLine(Offset(top.left + rad, top.bottom + .4), Offset(top.right - rad, top.bottom + .4), Paint()..strokeWidth = .8..color = Colors.black54);
  }

  void _screw(Canvas c, Offset o, [double r = 1.3]) {
    c.drawCircle(o, r, Paint()..color = const Color(0xFF8E9099));
    c.drawLine(o.translate(-r * .7, 0), o.translate(r * .7, 0), Paint()..strokeWidth = .5..color = Colors.black87);
  }

  /// Plato / elipse con grosor.
  void _puck(Canvas c, Offset o, double rx, double ry, double depth, Color base) {
    final side = Path()
      ..addOval(Rect.fromCenter(center: o.translate(0, depth), width: rx * 2, height: ry * 2))
      ..addRect(Rect.fromLTRB(o.dx - rx, o.dy, o.dx + rx, o.dy + depth));
    c.drawPath(side, Paint()..color = _d(base, .55));
    c.drawOval(
      Rect.fromCenter(center: o, width: rx * 2, height: ry * 2),
      Paint()
        ..shader = RadialGradient(center: const Alignment(-.35, -.45), radius: 1.05, colors: [_l(base, .35), base, _d(base, .45)])
            .createShader(Rect.fromCenter(center: o, width: rx * 2, height: ry * 2)),
    );
  }

  void _ball(Canvas c, Offset o, double r, Color base) {
    c.drawCircle(o.translate(r * .15, r * .35), r, Paint()..color = Colors.black45..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2));
    final rect = Rect.fromCircle(center: o, radius: r);
    c.drawCircle(o, r, Paint()..shader = RadialGradient(center: const Alignment(-.4, -.5), radius: 1.0, colors: [_l(base, .75), base, _d(base, .65)], stops: const [0, .5, 1]).createShader(rect));
    c.drawCircle(o.translate(-r * .35, -r * .4), r * .22, Paint()..color = Colors.white.withOpacity(.55));
  }

  /// Perilla metálica moleteada con indicador.
  void _knob(Canvas c, Offset o, double r, {double ang = -2.2}) {
    final rect = Rect.fromCircle(center: o, radius: r);
    c.drawCircle(o.translate(.6, 1.4), r, Paint()..color = Colors.black54..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.4));
    c.drawCircle(o, r, Paint()..shader = const SweepGradient(colors: [Color(0xFFEDEEF2), Color(0xFF6D6F78), Color(0xFFD5D7DD), Color(0xFF585A63), Color(0xFFEDEEF2)]).createShader(rect));
    final n = (r * 4).round().clamp(12, 26);
    for (var i = 0; i < n; i++) {
      final a = i * 2 * math.pi / n;
      c.drawLine(o + Offset(math.cos(a), math.sin(a)) * (r * .8), o + Offset(math.cos(a), math.sin(a)) * r, Paint()..strokeWidth = .35..color = Colors.black54);
    }
    c.drawCircle(o, r * .62, Paint()..shader = const RadialGradient(center: Alignment(-.4, -.5), colors: [Color(0xFFA7A9B3), Color(0xFF3A3C45)]).createShader(rect));
    c.drawLine(o, o + Offset(math.cos(ang), math.sin(ang)) * (r * .58), Paint()..strokeWidth = r * .2..strokeCap = StrokeCap.round..color = Colors.white);
  }

  void _gloss(Canvas c, Rect r, {double rad = 5}) {
    c.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(r.left + 1.5, r.top + 1.5, r.width - 3, r.height * .38), Radius.circular(rad)),
      Paint()..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x40FFFFFF), Color(0x00FFFFFF)]).createShader(r),
    );
  }

  void _grooves(Canvas c, Offset o, double rx, double ry, List<double> fr) {
    for (final f in fr) {
      c.drawOval(Rect.fromCenter(center: o, width: rx * 2 * f, height: ry * 2 * f), Paint()..style = PaintingStyle.stroke..strokeWidth = .45..color = const Color(0x2EFFFFFF));
    }
    // brillo cónico del vinilo
    c.save();
    c.clipPath(Path()..addOval(Rect.fromCenter(center: o, width: rx * 2, height: ry * 2)));
    c.drawOval(
      Rect.fromCenter(center: o, width: rx * 2, height: ry * 2),
      Paint()..shader = const SweepGradient(colors: [Color(0x00FFFFFF), Color(0x38FFFFFF), Color(0x00FFFFFF), Color(0x38FFFFFF), Color(0x00FFFFFF)]).createShader(Rect.fromCenter(center: o, width: rx * 2, height: ry * 2)),
    );
    c.restore();
  }

  // ───────── iconos ─────────
  void _turntable(Canvas c) {
    _ground(c, 50, 84, 44, 6);
    _box(c, const Rect.fromLTWH(6, 34, 88, 44), 10, const Color(0xFF8A5A33), rad: 5, grain: true);
    const o = Offset(44, 56);
    _puck(c, o, 32, 17, 3.5, const Color(0xFF9AA0AA));
    _puck(c, o.translate(0, -1), 29, 15.2, 2, const Color(0xFF141416));
    _grooves(c, o.translate(0, -1), 29, 15.2, [.92, .8, .68, .56, .44]);
    _puck(c, o.translate(0, -2.2), 9, 4.7, 1, const Color(0xFFD6492F));
    c.drawOval(Rect.fromCenter(center: o.translate(0, -2.6), width: 14, height: 7.4), Paint()..style = PaintingStyle.stroke..strokeWidth = .5..color = Colors.white38);
    _ball(c, o.translate(0, -3.6), 1.8, _steel);
    // brazo
    _puck(c, const Offset(84, 46), 6, 3, 3, const Color(0xFF9AA0AA));
    _ball(c, const Offset(84, 44), 3.2, _steel);
    final arm = Paint()..strokeCap = StrokeCap.round..strokeWidth = 2.6..shader = const LinearGradient(colors: [Color(0xFFF1F1F5), Color(0xFF7B7E88)]).createShader(const Rect.fromLTRB(56, 44, 84, 66));
    c.drawLine(const Offset(84, 44), const Offset(62, 60), arm);
    c.drawLine(const Offset(62, 60), const Offset(57, 63.5), Paint()..strokeCap = StrokeCap.round..strokeWidth = 4..color = const Color(0xFF1A1A1C));
    c.drawLine(const Offset(63, 59.2), const Offset(60, 61.2), Paint()..strokeCap = StrokeCap.round..strokeWidth = 1.2..color = _gold);
    // botones de arranque
    // puntos estroboscópicos en el borde del plato
    for (var i = 0; i < 36; i++) {
      final a = i * 2 * math.pi / 36;
      c.drawCircle(Offset(o.dx + math.cos(a) * 31, o.dy + 1 + math.sin(a) * 16.4), .45, Paint()..color = Colors.white70);
    }
    _knob(c, const Offset(16, 71), 3.6);
    _ball(c, const Offset(26, 72), 2.2, _gold);
    _screw(c, const Offset(9, 38));
    _screw(c, const Offset(91, 38));
  }

  void _reelHub(Canvas c, Offset o, double r, double rot) {
    _puck(c, o, r, r * .62, 2, const Color(0xFFC9CCD4));
    _puck(c, o, r * .92, r * .56, .2, const Color(0xFFDADCE2));
    for (var i = 0; i < 3; i++) {
      final a = rot + i * 2 * math.pi / 3;
      final p = Path();
      for (final k in [-.3, -.2, .2, .3]) {
        final rr = (k.abs() > .25) ? r * .3 : r * .85;
        p.lineTo(o.dx + math.cos(a + k) * rr, o.dy + math.sin(a + k) * rr * .62);
      }
      p.close();
      c.drawPath(p, Paint()..color = const Color(0xFF202226));
    }
    _puck(c, o, r * .28, r * .17, .8, const Color(0xFF3A3C42));
  }

  void _deck(Canvas c) {
    _ground(c, 50, 82, 44, 6);
    _box(c, const Rect.fromLTWH(6, 30, 88, 46), 9, const Color(0xFF3A3A42), rad: 5);
    // ventana
    final win = RRect.fromRectAndRadius(const Rect.fromLTWH(13, 35, 74, 28), const Radius.circular(3));
    c.drawRRect(win, Paint()..color = const Color(0xFF0C0C0E));
    // cassette
    final cas = RRect.fromRectAndRadius(const Rect.fromLTWH(17, 37, 66, 24), const Radius.circular(2.5));
    c.drawRRect(cas, Paint()..shader = const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF5A5A64), Color(0xFF27272D)]).createShader(cas.outerRect));
    c.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(21, 39, 58, 11), const Radius.circular(1.5)), Paint()..color = const Color(0xFFF0E4C4));
    for (final y in [42.0, 44.5, 47.0]) {
      c.drawLine(Offset(25, y), Offset(60, y), Paint()..strokeWidth = .5..color = const Color(0x55704020));
    }
    for (final x in [36.0, 64.0]) {
      c.drawCircle(Offset(x, 55), 4.6, Paint()..color = const Color(0xFF1B1B1F));
      c.drawCircle(Offset(x, 55), 2.4, Paint()..color = const Color(0xFFE3E3E8));
      for (var i = 0; i < 6; i++) {
        final a = i * math.pi / 3;
        c.drawLine(Offset(x + math.cos(a) * 1, 55 + math.sin(a) * 1), Offset(x + math.cos(a) * 2.3, 55 + math.sin(a) * 2.3), Paint()..strokeWidth = .5..color = Colors.black87);
      }
    }
    c.drawRect(const Rect.fromLTWH(44, 56, 12, 4), Paint()..color = const Color(0xFF131316));
    c.drawRRect(win, Paint()..style = PaintingStyle.stroke..strokeWidth = .8..color = Colors.white30);
    c.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(13, 35, 74, 11), const Radius.circular(3)), Paint()..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x38FFFFFF), Color(0x00FFFFFF)]).createShader(const Rect.fromLTWH(13, 35, 74, 11)));
    // teclas frontales
    for (var i = 0; i < 6; i++) {
      final r = Rect.fromLTWH(12 + i * 12.5, 67, 10.5, 6);
      c.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(1.2)), Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [i == 2 ? _gold : const Color(0xFF8E919B), i == 2 ? const Color(0xFF8A6B12) : const Color(0xFF3F4048)]).createShader(r));
    }
    _ball(c, const Offset(80, 33.6), 1.4, const Color(0xFFE0453A));
    for (var i = 0; i < 5; i++) {
      c.drawLine(Offset(10, 34 + i * 1.2), Offset(15, 34 + i * 1.2), Paint()..strokeWidth = .4..color = Colors.black54);
    }
    _knob(c, const Offset(88, 33), 2.6);
  }

  void _dj(Canvas c) {
    _ground(c, 50, 82, 46, 6);
    _box(c, const Rect.fromLTWH(3, 30, 94, 46), 8, const Color(0xFF2B2B34), rad: 5);
    for (final x in [24.0, 76.0]) {
      _puck(c, Offset(x, 53), 21, 11.5, 3.5, const Color(0xFF9CA0AA));
      _puck(c, Offset(x, 52), 19, 10.2, 2, const Color(0xFF111113));
      _grooves(c, Offset(x, 52), 19, 10.2, [.9, .75, .6, .45]);
      c.drawOval(Rect.fromCenter(center: Offset(x, 52), width: 38, height: 20.4), Paint()..style = PaintingStyle.stroke..strokeWidth = 1..color = _gold);
      _puck(c, Offset(x, 51), 5.5, 2.9, .8, const Color(0xFFD6492F));
      _ball(c, Offset(x, 50.5), 1.2, _steel);
    }
    _box(c, const Rect.fromLTWH(41, 33, 18, 38), 3, const Color(0xFF444450), rad: 2.5);
    for (var i = 0; i < 3; i++) {
      final x = 45.0 + i * 5;
      c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x - .7, 38, 1.4, 16), const Radius.circular(.7)), Paint()..color = Colors.black87);
      c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x - 1.9, 42 + i * 3.0, 3.8, 3.4), const Radius.circular(.8)), Paint()..color = i == 1 ? _gold : _steel);
    }
    c.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(44, 61, 12, 2.2), const Radius.circular(1)), Paint()..color = Colors.black87);
    c.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(48, 59.8, 4, 4.6), const Radius.circular(.8)), Paint()..color = _steel);
    _knob(c, const Offset(45.5, 67), 2.2);
    _knob(c, const Offset(54.5, 67), 2.2);
    for (var i = 0; i < 24; i++) {
      for (final x in [24.0, 76.0]) {
        final a = i * 2 * math.pi / 24;
        c.drawCircle(Offset(x + math.cos(a) * 17.2, 52.4 + math.sin(a) * 9.3), .4, Paint()..color = _gold);
      }
    }
  }

  void _reel(Canvas c) {
    _ground(c, 50, 88, 40, 5);
    // cuerpo
    _box(c, const Rect.fromLTWH(12, 54, 76, 30), 7, const Color(0xFF202026), rad: 5);
    // carretes (de pie)
    final centers = [const Offset(33, 33), const Offset(67, 33)];
    for (final o in centers) {
      c.drawCircle(o.translate(2.2, 2.6), 24, Paint()..color = _d(_steel, .6));
      final rect = Rect.fromCircle(center: o, radius: 24);
      c.drawCircle(o, 24, Paint()..shader = RadialGradient(center: const Alignment(-.4, -.5), radius: 1.0, colors: [_l(_steel, .55), _steel, _d(_steel, .5)], stops: const [0, .5, 1]).createShader(rect));
      c.drawCircle(o, 22.6, Paint()..style = PaintingStyle.stroke..strokeWidth = .6..color = Colors.white54);
      for (var i = 0; i < 3; i++) {
        final a = -math.pi / 2 + i * 2 * math.pi / 3;
        final p = Path()
          ..moveTo(o.dx + math.cos(a - .5) * 8, o.dy + math.sin(a - .5) * 8)
          ..lineTo(o.dx + math.cos(a - .32) * 19.5, o.dy + math.sin(a - .32) * 19.5)
          ..lineTo(o.dx + math.cos(a + .32) * 19.5, o.dy + math.sin(a + .32) * 19.5)
          ..lineTo(o.dx + math.cos(a + .5) * 8, o.dy + math.sin(a + .5) * 8)
          ..close();
        c.drawPath(p, Paint()..color = const Color(0xFF1A1B1F));
        c.drawPath(p, Paint()..style = PaintingStyle.stroke..strokeWidth = .5..color = Colors.white24);
      }
      _ball(c, o, 7, const Color(0xFF45474E));
      c.drawCircle(o, 2.2, Paint()..color = const Color(0xFFDADCE2));
    }
    // cinta
    c.drawPath(Path()..moveTo(34, 56)..lineTo(42, 52)..lineTo(58, 52)..lineTo(66, 56), Paint()..style = PaintingStyle.stroke..strokeWidth = 1.2..color = const Color(0xFF5B3F28));
    // VU
    for (final x in [18.0, 38.0]) {
      final r = Rect.fromLTWH(x, 62, 16, 11);
      c.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(1.8)), Paint()..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFFFB45A), Color(0xFFE8731C)]).createShader(r));
      c.drawArc(Rect.fromLTWH(x + 2, 64, 12, 12), math.pi * 1.2, math.pi * .6, false, Paint()..style = PaintingStyle.stroke..strokeWidth = .4..color = Colors.black54);
      c.drawLine(Offset(x + 8, r.bottom - .8), Offset(x + 11.5, r.top + 2), Paint()..strokeWidth = .8..color = const Color(0xFF8A1A10));
      c.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(1.8)), Paint()..style = PaintingStyle.stroke..strokeWidth = .8..color = Colors.black87);
      _gloss(c, r, rad: 1.8);
    }
    _knob(c, const Offset(66, 67.5), 5.2);
    _knob(c, const Offset(78, 67.5), 3.8, ang: -1.2);
  }

  void _eq(Canvas c) {
    _ground(c, 50, 84, 44, 6);
    _box(c, const Rect.fromLTWH(6, 24, 88, 52), 9, const Color(0xFF2C2C34), rad: 5);
    // luces superiores (analizador)
    for (var i = 0; i < 7; i++) {
      final h = [3, 5, 4, 7, 5, 6, 3][i].toDouble();
      for (var k = 0; k < 7; k++) {
        final on = k < h;
        c.drawRect(Rect.fromLTWH(14 + i * 11.0, 28 + (6 - k) * 2.6, 7.6, 1.9), Paint()..color = on ? (k > 5 ? const Color(0xFFE0453A) : const Color(0xFF42C26B)) : const Color(0xFF1B1B20));
      }
    }
    // deslizadores
    const ys = [.55, .3, .7, .2, .5, .8, .4];
    for (var i = 0; i < 7; i++) {
      final x = 18.0 + i * 11;
      c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x - 1, 50, 2, 20), const Radius.circular(1)), Paint()..color = Colors.black);
      c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x - 1, 50, 2, 20), const Radius.circular(1)), Paint()..style = PaintingStyle.stroke..strokeWidth = .4..color = Colors.white24);
      final y = 50 + 20 * ys[i];
      final r = Rect.fromLTWH(x - 4.2, y - 2.6, 8.4, 5.2);
      c.drawRRect(RRect.fromRectAndRadius(r.translate(0, 1), const Radius.circular(1.4)), Paint()..color = Colors.black54);
      c.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(1.4)), Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [_l(_gold, .5), _gold, _d(_gold, .5)]).createShader(r));
      for (final dy in [-1.4, 0.0, 1.4]) {
        c.drawLine(Offset(x - 3.2, y + dy), Offset(x + 3.2, y + dy), Paint()..strokeWidth = .4..color = Colors.black54);
      }
      c.drawLine(Offset(x - 3.2, y - 2.3), Offset(x + 3.2, y - 2.3), Paint()..strokeWidth = .5..color = Colors.white60);
    }
  }

  void _gear(Canvas c) {
    _ground(c, 50, 88, 36, 5);
    const o = Offset(50, 48);
    Path gear(double dy) {
      final p = Path();
      var first = true;
      const teeth = 10;
      for (var i = 0; i < teeth; i++) {
        final a = i * 2 * math.pi / teeth;
        final w = math.pi / teeth;
        final pts = [
          [a - w * .78, 31.0],
          [a - w * .46, 40.0],
          [a + w * .46, 40.0],
          [a + w * .78, 31.0],
        ];
        for (final q in pts) {
          final x = o.dx + math.cos(q[0]) * q[1];
          final y = o.dy + dy + math.sin(q[0]) * q[1] * .86;
          if (first) {
            first = false;
            p.moveTo(x, y);
          } else {
            p.lineTo(x, y);
          }
        }
      }
      p.close();
      return p;
    }

    // extrusión
    for (var d = 9.0; d > 0; d -= 1.0) {
      c.drawPath(gear(d), Paint()..color = Color.lerp(const Color(0xFF3B3D45), const Color(0xFF8C8F99), 1 - d / 9)!);
    }
    final top = gear(0);
    final rect = Rect.fromCircle(center: o, radius: 40);
    c.drawPath(top, Paint()..shader = const SweepGradient(colors: [Color(0xFFF2F3F7), Color(0xFF858893), Color(0xFFDADCE3), Color(0xFF6F727D), Color(0xFFF2F3F7)]).createShader(rect));
    c.drawPath(top, Paint()..style = PaintingStyle.stroke..strokeWidth = .9..color = Colors.white60);
    // anillo y agujero
    c.drawOval(Rect.fromCenter(center: o, width: 44, height: 38), Paint()..style = PaintingStyle.stroke..strokeWidth = 1..color = const Color(0x55000000));
    c.drawOval(Rect.fromCenter(center: o.translate(0, 1.2), width: 27, height: 23.5), Paint()..color = Colors.black);
    c.drawOval(Rect.fromCenter(center: o, width: 27, height: 23.5), Paint()..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF0C0C0E), Color(0xFF3C3E46)]).createShader(Rect.fromCenter(center: o, width: 27, height: 23.5)));
    c.drawOval(Rect.fromCenter(center: o, width: 27, height: 23.5), Paint()..style = PaintingStyle.stroke..strokeWidth = 1.2..color = _gold);
    // brillo
    c.drawArc(Rect.fromCenter(center: o, width: 56, height: 48), math.pi * 1.05, .7, false, Paint()..style = PaintingStyle.stroke..strokeWidth = 1.6..strokeCap = StrokeCap.round..color = Colors.white54);
  }

  void _album(Canvas c, Rect r, Color a, Color b, double depth) {
    c.drawRect(r.translate(depth, -depth), Paint()..color = const Color(0xFFEFE8D6));
    c.drawRect(r.translate(depth * .5, -depth * .5), Paint()..color = const Color(0xFFD8D0BC));
    final rr = RRect.fromRectAndRadius(r, const Radius.circular(1.6));
    c.drawRRect(rr, Paint()..shader = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [a, b]).createShader(r));
    c.drawRRect(rr, Paint()..style = PaintingStyle.stroke..strokeWidth = .7..color = Colors.white38);
  }

  void _magnifier(Canvas c, Offset lens, double r) {
    final h = Offset(lens.dx + r * .72, lens.dy + r * .72);
    final e = Offset(lens.dx + r * 1.75, lens.dy + r * 1.75);
    c.drawLine(h.translate(1.5, 2), e.translate(1.5, 2), Paint()..strokeCap = StrokeCap.round..strokeWidth = 7..color = Colors.black45);
    c.drawLine(h, e, Paint()..strokeCap = StrokeCap.round..strokeWidth = 6.4..shader = const LinearGradient(colors: [Color(0xFF4A3322), Color(0xFF1E1410)]).createShader(Rect.fromPoints(h, e)));
    final rect = Rect.fromCircle(center: lens, radius: r);
    c.drawCircle(lens, r, Paint()..shader = const RadialGradient(center: Alignment(-.4, -.4), colors: [Color(0x66DDF1FF), Color(0x2288BBE0)]).createShader(rect));
    c.drawCircle(lens, r, Paint()..style = PaintingStyle.stroke..strokeWidth = 4.2..shader = const SweepGradient(colors: [Color(0xFFF4F5F8), Color(0xFF7C7F8A), Color(0xFFDCDEE4), Color(0xFF6A6D78), Color(0xFFF4F5F8)]).createShader(rect));
    c.drawArc(Rect.fromCircle(center: lens, radius: r * .66), math.pi * 1.05, 1.0, false, Paint()..style = PaintingStyle.stroke..strokeWidth = 1.8..strokeCap = StrokeCap.round..color = Colors.white70);
  }

  void _covers(Canvas c) {
    _ground(c, 46, 88, 36, 4.5);
    _album(c, const Rect.fromLTWH(26, 18, 46, 46), const Color(0xFF7A3B8C), const Color(0xFF2E1740), 3);
    _album(c, const Rect.fromLTWH(14, 26, 46, 46), const Color(0xFFD36B3A), const Color(0xFF5E2312), 3);
    _album(c, const Rect.fromLTWH(8, 34, 46, 46), const Color(0xFF3B78B5), const Color(0xFF16345A), 3);
    // dibujo de la portada del frente
    c.drawCircle(const Offset(22, 48), 5, Paint()..color = const Color(0xFFF3D36B));
    c.drawPath(Path()..moveTo(8, 80)..lineTo(26, 58)..lineTo(38, 70)..lineTo(46, 61)..lineTo(54, 72)..lineTo(54, 80)..close(), Paint()..color = const Color(0xFF1B3A63));
    _gloss(c, const Rect.fromLTWH(8, 34, 46, 46), rad: 1.6);
    _magnifier(c, const Offset(62, 62), 15);
  }

  void _search(Canvas c) {
    _ground(c, 46, 88, 36, 4.5);
    // disco de vinilo
    const o = Offset(42, 44);
    _puck(c, o, 30, 30, 0, const Color(0xFF17171A));
    _grooves(c, o, 30, 30, [.92, .8, .68, .56]);
    c.drawCircle(o, 10, Paint()..color = const Color(0xFFD6492F));
    c.drawCircle(o, 10, Paint()..style = PaintingStyle.stroke..strokeWidth = .6..color = Colors.white38);
    c.drawCircle(o, 1.8, Paint()..color = Colors.black);
    // nota musical
    final note = Paint()..color = Colors.white;
    c.drawOval(Rect.fromCenter(center: const Offset(40, 52), width: 7, height: 5), note);
    c.drawRect(const Rect.fromLTWH(43, 34, 1.4, 17.5), note);
    c.drawPath(Path()..moveTo(44.4, 34)..quadraticBezierTo(50, 38, 49, 45)..lineTo(47.6, 44)..quadraticBezierTo(48.6, 39.5, 44.4, 37.5)..close(), note);
    _magnifier(c, const Offset(66, 64), 16);
  }

  @override
  bool shouldRepaint(covariant _IconPainter old) => old.kind != kind;
}
