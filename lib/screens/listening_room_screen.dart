import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../audio/player_service.dart';
import '../data/room_weather.dart';
import '../data/vinyl_store.dart';
import '../models/vinyl.dart';
import '../widgets/cover_art.dart';
import '../widgets/menu_icons.dart';

/// Sala de escucha: una ventana con el cielo y el clima reales de tu ciudad (hora local),
/// un póster con la portada de lo que suena y un tocadiscos con luz cálida de lámpara.
class ListeningRoomScreen extends StatefulWidget {
  const ListeningRoomScreen({super.key, required this.store});
  final VinylStore store;

  @override
  State<ListeningRoomScreen> createState() => _ListeningRoomScreenState();
}

class _ListeningRoomScreenState extends State<ListeningRoomScreen> with SingleTickerProviderStateMixin {
  final _ps = PlayerService.instance;
  late final Ticker _tick;
  double _t = 0;
  Duration _last = Duration.zero;

  @override
  void initState() {
    super.initState();
    _tick = createTicker((d) {
      _t += ((d - _last).inMicroseconds / 1e6).clamp(0.0, .1);
      _last = d;
      setState(() {});
    })
      ..start();
    RoomWeather.load().then((_) => RoomWeather.refresh());
  }

  @override
  void dispose() {
    _tick.dispose();
    super.dispose();
  }

  Future<void> _askCity() async {
    final ctrl = TextEditingController(text: RoomWeather.city.value);
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Ciudad de la ventana'),
        content: TextField(controller: ctrl, autofocus: true, decoration: const InputDecoration(hintText: 'Ciudad')),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.of(ctx).pop(ctrl.text.trim()), child: const Text('Aceptar')),
        ],
      ),
    );
    if (name == null || name.isEmpty) return;
    final ok = await RoomWeather.setCity(name);
    if (!ok && mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No encontré esa ciudad')));
  }

  Future<void> _toggle() async {
    if (_ps.player.playing) {
      await _ps.player.pause();
    } else {
      await _ps.player.play();
    }
  }

  @override
  Widget build(BuildContext context) {
    final playing = _ps.nowPlaying.value;
    final discs = [for (final v in widget.store.items) if (!v.isDivider && v.hasAudio && !v.single) v];
    final hour = RoomWeather.hour.value;
    final night = hour < 6.2 || hour > 19.8;
    return Scaffold(
      backgroundColor: const Color(0xFF17110D),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: const Text('Sala de escucha'),
        actions: [
          ValueListenableBuilder<double?>(
            valueListenable: RoomWeather.temp,
            builder: (_, t, __) => Center(child: Text(t == null ? '' : '${t.round()}°  ', style: const TextStyle(color: Colors.white70))),
          ),
        ],
      ),
      body: Stack(children: [
        Column(children: [
          Expanded(
            flex: 6,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Row(children: [
                Expanded(
                  flex: 5,
                  child: GestureDetector(
                    onTap: _askCity,
                    child: ValueListenableBuilder<int>(
                      valueListenable: RoomWeather.code,
                      builder: (_, code, __) => Container(
                        decoration: BoxDecoration(
                          border: Border.all(color: const Color(0xFF3B2A1C), width: 8),
                          borderRadius: BorderRadius.circular(4),
                          boxShadow: const [BoxShadow(color: Colors.black87, blurRadius: 14, offset: Offset(0, 6))],
                        ),
                        child: ClipRect(child: CustomPaint(painter: _WindowPainter(hour, code, _t), size: Size.infinite)),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(flex: 3, child: _poster(playing)),
              ]),
            ),
          ),
          // Mesa con el tocadiscos
          Container(
            height: 120,
            decoration: const BoxDecoration(
              gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF5B3D26), Color(0xFF2A1B10)]),
              border: Border(top: BorderSide(color: Color(0xFF7A5636), width: 3)),
            ),
            child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
              const SizedBox(width: 120, child: MenuIconCard(kind: MenuIconKind.turntable, label: '')),
              Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                SizedBox(
                  width: 190,
                  child: Text(playing?.title ?? 'Elige un disco',
                      maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w800)),
                ),
                const SizedBox(height: 6),
                IconButton.filled(
                  onPressed: playing == null ? null : _toggle,
                  icon: Icon(_ps.player.playing ? Icons.pause : Icons.play_arrow),
                ),
              ]),
            ]),
          ),
          SizedBox(
            height: 104,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.all(10),
              itemCount: discs.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (_, i) => GestureDetector(
                onTap: () => _ps.start(discs[i]),
                child: SizedBox(width: 84, child: CoverArt(vinyl: discs[i], radius: 6)),
              ),
            ),
          ),
        ]),
        // Luz de la lámpara: de noche la sala se oscurece y queda un halo cálido.
        IgnorePointer(
          child: AnimatedOpacity(
            opacity: night ? 1 : 0,
            duration: const Duration(seconds: 2),
            child: Container(
              decoration: const BoxDecoration(
                gradient: RadialGradient(
                  center: Alignment(.55, .3),
                  radius: 1.0,
                  colors: [Color(0x22FFB347), Color(0xAA000000)],
                ),
              ),
            ),
          ),
        ),
      ]),
    );
  }

  /// Póster enmarcado con la portada de lo que suena (cambia con el disco).
  Widget _poster(Vinyl? v) {
    return Center(
      child: Transform.rotate(
        angle: -.03,
        child: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: const Color(0xFFEFE8D8),
            border: Border.all(color: const Color(0xFF2A1B10), width: 6),
            boxShadow: const [BoxShadow(color: Colors.black87, blurRadius: 12, offset: Offset(0, 6))],
          ),
          child: AspectRatio(
            aspectRatio: .75,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 900),
              child: v == null
                  ? const Center(key: ValueKey('none'), child: Icon(Icons.album, size: 48, color: Colors.black38))
                  : SizedBox.expand(key: ValueKey(v.id), child: CoverArt(vinyl: v, radius: 0)),
            ),
          ),
        ),
      ),
    );
  }
}

class _WindowPainter extends CustomPainter {
  _WindowPainter(this.hour, this.code, this.t);
  final double hour;
  final int code;
  final double t;

  static const _keys = <(double, Color, Color)>[
    (0, Color(0xFF0B1026), Color(0xFF16213F)),
    (5, Color(0xFF0F1735), Color(0xFF24305A)),
    (6.5, Color(0xFF3B4A7A), Color(0xFFF2A65A)),
    (8, Color(0xFF5BA8E6), Color(0xFFBFE3F7)),
    (16.5, Color(0xFF5BA8E6), Color(0xFFBFE3F7)),
    (18.5, Color(0xFF7A5C9E), Color(0xFFF07B4F)),
    (20, Color(0xFF1A2147), Color(0xFF3A3A70)),
    (21, Color(0xFF0B1026), Color(0xFF16213F)),
    (24, Color(0xFF0B1026), Color(0xFF16213F)),
  ];

  (Color, Color) _sky() {
    for (var i = 0; i < _keys.length - 1; i++) {
      final a = _keys[i], b = _keys[i + 1];
      if (hour >= a.$1 && hour <= b.$1) {
        final k = (hour - a.$1) / (b.$1 - a.$1);
        return (Color.lerp(a.$2, b.$2, k)!, Color.lerp(a.$3, b.$3, k)!);
      }
    }
    return (_keys.first.$2, _keys.first.$3);
  }

  double get _cloud => switch (code) {
        0 => 0.0,
        1 => .2,
        2 => .5,
        3 => .85,
        _ => 1.0,
      };
  bool get _rain => (code >= 51 && code <= 67) || (code >= 80 && code <= 82) || code >= 95;
  bool get _snow => (code >= 71 && code <= 77) || code == 85 || code == 86;
  bool get _storm => code >= 95;

  @override
  void paint(Canvas c, Size s) {
    final r = Offset.zero & s;
    final (top, bot) = _sky();
    final gray = Color.lerp(const Color(0xFF5C6470), const Color(0xFF2A2F38), hour < 6 || hour > 20 ? .7 : 0)!;
    final k = (_rain || _snow || code >= 45) ? .65 : _cloud * .35;
    c.drawRect(r, Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color.lerp(top, gray, k)!, Color.lerp(bot, gray, k)!]).createShader(r));
    final night = hour < 6.2 || hour > 19.8;
    // Estrellas
    if (night && _cloud < .7) {
      final rnd = math.Random(5);
      for (var i = 0; i < 50; i++) {
        final tw = .5 + .5 * math.sin(t * 2 + i);
        c.drawCircle(Offset(rnd.nextDouble() * s.width, rnd.nextDouble() * s.height * .6), 1 + rnd.nextDouble() * 1.2,
            Paint()..color = Colors.white.withOpacity((.3 + .6 * tw) * (1 - _cloud)));
      }
    }
    // Sol o luna siguiendo la hora
    final day = hour >= 6 && hour <= 18;
    final f = day ? (hour - 6) / 12 : ((hour >= 18 ? hour - 18 : hour + 6) / 12);
    final p = Offset(s.width * (.12 + .76 * f), s.height * (.72 - .58 * math.sin(math.pi * f)));
    final vis = (1 - _cloud * .85).clamp(0.0, 1.0);
    if (day) {
      c.drawCircle(p, s.width * .12, Paint()..color = const Color(0xFFFFE9A0).withOpacity(.35 * vis)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18));
      c.drawCircle(p, s.width * .055, Paint()..color = const Color(0xFFFFF1B8).withOpacity(vis));
    } else {
      c.drawCircle(p, s.width * .05, Paint()..color = const Color(0xFFEFF2FF).withOpacity(vis));
      c.drawCircle(p + Offset(s.width * .02, -s.width * .01), s.width * .045, Paint()..color = Color.lerp(top, bot, .3)!.withOpacity(vis));
    }
    // Nubes
    final nClouds = (_cloud * 6).round();
    for (var i = 0; i < nClouds; i++) {
      final x = ((i * .23 + t * (.012 + i * .002)) % 1.3 - .15) * s.width;
      final y = s.height * (.12 + (i % 3) * .14);
      final col = Color.lerp(Colors.white, gray, k)!.withOpacity(.85);
      for (final o in const [Offset(0, 0), Offset(.07, -.02), Offset(.14, 0), Offset(.07, .03)]) {
        c.drawCircle(Offset(x + o.dx * s.width, y + o.dy * s.height), s.width * .07, Paint()..color = col..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6));
      }
    }
    // Niebla
    if (code == 45 || code == 48) c.drawRect(r, Paint()..color = Colors.white.withOpacity(.35));
    // Lluvia / nieve
    if (_rain) {
      final rnd = math.Random(9);
      final paint = Paint()..color = const Color(0xCCBFD6EE)..strokeWidth = 1.4;
      for (var i = 0; i < 70; i++) {
        final x = rnd.nextDouble() * s.width;
        final y = ((rnd.nextDouble() + t * (1.2 + rnd.nextDouble())) % 1.0) * s.height;
        c.drawLine(Offset(x, y), Offset(x - 3, y + 12), paint);
      }
    }
    if (_snow) {
      final rnd = math.Random(11);
      for (var i = 0; i < 50; i++) {
        final x = (rnd.nextDouble() + math.sin(t + i) * .02) * s.width;
        final y = ((rnd.nextDouble() + t * (.12 + rnd.nextDouble() * .1)) % 1.0) * s.height;
        c.drawCircle(Offset(x, y), 1.6 + rnd.nextDouble() * 1.4, Paint()..color = Colors.white.withOpacity(.9));
      }
    }
    if (_storm && math.sin(t * 1.3) * math.sin(t * 7.1) > .93) c.drawRect(r, Paint()..color = Colors.white.withOpacity(.45));
    // Horizonte de edificios
    final bld = Paint()..color = Color.lerp(const Color(0xFF1B1E26), const Color(0xFF08090D), night ? 1 : 0)!;
    final rnd = math.Random(3);
    var x = 0.0;
    while (x < s.width) {
      final w = s.width * (.07 + rnd.nextDouble() * .08);
      final h = s.height * (.14 + rnd.nextDouble() * .2);
      c.drawRect(Rect.fromLTWH(x, s.height - h, w, h), bld);
      if (night) {
        for (var wy = s.height - h + 8; wy < s.height - 6; wy += 14) {
          for (var wx = x + 5; wx < x + w - 6; wx += 10) {
            if (rnd.nextDouble() > .6) c.drawRect(Rect.fromLTWH(wx, wy, 4, 6), Paint()..color = const Color(0xFFFFD27A).withOpacity(.8));
          }
        }
      }
      x += w + 2;
    }
    // Marco de la ventana (travesaños) y reflejo
    final fr = Paint()..color = const Color(0xFF2A1B10)..strokeWidth = 6;
    c.drawLine(Offset(s.width / 2, 0), Offset(s.width / 2, s.height), fr);
    c.drawLine(Offset(0, s.height * .45), Offset(s.width, s.height * .45), fr);
    final glare = Path()..moveTo(s.width * .1, 0)..lineTo(s.width * .3, 0)..lineTo(s.width * .12, s.height)..lineTo(0, s.height)..close();
    c.drawPath(glare, Paint()..color = Colors.white.withOpacity(.06));
  }

  @override
  bool shouldRepaint(covariant _WindowPainter old) => true;
}
