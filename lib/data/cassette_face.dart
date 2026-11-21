import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../models/vinyl.dart';

/// Cara de un cassette dibujado de verdad: carcasa, etiqueta de papel pegada, ventana con
/// carretes y cinta, base con ranuras y tornillos. [side] = 'A' o 'B'.
class CassetteFace {
  static Future<ui.Image> build(Vinyl v, {String side = 'A', int w = 900}) async {
    final h = (w * .63).round();
    final rec = ui.PictureRecorder();
    final c = Canvas(rec);
    final W = w.toDouble(), H = h.toDouble();

    // Carcasa
    final shell = RRect.fromRectAndRadius(Rect.fromLTWH(0, 0, W, H), Radius.circular(H * .05));
    c.drawRRect(
        shell,
        Paint()
          ..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF3A3A40), Color(0xFF1C1C20)])
              .createShader(Rect.fromLTWH(0, 0, W, H)));
    c.drawRRect(shell, Paint()..style = PaintingStyle.stroke..strokeWidth = H * .012..color = const Color(0xFF55555C));

    // Etiqueta de papel
    final hue = HSLColor.fromAHSL(1, v.hue % 360, .5, .5).toColor();
    final lab = Rect.fromLTWH(W * .07, H * .07, W * .86, H * .55);
    final lr = RRect.fromRectAndRadius(lab, Radius.circular(H * .02));
    c.drawRRect(lr, Paint()..color = const Color(0xFFF1EAD6));
    c.save();
    c.clipRRect(lr);
    c.drawRect(Rect.fromLTWH(lab.left, lab.top, lab.width, lab.height * .24), Paint()..color = hue);
    c.restore();
    _text(c, side, Offset(lab.left + W * .02, lab.top + H * .005), W * .1, H * .12, w: FontWeight.w900, color: const Color(0xFFFFFFFF));
    final title = v.single && v.tracks.isNotEmpty ? v.tracks.first : v.title;
    _text(c, v.artist, Offset(lab.left + W * .03, lab.top + lab.height * .27), lab.width - W * .06, H * .075,
        w: FontWeight.w800, color: const Color(0xFF1F2A44));
    _text(c, title, Offset(lab.left + W * .03, lab.top + lab.height * .27 + H * .085), lab.width - W * .06, H * .062,
        color: const Color(0xFF1F2A44));
    final ruled = Paint()..color = const Color(0x553B6EA8)..strokeWidth = H * .004;
    for (final f in [.27 + .17, .27 + .30]) {
      final y = lab.top + lab.height * f + H * .02;
      if (y < lab.bottom - H * .02) c.drawLine(Offset(lab.left + W * .03, y), Offset(lab.right - W * .03, y), ruled);
    }

    // Ventana con carretes y cinta
    final win = RRect.fromRectAndRadius(Rect.fromLTWH(W * .22, H * .30, W * .56, H * .27), Radius.circular(H * .045));
    c.drawRRect(win, Paint()..color = const Color(0xFF0B0B0D));
    c.drawRRect(win, Paint()..style = PaintingStyle.stroke..strokeWidth = H * .01..color = const Color(0xFF6A6A72));
    final cy = H * .435;
    final lx = W * .36, rx = W * .64;
    final tape = Paint()..color = const Color(0xFF3B2A20);
    c.drawCircle(Offset(lx, cy), H * .1, tape);
    c.drawCircle(Offset(rx, cy), H * .075, tape);
    c.drawLine(Offset(lx, cy + H * .1), Offset(rx, cy + H * .075), Paint()..color = const Color(0xFF3B2A20)..strokeWidth = H * .012);
    for (final x in [lx, rx]) {
      c.drawCircle(Offset(x, cy), H * .052, Paint()..color = const Color(0xFFE9E9EC));
      c.drawCircle(Offset(x, cy), H * .034, Paint()..color = const Color(0xFF0B0B0D));
      for (var i = 0; i < 6; i++) {
        final a = i * math.pi / 3;
        c.drawLine(Offset(x + math.cos(a) * H * .034, cy + math.sin(a) * H * .034),
            Offset(x + math.cos(a) * H * .05, cy + math.sin(a) * H * .05), Paint()..color = const Color(0xFFE9E9EC)..strokeWidth = H * .012);
      }
    }

    // Base trapezoidal con ranuras
    final base = Path()
      ..moveTo(W * .2, H * .68)
      ..lineTo(W * .8, H * .68)
      ..lineTo(W * .9, H * .97)
      ..lineTo(W * .1, H * .97)
      ..close();
    c.drawPath(base, Paint()..color = const Color(0xFF2A2A30));
    c.drawPath(base, Paint()..style = PaintingStyle.stroke..strokeWidth = H * .008..color = const Color(0xFF55555C));
    for (final x in [.3, .7]) {
      c.drawCircle(Offset(W * x, H * .83), H * .035, Paint()..color = const Color(0xFF0B0B0D));
    }
    for (final x in [.42, .58]) {
      c.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(W * x, H * .9), width: W * .035, height: H * .05), Radius.circular(2)),
          Paint()..color = const Color(0xFF0B0B0D));
    }
    // Tornillos
    for (final p in [const Offset(.035, .06), const Offset(.965, .06), const Offset(.035, .94), const Offset(.965, .94)]) {
      c.drawCircle(Offset(W * p.dx, H * p.dy), H * .022, Paint()..color = const Color(0xFF8C9094));
      c.drawLine(Offset(W * p.dx - H * .014, H * p.dy), Offset(W * p.dx + H * .014, H * p.dy), Paint()..color = const Color(0xFF2A2A31)..strokeWidth = H * .006);
    }
    // Reflejo suave del plástico
    c.drawRRect(
        shell,
        Paint()
          ..shader = const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0x22FFFFFF), Color(0x00FFFFFF), Color(0x11FFFFFF)], stops: [0, .5, 1])
              .createShader(Rect.fromLTWH(0, 0, W, H)));
    return rec.endRecording().toImage(w, h);
  }

  static void _text(Canvas c, String s, Offset at, double maxW, double size,
      {FontWeight w = FontWeight.w500, Color color = const Color(0xFF000000)}) {
    final tp = TextPainter(
      text: TextSpan(text: s, style: TextStyle(fontSize: size, fontWeight: w, color: color)),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: maxW);
    tp.paint(c, at);
  }
}
