import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/cajon.dart';
import '../data/play_mode.dart';
import '../data/vinyl_store.dart';
import '../models/vinyl.dart';
import '../widgets/cover_art.dart';
import 'library_actions.dart';

/// Galería de cajas de CD como en una bandeja de tienda: las cajas están paradas en fila hacia el fondo, vistas desde
/// arriba. La del frente muestra su portada; detrás solo asoma el borde superior de las siguientes, cada vez más
/// pequeño y lejano. Al deslizar el dedo, la caja del frente se vuelca hacia ti y deja ver la siguiente.
class CdGalleryScreen extends StatefulWidget {
  const CdGalleryScreen({super.key, required this.store, required this.cajon, required this.title});
  final VinylStore store;
  final Cajon cajon;
  final String title;

  @override
  State<CdGalleryScreen> createState() => _CdGalleryScreenState();
}

class _CdGalleryScreenState extends State<CdGalleryScreen> with SingleTickerProviderStateMixin {
  late Cajon _cajon = widget.cajon;
  late final AnimationController _ac = AnimationController(vsync: this, duration: const Duration(milliseconds: 380));
  double _pos = 0; // índice (fraccionario) de la caja del frente
  double _from = 0, _to = 0;
  int _lastTick = 0;

  @override
  void initState() {
    super.initState();
    _ac.addListener(() {
      final t = Curves.easeOutCubic.transform(_ac.value);
      setState(() => _pos = _from + (_to - _from) * t);
    });
  }

  @override
  void dispose() {
    _ac.dispose();
    super.dispose();
  }

  List<Vinyl> _items() => widget.store.items.where(_cajon.matches).where((v) => !v.isDivider).toList()
    ..sort((a, b) {
      final c = a.artist.toLowerCase().compareTo(b.artist.toLowerCase());
      return c != 0 ? c : a.title.toLowerCase().compareTo(b.title.toLowerCase());
    });

  void _goTo(double target, int n) {
    _from = _pos;
    _to = target.clamp(0, math.max(0, n - 1)).toDouble();
    _ac
      ..stop()
      ..value = 0
      ..forward();
  }

  void _drag(DragUpdateDetails d, int n) {
    _ac.stop();
    setState(() => _pos = (_pos - d.delta.dy / 170).clamp(0, math.max(0, n - 1)).toDouble());
    final t = _pos.floor();
    if (t != _lastTick) {
      _lastTick = t;
      HapticFeedback.selectionClick();
    }
  }

  void _end(DragEndDetails d, int n) {
    final v = -(d.primaryVelocity ?? 0) / 1100; // cajas extra por la velocidad del gesto
    _goTo((_pos + v).roundToDouble(), n);
  }

  void _open(Vinyl v) {
    ViewMode.current = PlayMode.cd;
    openStage(context, widget.store, v).then((_) => ViewMode.current = PlayMode.cd);
  }

  @override
  Widget build(BuildContext context) {
    final cajones = [
      for (final c in Cajon.all)
        if (widget.store.items.any(c.matches)) c,
    ];
    return Scaffold(
      backgroundColor: const Color(0xFF0B0C0D),
      appBar: AppBar(title: const Text('Bibliotecas · CDs')),
      body: AnimatedBuilder(
        animation: widget.store,
        builder: (context, _) {
          final list = _items();
          return Container(
            decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF15171A), Color(0xFF0B0C0D)])),
            child: Column(children: [
              SizedBox(
                height: 48,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  children: [
                    for (final c in cajones)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(c.name),
                          selected: c.key == _cajon.key,
                          onSelected: (_) => setState(() {
                            _cajon = c;
                            _pos = 0;
                            _to = 0;
                          }),
                        ),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: list.isEmpty
                    ? const Center(child: Text('Sin discos aquí', style: TextStyle(color: Colors.white70)))
                    : _Crate(list: list, pos: _pos.clamp(0, list.length - 1).toDouble(), onDrag: (d) => _drag(d, list.length), onEnd: (d) => _end(d, list.length), onOpen: _open),
              ),
            ]),
          );
        },
      ),
    );
  }
}

class _Crate extends StatelessWidget {
  const _Crate({required this.list, required this.pos, required this.onDrag, required this.onEnd, required this.onOpen});
  final List<Vinyl> list;
  final double pos;
  final void Function(DragUpdateDetails) onDrag;
  final void Function(DragEndDetails) onEnd;
  final void Function(Vinyl) onOpen;

  static const _visibles = 8;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final w = math.min(c.maxWidth - 72, (c.maxHeight - 150) * .92).clamp(180.0, 330.0);
      final frontTop = c.maxHeight - w - 110; // espacio abajo para el texto
      final cx = c.maxWidth / 2;
      final f = pos.floor();
      final frac = pos - f;
      final cards = <Widget>[];
      // De atrás hacia adelante: así las cercanas tapan a las lejanas.
      for (var i = math.min(list.length - 1, f + _visibles); i >= math.max(0, f - 1); i--) {
        final d = i - pos; // >0 detrás, <0 ya volcada
        cards.add(_caso(list[i], d, w, frontTop, cx));
      }
      final cur = list[(pos.round()).clamp(0, list.length - 1)];
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onVerticalDragUpdate: onDrag,
        onVerticalDragEnd: onEnd,
        onTap: () => onOpen(cur),
        child: Stack(clipBehavior: Clip.hardEdge, children: [
          ...cards,
          Positioned(
            left: 16,
            right: 16,
            bottom: 14,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(cur.title, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17, color: Color(0xFFEFE6D0))),
              const SizedBox(height: 2),
              Text('${cur.artist}${cur.yearLabel.isEmpty ? '' : ' · ${cur.yearLabel}'}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, color: Color(0xFFBDB39A))),
              const SizedBox(height: 4),
              Text('${pos.round() + 1} / ${list.length} · desliza para pasar · toca para reproducir', style: const TextStyle(fontSize: 11, color: Color(0xFF8E8672))),
            ]),
          ),
          if (frac < 0) const SizedBox.shrink(),
        ]),
      );
    });
  }

  Widget _caso(Vinyl v, double d, double w, double frontTop, double cx) {
    if (d < 0) {
      // Caja volcada hacia el espectador: se inclina sobre su base, baja, crece y se desvanece.
      final t = (-d).clamp(0.0, 1.0);
      return Positioned(
        left: cx - w / 2,
        top: frontTop + t * w * .55,
        width: w,
        height: w,
        child: Opacity(
          opacity: (1 - t * 1.15).clamp(0.0, 1.0),
          child: Transform(
            alignment: Alignment.bottomCenter,
            transform: Matrix4.identity()..setEntry(3, 2, .0016)..rotateX(t * 1.25)..scale(1 + t * .12),
            child: _Case(v: v, w: w),
          ),
        ),
      );
    }
    // Detrás: más lejos = más arriba y más pequeña; de las lejanas solo asoma el borde superior.
    final s = math.pow(.935, d).toDouble();
    final top = frontTop - 30 * d * (1 - .045 * d);
    final cw = w * s;
    return Positioned(
      left: cx - cw / 2,
      top: top,
      width: cw,
      height: cw,
      child: Opacity(
        opacity: (1 - (d - 5).clamp(0.0, 3.0) * .28).clamp(0.2, 1.0),
        child: Transform(
          alignment: Alignment.bottomCenter,
          transform: Matrix4.identity()..setEntry(3, 2, .0010)..rotateX(-.18),
          child: d < .02 ? _Case(v: v, w: cw) : _Case(v: v, w: cw, dim: (d / 9).clamp(0.0, .6)),
        ),
      ),
    );
  }
}

/// Caja de CD de frente: borde negro arriba, tapa transparente con brillo y la portada.
class _Case extends StatelessWidget {
  const _Case({required this.v, required this.w, this.dim = 0});
  final Vinyl v;
  final double w;
  final double dim;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: Container(
        width: w,
        height: w,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(4),
          color: const Color(0xFF101112),
          border: Border.all(color: const Color(0x55FFFFFF)),
          boxShadow: const [BoxShadow(color: Color(0x99000000), blurRadius: 10, offset: Offset(0, 4))],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: Stack(fit: StackFit.expand, children: [
            Padding(
              padding: EdgeInsets.fromLTRB(w * .03, w * .075, w * .03, w * .03),
              child: CoverArt(vinyl: v, radius: 2),
            ),
            // Borde superior negro de la caja (el que se ve de lejos).
            Positioned(left: 0, right: 0, top: 0, height: w * .06, child: const ColoredBox(color: Color(0xFF0A0A0B))),
            Positioned(
              left: 0,
              right: 0,
              top: w * .06,
              height: w * .02,
              child: const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x66FFFFFF), Color(0x00FFFFFF)]))),
            ),
            // Brillo de la tapa transparente.
            IgnorePointer(
              child: DecoratedBox(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0x38FFFFFF), Color(0x00FFFFFF), Color(0x12FFFFFF)], stops: [0, .5, 1]),
                ),
              ),
            ),
            if (dim > 0) ColoredBox(color: Colors.black.withOpacity(dim)),
          ]),
        ),
      ),
    );
  }
}
