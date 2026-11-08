import 'package:flutter/material.dart';

import '../data/vinyl_store.dart';
import '../models/vinyl.dart';
import '../widgets/cassette_card.dart';
import '../widgets/cover_art.dart';
import 'library_actions.dart';
import 'reel_screen.dart';

enum PlayMode { disc, cassette, reel }

/// Toda la biblioteca vista para un tipo de reproductor:
/// discos (álbumes y sueltos en disco), cassettes (en cassette) o carrete (todo).
class ModeScreen extends StatefulWidget {
  const ModeScreen({super.key, required this.store, required this.mode});
  final VinylStore store;
  final PlayMode mode;

  @override
  State<ModeScreen> createState() => _ModeScreenState();
}

class _ModeScreenState extends State<ModeScreen> {
  int _f = 0; // 0 todo, 1 álbumes, 2 sueltos

  String get _title => switch (widget.mode) {
        PlayMode.disc => 'Tocadiscos',
        PlayMode.cassette => 'Deck de cassettes',
        PlayMode.reel => 'Cinta abierta',
      };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(_title)),
      body: AnimatedBuilder(
        animation: widget.store,
        builder: (context, _) {
          final items = widget.store.items.where((v) {
            if (v.isDivider) return false;
            if (widget.mode == PlayMode.disc && v.cassette) return false;
            if (widget.mode == PlayMode.cassette && !v.cassette) return false;
            if (_f == 1 && v.single) return false;
            if (_f == 2 && !v.single) return false;
            return true;
          }).toList()
            ..sort((a, b) => a.artist.toLowerCase().compareTo(b.artist.toLowerCase()));
          final cass = widget.mode == PlayMode.cassette;
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(8),
                child: SegmentedButton<int>(
                  segments: const [
                    ButtonSegment(value: 0, label: Text('Todo')),
                    ButtonSegment(value: 1, label: Text('Álbumes')),
                    ButtonSegment(value: 2, label: Text('Sueltos')),
                  ],
                  selected: {_f},
                  onSelectionChanged: (s) => setState(() => _f = s.first),
                ),
              ),
              Expanded(
                child: items.isEmpty
                    ? const Center(child: Text('Nada aquí', style: TextStyle(color: Colors.white60)))
                    : GridView.builder(
                        padding: const EdgeInsets.all(12),
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 3,
                          crossAxisSpacing: 10,
                          mainAxisSpacing: 12,
                          childAspectRatio: cass ? 0.55 : 0.78,
                        ),
                        itemCount: items.length,
                        itemBuilder: (_, i) => _Tile(
                          v: items[i],
                          cassette: cass || (widget.mode == PlayMode.reel && items[i].cassette),
                          onTap: () {
                            if (widget.mode == PlayMode.reel) {
                              Navigator.of(context)
                                  .push(MaterialPageRoute<void>(builder: (_) => ReelScreen(vinyl: items[i])));
                            } else {
                              openStage(context, widget.store, items[i]);
                            }
                          },
                        ),
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.v, required this.cassette, required this.onTap});
  final Vinyl v;
  final bool cassette;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        children: [
          Expanded(
            child: cassette
                ? CassetteCard(vinyl: v)
                : AspectRatio(
                    aspectRatio: 1,
                    child: ClipRRect(borderRadius: BorderRadius.circular(4), child: CoverArt(vinyl: v, radius: 0)),
                  ),
          ),
          const SizedBox(height: 4),
          Text(v.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11)),
        ],
      ),
    );
  }
}
