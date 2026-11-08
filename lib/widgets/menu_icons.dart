import 'dart:math' as math;

import 'package:flutter/material.dart';

enum MenuIconKind { turntable, deck, dj, reel, equalizer, gear, covers, search }

/// Tarjeta del carrusel principal con un icono dibujado en relieve (pseudo 3D).
class MenuIconCard extends StatelessWidget {
  const MenuIconCard({super.key, required this.kind, required this.label, this.sub});

  final MenuIconKind kind;
  final String label;
  final String? sub;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF26262E), Color(0xFF121216)],
        ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white24),
      ),
      child: Column(
        children: [
          Expanded(child: CustomPaint(painter: _IconPainter(kind), size: Size.infinite)),
          const SizedBox(height: 8),
          Text(label,
              maxLines: 2,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
        ],
      ),
    );
  }
}

class _IconPainter extends CustomPainter {
  _IconPainter(this.kind);
  final MenuIconKind kind;

  static const _gold = Color(0xFFE8C14A);

  @override
  void paint(Canvas c, Size s) {
    final side = math.min(s.width, s.height);
    c.translate((s.width - side) / 2, (s.height - side) / 2);
    c.scale(side / 100);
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

  // ---- utilidades ----
  void _shadow(Canvas c, Path p, {double dy = 3, double blur = 4}) {
    c.drawPath(p.shift(Offset(0, dy)), Paint()..color = Colors.black54..maskFilter = MaskFilter.blur(BlurStyle.normal, blur));
  }

  void _plate(Canvas c, Rect r, Color base, {double rad = 6}) {
    final rr = RRect.fromRectAndRadius(r, Radius.circular(rad));
    _shadow(c, Path()..addRRect(rr));
    c.drawRRect(
      rr,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color.lerp(base, Colors.white, 0.28)!, base, Color.lerp(base, Colors.black, 0.45)!],
        ).createShader(r),
    );
    c.drawRRect(rr.deflate(0.6), Paint()..style = PaintingStyle.stroke..strokeWidth = 1..color = Colors.white24);
  }

  void _ball(Canvas c, Offset o, double r, Color base) {
    _shadow(c, Path()..addOval(Rect.fromCircle(center: o, radius: r)), dy: 2, blur: 3);
    c.drawCircle(
      o,
      r,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.4, -0.5),
          radius: 1.0,
          colors: [Color.lerp(base, Colors.white, 0.6)!, base, Color.lerp(base, Colors.black, 0.6)!],
        ).createShader(Rect.fromCircle(center: o, radius: r)),
    );
  }

  void _gloss(Canvas c, Rect r) {
    c.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(r.left + 2, r.top + 2, r.width - 4, r.height * 0.4), const Radius.circular(5)),
      Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.white24, Color(0x00FFFFFF)]).createShader(r),
    );
  }

  // ---- iconos ----
  void _turntable(Canvas c) {
    _plate(c, const Rect.fromLTWH(8, 14, 84, 72), const Color(0xFF6B4A2B));
    _ball(c, const Offset(44, 50), 28, const Color(0xFF151515));
    for (final r in [24.0, 19.0, 14.0]) {
      c.drawCircle(const Offset(44, 50), r, Paint()..style = PaintingStyle.stroke..strokeWidth = 0.6..color = Colors.white12);
    }
    _ball(c, const Offset(44, 50), 9, const Color(0xFFD8553A));
    c.drawCircle(const Offset(44, 50), 1.6, Paint()..color = Colors.black);
    _ball(c, const Offset(82, 26), 5, const Color(0xFFBBBBBB));
    c.drawLine(const Offset(82, 26), const Offset(60, 62), Paint()..strokeWidth = 3..strokeCap = StrokeCap.round..color = const Color(0xFFCFCFCF));
    c.drawLine(const Offset(60, 62), const Offset(56, 69), Paint()..strokeWidth = 4..strokeCap = StrokeCap.round..color = Colors.black87);
  }

  void _cassette(Canvas c, Rect r) {
    _plate(c, r, const Color(0xFF3B3B44), rad: 5);
    final lab = Rect.fromLTWH(r.left + r.width * .1, r.top + r.height * .12, r.width * .8, r.height * .42);
    c.drawRRect(RRect.fromRectAndRadius(lab, const Radius.circular(3)), Paint()..color = const Color(0xFFF1E6C8));
    final cy = r.top + r.height * .62;
    for (final fx in [.3, .7]) {
      final o = Offset(r.left + r.width * fx, r.top + r.height * .33);
      _ball(c, o, r.height * .15, const Color(0xFF222222));
      c.drawCircle(o, r.height * .06, Paint()..color = Colors.white70);
    }
    c.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(r.left + r.width * .26, cy, r.width * .48, r.height * .27), const Radius.circular(4)),
      Paint()..color = Colors.black87,
    );
    _gloss(c, r);
  }

  void _deck(Canvas c) {
    _cassette(c, const Rect.fromLTWH(10, 24, 80, 52));
  }

  void _dj(Canvas c) {
    _plate(c, const Rect.fromLTWH(4, 22, 92, 58), const Color(0xFF2B2B33));
    for (final x in [24.0, 76.0]) {
      _ball(c, Offset(x, 51), 20, const Color(0xFF101010));
      c.drawCircle(Offset(x, 51), 20, Paint()..style = PaintingStyle.stroke..strokeWidth = 1..color = _gold);
      _ball(c, Offset(x, 51), 5, const Color(0xFFBBBBBB));
    }
    _plate(c, const Rect.fromLTWH(41, 30, 18, 42), const Color(0xFF3F3F4A), rad: 3);
    for (final y in [38.0, 50.0, 62.0]) {
      c.drawLine(Offset(46, y), Offset(54, y), Paint()..strokeWidth = 2.5..strokeCap = StrokeCap.round..color = _gold);
    }
  }

  void _reel(Canvas c) {
    _plate(c, const Rect.fromLTWH(16, 46, 68, 42), const Color(0xFF26262B), rad: 6);
    for (final x in [32.0, 68.0]) {
      final o = Offset(x, 30);
      _ball(c, o, 21, const Color(0xFFB4B4BA));
      for (var i = 0; i < 3; i++) {
        final a = i * 2 * math.pi / 3 - math.pi / 2;
        final p = Path()
          ..moveTo(o.dx + math.cos(a - .35) * 6, o.dy + math.sin(a - .35) * 6)
          ..lineTo(o.dx + math.cos(a - .25) * 17, o.dy + math.sin(a - .25) * 17)
          ..lineTo(o.dx + math.cos(a + .25) * 17, o.dy + math.sin(a + .25) * 17)
          ..lineTo(o.dx + math.cos(a + .35) * 6, o.dy + math.sin(a + .35) * 6)
          ..close();
        c.drawPath(p, Paint()..color = const Color(0xFF1C1C20));
      }
      _ball(c, o, 5, const Color(0xFF3A3A40));
    }
    for (final x in [24.0, 46.0]) {
      final r = Rect.fromLTWH(x, 60, 18, 12);
      c.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(2)), Paint()..color = const Color(0xFFF08A2E));
      c.drawLine(Offset(x + 4, r.bottom - 1), Offset(x + 12, r.top + 2), Paint()..strokeWidth = 1..color = Colors.black87);
    }
    _ball(c, const Offset(68, 66), 5, const Color(0xFF9A9AA2));
    _ball(c, const Offset(78, 66), 3.4, const Color(0xFF9A9AA2));
  }

  void _eq(Canvas c) {
    _plate(c, const Rect.fromLTWH(8, 14, 84, 72), const Color(0xFF2A2A31));
    const ys = [0.35, 0.65, 0.25, 0.75, 0.5];
    for (var i = 0; i < 5; i++) {
      final x = 20.0 + i * 15;
      c.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(x - 1.6, 24, 3.2, 52), const Radius.circular(2)),
        Paint()..color = Colors.black87,
      );
      final y = 24 + 52 * ys[i];
      _plate(c, Rect.fromLTWH(x - 5.5, y - 4, 11, 8), _gold, rad: 2);
    }
  }

  void _gear(Canvas c) {
    const o = Offset(50, 50);
    final p = Path();
    const teeth = 8;
    for (var i = 0; i < teeth * 2; i++) {
      final a0 = (i - 0.5) * math.pi / teeth;
      final a1 = (i + 0.5) * math.pi / teeth;
      final r = i.isEven ? 40.0 : 30.0;
      final r2 = i.isEven ? 38.0 : 31.0;
      p
        ..lineTo(o.dx + math.cos(a0 + .06) * r, o.dy + math.sin(a0 + .06) * r)
        ..lineTo(o.dx + math.cos(a1 - .06) * r2, o.dy + math.sin(a1 - .06) * r2);
    }
    p.close();
    _shadow(c, p, dy: 4, blur: 5);
    final rect = Rect.fromCircle(center: o, radius: 40);
    c.drawPath(
      p,
      Paint()..shader = SweepGradient(colors: const [Color(0xFFE9E9EE), Color(0xFF7E7E88), Color(0xFFD5D5DB), Color(0xFF6A6A73), Color(0xFFE9E9EE)]).createShader(rect),
    );
    c.drawPath(p, Paint()..style = PaintingStyle.stroke..strokeWidth = 1..color = Colors.white30);
    _ball(c, o, 14, const Color(0xFF2A2A31));
    c.drawCircle(o, 14, Paint()..style = PaintingStyle.stroke..strokeWidth = 1.5..color = _gold);
  }

  void _covers(Canvas c) {
    _plate(c, const Rect.fromLTWH(10, 12, 66, 66), const Color(0xFF3B5D8A), rad: 4);
    c.drawCircle(const Offset(32, 36), 9, Paint()..color = const Color(0xFFF3D36B));
    final hill = Path()
      ..moveTo(10, 78)
      ..lineTo(34, 50)
      ..lineTo(50, 66)
      ..lineTo(62, 54)
      ..lineTo(76, 70)
      ..lineTo(76, 78)
      ..close();
    c.drawPath(hill, Paint()..color = const Color(0xFF2C4468));
    _gloss(c, const Rect.fromLTWH(10, 12, 66, 66));
    const lens = Offset(64, 62);
    c.drawLine(const Offset(72, 70), const Offset(90, 88), Paint()..strokeWidth = 7..strokeCap = StrokeCap.round..color = const Color(0xFF111111));
    c.drawCircle(lens, 17, Paint()..color = const Color(0x55BFE6FF));
    c.drawCircle(lens, 17, Paint()..style = PaintingStyle.stroke..strokeWidth = 5..shader = const SweepGradient(colors: [Color(0xFFF0F0F5), Color(0xFF80808A), Color(0xFFF0F0F5)]).createShader(Rect.fromCircle(center: lens, radius: 17)));
    c.drawArc(Rect.fromCircle(center: lens, radius: 11), math.pi * 1.1, 1.0, false, Paint()..style = PaintingStyle.stroke..strokeWidth = 2..strokeCap = StrokeCap.round..color = Colors.white70);
  }

  void _search(Canvas c) {
    _plate(c, const Rect.fromLTWH(10, 10, 56, 70), const Color(0xFFE8E0CC), rad: 4);
    for (var i = 0; i < 5; i++) {
      c.drawLine(Offset(18, 24.0 + i * 10), Offset(i.isEven ? 58 : 48, 24.0 + i * 10),
          Paint()..strokeWidth = 3..strokeCap = StrokeCap.round..color = const Color(0xFF5A5446));
    }
    _ball(c, const Offset(24, 18), 4, const Color(0xFFD8553A));
    const lens = Offset(62, 60);
    c.drawLine(const Offset(70, 68), const Offset(90, 88), Paint()..strokeWidth = 8..strokeCap = StrokeCap.round..color = const Color(0xFF111111));
    c.drawCircle(lens, 20, Paint()..color = const Color(0x66BFE6FF));
    c.drawCircle(lens, 20, Paint()..style = PaintingStyle.stroke..strokeWidth = 5.5..shader = const SweepGradient(colors: [Color(0xFFF0F0F5), Color(0xFF80808A), Color(0xFFF0F0F5)]).createShader(Rect.fromCircle(center: lens, radius: 20)));
    c.drawArc(Rect.fromCircle(center: lens, radius: 13), math.pi * 1.1, 1.0, false, Paint()..style = PaintingStyle.stroke..strokeWidth = 2..strokeCap = StrokeCap.round..color = Colors.white70);
  }

  @override
  bool shouldRepaint(covariant _IconPainter old) => old.kind != kind;
}
