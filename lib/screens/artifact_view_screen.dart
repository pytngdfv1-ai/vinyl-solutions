import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../data/play_mode.dart';
import '../data/vinyl_store.dart';
import '../models/vinyl.dart';
import '../widgets/cover_art.dart';
import '../widgets/vinyl_disc.dart';
import 'cd_gallery_screen.dart';
import 'library_actions.dart';

/// Visor del artefacto (estuche / funda / caja) en Flutter puro: se gira con el dedo y se saca su contenido.
class ArtifactViewScreen extends StatefulWidget {
  const ArtifactViewScreen({super.key, required this.store, required this.v, required this.kind, this.mode});
  final VinylStore store;
  final Vinyl v;
  final GalleryKind kind;
  final PlayMode? mode;

  @override
  State<ArtifactViewScreen> createState() => _ArtifactViewScreenState();
}

class _ArtifactViewScreenState extends State<ArtifactViewScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _open = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));
  double _ry = -.35, _rx = .12;

  @override
  void dispose() {
    _open.dispose();
    super.dispose();
  }

  void _toggle() => _open.status == AnimationStatus.completed || _open.status == AnimationStatus.forward ? _open.reverse() : _open.forward();

  void _play() {
    final m = widget.mode ?? switch (widget.kind) { GalleryKind.cd => PlayMode.cd, GalleryKind.cassette => PlayMode.cassette, GalleryKind.vinyl => PlayMode.disc };
    ViewMode.current = m;
    openStage(context, widget.store, widget.v).then((_) => ViewMode.current = m);
  }

  Widget _content(double w) {
    final v = widget.v;
    switch (widget.kind) {
      case GalleryKind.vinyl:
        final d = w * (v.single ? .96 : .97);
        return VinylDisc(vinyl: v, diameter: d, spin: 0, labelRatio: v.single ? .48 : .33, tracks: 10);
      case GalleryKind.cd:
        final d = w * .9;
        return SizedBox(
          width: d,
          height: d,
          child: Stack(alignment: Alignment.center, children: [
            ClipOval(child: SizedBox(width: d, height: d, child: CoverArt(vinyl: v, radius: 0))),
            Container(width: d, height: d, decoration: BoxDecoration(shape: BoxShape.circle, gradient: SweepGradient(colors: [Colors.white.withOpacity(.35), Colors.white.withOpacity(.05), Colors.white.withOpacity(.35), Colors.white.withOpacity(.05), Colors.white.withOpacity(.35)]))),
            Container(width: d * .3, height: d * .3, decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xCCDDDDDD))),
            Container(width: d * .12, height: d * .12, decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFF0B0C0D))),
          ]),
        );
      case GalleryKind.cassette:
        final cw = w * .92, ch = cw * .63;
        return Container(
          width: cw,
          height: ch,
          decoration: BoxDecoration(color: const Color(0xFF2A2B2D), borderRadius: BorderRadius.circular(8), border: Border.all(color: Colors.white24)),
          child: Stack(children: [
            Positioned(left: cw * .08, right: cw * .08, top: ch * .1, height: ch * .5, child: ClipRRect(borderRadius: BorderRadius.circular(4), child: CoverArt(vinyl: v, radius: 0))),
            Positioned(left: cw * .24, bottom: ch * .08, child: _hub(ch * .22)),
            Positioned(right: cw * .24, bottom: ch * .08, child: _hub(ch * .22)),
          ]),
        );
    }
  }

  Widget _hub(double d) => Container(width: d, height: d, decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white, border: Border.all(color: Colors.black54, width: d * .2)));

  @override
  Widget build(BuildContext context) {
    final v = widget.v;
    return Scaffold(
      backgroundColor: const Color(0xFF0B0C0D),
      appBar: AppBar(title: Text(v.title, maxLines: 1, overflow: TextOverflow.ellipsis)),
      body: Column(children: [
        Expanded(
          child: LayoutBuilder(builder: (context, c) {
            final ratio = galleryRatio(widget.kind);
            final w = math.min(c.maxWidth - 80, (c.maxHeight - 40) / (ratio + .9) ).clamp(160.0, 340.0);
            final cw = w * (widget.kind == GalleryKind.vinyl && v.single ? .62 : 1.0);
            return GestureDetector(
              onPanUpdate: (d) => setState(() {
                _ry = (_ry + d.delta.dx / 120).clamp(-1.0, 1.0);
                _rx = (_rx - d.delta.dy / 160).clamp(-.35, .6);
              }),
              onTap: _toggle,
              child: AnimatedBuilder(
                animation: _open,
                builder: (context, _) {
                  final t = Curves.easeInOutCubic.transform(_open.value);
                  final up = t * (widget.kind == GalleryKind.cassette ? cw * .75 : cw * .8);
                  return Center(
                    child: Transform(
                      alignment: Alignment.center,
                      transform: Matrix4.identity()..setEntry(3, 2, .0011)..rotateX(_rx)..rotateY(_ry),
                      child: SizedBox(
                        width: cw,
                        height: cw * ratio + (widget.kind == GalleryKind.cassette ? cw * .75 : cw * .8),
                        child: Stack(alignment: Alignment.bottomCenter, clipBehavior: Clip.none, children: [
                          Positioned(bottom: cw * ratio * .1 + up, child: Transform(alignment: Alignment.center, transform: Matrix4.identity()..rotateZ(t * .08), child: _content(cw))),
                          Positioned(bottom: 0, child: galleryCase(widget.kind, v, cw)),
                        ]),
                      ),
                    ),
                  );
                },
              ),
            );
          }),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('${v.artist}${v.yearLabel.isEmpty ? '' : ' · ${v.yearLabel}'}', style: const TextStyle(fontSize: 14, color: Color(0xFFBDB39A))),
            const SizedBox(height: 4),
            const Text('Gira con el dedo · toca para sacar o guardar', style: TextStyle(fontSize: 11, color: Colors.white54)),
            const SizedBox(height: 8),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              OutlinedButton.icon(
                onPressed: _toggle,
                icon: const Icon(Icons.unarchive_outlined, size: 18),
                label: Text(widget.kind == GalleryKind.cassette ? 'Sacar / guardar' : 'Sacar / guardar'),
              ),
              const SizedBox(width: 8),
              FilledButton.icon(onPressed: _play, icon: const Icon(Icons.play_arrow_rounded), label: const Text('Reproducir')),
            ]),
          ]),
        ),
      ]),
    );
  }
}
