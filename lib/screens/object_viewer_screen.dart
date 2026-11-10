import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../data/objects3d.dart';
import '../models/vinyl.dart';
import '../widgets/cassette_3d.dart';
import '../widgets/cassette_card.dart';
import '../widgets/cover_art.dart';

/// Visor del objeto: toca o arrastra para darlo vuelta (frente / trasera con los temas)
/// y saca el disco de la funda o el cassette de la caja para ver su etiqueta.
class ObjectViewerScreen extends StatefulWidget {
  const ObjectViewerScreen({super.key, required this.vinyl});
  final Vinyl vinyl;

  @override
  State<ObjectViewerScreen> createState() => _ObjectViewerScreenState();
}

class _ObjectViewerScreenState extends State<ObjectViewerScreen> with TickerProviderStateMixin {
  late final AnimationController _flip = AnimationController(vsync: this, duration: const Duration(milliseconds: 520));
  late final AnimationController _out = AnimationController(vsync: this, duration: const Duration(milliseconds: 600));
  bool _back = false;
  bool _pulled = false;

  Vinyl get v => widget.vinyl;
  bool get _tape => v.isTape;

  @override
  void dispose() {
    _flip.dispose();
    _out.dispose();
    super.dispose();
  }

  void _toggle() {
    _back = !_back;
    _back ? _flip.forward() : _flip.reverse();
  }

  void _pull() {
    _pulled = !_pulled;
    _pulled ? _out.forward() : _out.reverse();
    setState(() {});
  }

  Widget _img(String? url, {BoxFit fit = BoxFit.cover}) {
    if (url == null) return const ColoredBox(color: Color(0xFF202026));
    return Image.file(File(Uri.parse(url).toFilePath()), fit: fit, errorBuilder: (_, __, ___) => const ColoredBox(color: Color(0xFF202026)));
  }

  Widget _frontFace() => _tape
      ? CassetteCard(vinyl: v)
      : ClipRRect(borderRadius: BorderRadius.circular(6), child: CoverArt(vinyl: v, radius: 0));

  Widget _backFace() {
    final real = backCoverOf(v);
    final gen = Objects3D.pathOf(v.id, _tape ? 'back_tape' : 'back_disc');
    final url = gen ?? real;
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: url == null
          ? Container(color: const Color(0xFF202026), padding: const EdgeInsets.all(12), child: Text(v.tracks.join('\n'), style: const TextStyle(fontSize: 11)))
          : (url.startsWith('file:') ? _img(url) : buildCoverImage(url, cacheWidth: 700, fallback: const ColoredBox(color: Color(0xFF202026)))),
    );
  }

  @override
  Widget build(BuildContext context) {
    final label = Objects3D.pathOf(v.id, _tape ? 'label_tape' : 'label_disc');
    final title = v.single && v.tracks.isNotEmpty ? v.tracks.first : v.title;
    return Scaffold(
      backgroundColor: const Color(0xFF08080B),
      appBar: AppBar(backgroundColor: Colors.transparent, title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis)),
      body: Column(
        children: [
          Expanded(
            child: GestureDetector(
              onTap: _toggle,
              onHorizontalDragEnd: (d) {
                if ((d.primaryVelocity ?? 0).abs() > 150) _toggle();
              },
              child: Center(
                child: AspectRatio(
                  aspectRatio: _tape ? .63 : 1,
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: AnimatedBuilder(
                      animation: Listenable.merge([_flip, _out]),
                      builder: (_, __) {
                        final a = Curves.easeInOut.transform(_flip.value) * math.pi;
                        final showBack = a > math.pi / 2;
                        final sleeve = Transform(
                          alignment: Alignment.center,
                          transform: Matrix4.identity()
                            ..setEntry(3, 2, .0012)
                            ..rotateY(a),
                          child: showBack
                              ? Transform(alignment: Alignment.center, transform: Matrix4.rotationY(math.pi), child: _backFace())
                              : _frontFace(),
                        );
                        final o = Curves.easeOut.transform(_out.value);
                        // Lo que sale: disco (redondo) o cassette (etiqueta), por detrás de la funda.
                        final inner = _tape
                            ? FractionallySizedBox(
                                widthFactor: .86,
                                heightFactor: .42,
                                child: ClipRRect(borderRadius: BorderRadius.circular(6), child: _img(label)),
                              )
                            : FractionallySizedBox(
                                widthFactor: .96,
                                heightFactor: .96,
                                child: DecoratedBox(
                                  decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFF0C0C0E)),
                                  child: Padding(
                                    padding: EdgeInsets.all(MediaQuery.of(context).size.width * .0 + 0),
                                    child: FractionallySizedBox(
                                      widthFactor: .4,
                                      heightFactor: .4,
                                      child: ClipOval(child: _img(label)),
                                    ),
                                  ),
                                ),
                              );
                        return Stack(
                          alignment: Alignment.center,
                          clipBehavior: Clip.none,
                          children: [
                            if (_out.value > 0)
                              Positioned.fill(
                                child: FractionalTranslation(
                                  translation: _tape ? Offset(0, -.55 * o) : Offset(.5 * o, 0),
                                  child: inner,
                                ),
                              ),
                            sleeve,
                          ],
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  OutlinedButton.icon(onPressed: _toggle, icon: const Icon(Icons.flip), label: const Text('Dar vuelta')),
                  const SizedBox(width: 12),
                  OutlinedButton.icon(
                    onPressed: _pull,
                    icon: Icon(_tape ? Icons.album_outlined : Icons.album),
                    label: Text(_pulled ? 'Guardar' : (_tape ? 'Sacar cassette' : 'Sacar disco')),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
