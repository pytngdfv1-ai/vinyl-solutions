import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'mini3d.dart';

/// Piezas para escenas 3D con objetos horizontales (eje vertical = y, hacia abajo).

/// Cilindro vertical: [c] es su centro, [h] la altura. [spin] gira la tapa y su textura.
List<Face3> cyl(V3 c, double r, double h,
    {Color side = const Color(0xFF9A9AA2), Color top = const Color(0xFF6E6E76), ui.Image? image, double spin = 0, int n = 36}) {
  final out = <Face3>[];
  final yt = c.y - h / 2, yb = c.y + h / 2;
  final tp = <V3>[];
  final uv = <Offset>[];
  final fw = image?.width.toDouble() ?? 1, fh = image?.height.toDouble() ?? 1;
  for (var i = 0; i < n; i++) {
    final a = i * 2 * math.pi / n;
    tp.add(V3(c.x + math.cos(a + spin) * r, yt, c.z + math.sin(a + spin) * r));
    uv.add(Offset(fw / 2 + math.cos(a) * fw / 2, fh / 2 + math.sin(a) * fh / 2));
  }
  out.add(Face3(tp, const V3(0, -1, 0), image: image, uv: image == null ? null : uv, color: top));
  for (var i = 0; i < n; i++) {
    final j = (i + 1) % n;
    final a0 = i * 2 * math.pi / n + spin, a1 = j * 2 * math.pi / n + spin;
    final m = (a0 + a1) / 2;
    out.add(Face3([
      V3(c.x + math.cos(a0) * r, yt, c.z + math.sin(a0) * r),
      V3(c.x + math.cos(a1) * r, yt, c.z + math.sin(a1) * r),
      V3(c.x + math.cos(a1) * r, yb, c.z + math.sin(a1) * r),
      V3(c.x + math.cos(a0) * r, yb, c.z + math.sin(a0) * r),
    ], V3(math.cos(m), 0, math.sin(m)), color: side));
  }
  return out;
}

/// Gira [faces] alrededor de la vertical que pasa por [pivot].
List<Face3> rotateY(List<Face3> faces, V3 pivot, double a) {
  final c = math.cos(a), s = math.sin(a);
  V3 rp(V3 p) {
    final dx = p.x - pivot.x, dz = p.z - pivot.z;
    return V3(pivot.x + dx * c + dz * s, p.y, pivot.z - dx * s + dz * c);
  }

  V3 rn(V3 n) => V3(n.x * c + n.z * s, n.y, -n.x * s + n.z * c);
  return [
    for (final f in faces) Face3([for (final p in f.pts) rp(p)], rn(f.normal), image: f.image, uv: f.uv, color: f.color),
  ];
}

/// Cara horizontal (mirando hacia arriba) con textura; el borde cercano a la cámara es el inferior de la imagen.
Face3 topFace(V3 c, double w, double d, ui.Image? im, Color color) {
  final x = w / 2, z = d / 2;
  final iw = im?.width.toDouble() ?? 1, ih = im?.height.toDouble() ?? 1;
  return Face3(
    [V3(c.x - x, c.y, c.z - z), V3(c.x + x, c.y, c.z - z), V3(c.x + x, c.y, c.z + z), V3(c.x - x, c.y, c.z + z)],
    const V3(0, -1, 0),
    image: im,
    uv: im == null ? null : [Offset(0, ih), Offset(iw, ih), Offset(iw, 0), const Offset(0, 0)],
    color: color,
  );
}

/// Carrete de cassette: aro claro con 6 radios (se genera una vez).
Future<ui.Image> reelImage() async {
  const s = 128.0;
  final rec = ui.PictureRecorder();
  final c = Canvas(rec);
  const o = Offset(s / 2, s / 2);
  c.drawCircle(o, s / 2, Paint()..color = const Color(0xFF1A1A1E));
  c.drawCircle(o, s * .42, Paint()..color = const Color(0xFFE9E4D4));
  c.drawCircle(o, s * .26, Paint()..color = const Color(0xFF1A1A1E));
  for (var i = 0; i < 6; i++) {
    final a = i * math.pi / 3;
    c.drawLine(o + Offset(math.cos(a), math.sin(a)) * s * .1, o + Offset(math.cos(a), math.sin(a)) * s * .26,
        Paint()..color = const Color(0xFFE9E4D4)..strokeWidth = 7);
  }
  return rec.endRecording().toImage(s.round(), s.round());
}
