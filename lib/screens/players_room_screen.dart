import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../data/tilt.dart';
import '../data/vinyl_store.dart';
import '../models/vinyl.dart';
import '../widgets/cover_art.dart';
import '../widgets/menu_icons.dart';

/// Sala de reproductores: vitrina con todos los reproductores sobre estantes iluminados y
/// pósters con portadas de tu biblioteca en la pared. Tocar un reproductor lo abre.
class PlayersRoomScreen extends StatefulWidget {
  const PlayersRoomScreen({super.key, required this.store, required this.onOpen});
  final VinylStore store;

  /// Abre el reproductor elegido (índice del menú principal).
  final void Function(int index) onOpen;

  @override
  State<PlayersRoomScreen> createState() => _PlayersRoomScreenState();
}

class _PlayersRoomScreenState extends State<PlayersRoomScreen> {
  void Function()? _release;

  @override
  void initState() {
    super.initState();
    _release = Tilt.instance.acquire();
  }

  @override
  void dispose() {
    _release?.call();
    super.dispose();
  }

  // (nombre, índice del menú, icono)
  static const _players = <(String, int, MenuIconKind)>[
    ('Tocadiscos', 0, MenuIconKind.turntable),
    ('Deck de cassettes', 1, MenuIconKind.deck),
    ('Bandejas DJ', 2, MenuIconKind.dj),
    ('Cinta abierta', 3, MenuIconKind.reel),
    ('iPod', 8, MenuIconKind.ipod),
    ('Mini disc', 9, MenuIconKind.minidisc),
  ];

  List<Vinyl> _posters() {
    final with_ = [for (final v in widget.store.items) if (!v.isDivider && v.coverUrl != null && v.coverUrl!.isNotEmpty) v];
    with_.shuffle(math.Random(DateTime.now().day));
    return with_.take(4).toList();
  }

  @override
  Widget build(BuildContext context) {
    final posters = _posters();
    return Scaffold(
      backgroundColor: const Color(0xFF14100D),
      appBar: AppBar(backgroundColor: Colors.transparent, title: const Text('Sala de reproductores')),
      body: ValueListenableBuilder<Offset>(
        valueListenable: Tilt.instance.value,
        builder: (_, t, __) => LayoutBuilder(builder: (context, c) {
          return Stack(children: [
            // Pared con foco de luz que sigue la inclinación
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: Alignment(t.dx * -.4, -.4 + t.dy * .3),
                    radius: 1.1,
                    colors: const [Color(0xFF3A2C22), Color(0xFF110D0A)],
                  ),
                ),
              ),
            ),
            // Letrero de neón
            Positioned(
              top: 6,
              left: 0,
              right: 0,
              child: Center(
                child: Text(
                  'HI-FI ROOM',
                  style: TextStyle(
                    color: const Color(0xFFFF7BB5),
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 6,
                    shadows: [Shadow(color: const Color(0xFFFF3D93).withOpacity(.9), blurRadius: 14), const Shadow(color: Color(0xFFFF3D93), blurRadius: 4)],
                  ),
                ),
              ),
            ),
            // Pósters
            Positioned(
              top: 52,
              left: 14,
              right: 14,
              height: c.maxHeight * .2,
              child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                for (var i = 0; i < posters.length; i++)
                  Transform.translate(
                    offset: Offset(t.dx * (i.isEven ? 4 : -4), t.dy * 3),
                    child: Transform.rotate(
                      angle: (i.isEven ? -1 : 1) * .04,
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEFE8D8),
                          border: Border.all(color: const Color(0xFF1B120B), width: 4),
                          boxShadow: const [BoxShadow(color: Colors.black87, blurRadius: 8, offset: Offset(0, 4))],
                        ),
                        child: AspectRatio(aspectRatio: .8, child: CoverArt(vinyl: posters[i], radius: 0)),
                      ),
                    ),
                  ),
              ]),
            ),
            // Vitrina: dos estantes de vidrio
            Positioned(
              left: 12,
              right: 12,
              top: c.maxHeight * .30,
              bottom: 12,
              child: Container(
                decoration: BoxDecoration(
                  border: Border.all(color: const Color(0xFF6E5238), width: 6),
                  borderRadius: BorderRadius.circular(6),
                  color: const Color(0xFF0B0907).withOpacity(.55),
                ),
                child: Stack(children: [
                  Column(children: [
                    for (var row = 0; row < 3; row++)
                      Expanded(
                        child: Column(children: [
                          Expanded(
                            child: Row(children: [
                              for (final p in _players.skip(row * 2).take(2))
                                Expanded(
                                  child: GestureDetector(
                                    onTap: () {
                                      Navigator.of(context).pop();
                                      widget.onOpen(p.$2);
                                    },
                                    child: Padding(
                                      padding: const EdgeInsets.fromLTRB(8, 6, 8, 0),
                                      child: MenuIconCard(kind: p.$3, label: p.$1),
                                    ),
                                  ),
                                ),
                            ]),
                          ),
                          // estante de vidrio con borde luminoso
                          Container(
                            height: 6,
                            decoration: const BoxDecoration(
                              gradient: LinearGradient(colors: [Color(0x00A7E3FF), Color(0xAAA7E3FF), Color(0x00A7E3FF)]),
                            ),
                          ),
                        ]),
                      ),
                  ]),
                  // Reflejo del vidrio
                  Positioned.fill(
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment(-1 + t.dx * .6, -1),
                            end: Alignment(1 + t.dx * .6, 1),
                            colors: const [Color(0x22FFFFFF), Color(0x00FFFFFF), Color(0x00FFFFFF), Color(0x14FFFFFF)],
                            stops: const [0, .35, .7, 1],
                          ),
                        ),
                      ),
                    ),
                  ),
                ]),
              ),
            ),
          ]);
        }),
      ),
    );
  }
}
