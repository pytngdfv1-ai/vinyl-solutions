import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../data/vinyl_store.dart';
import 'home_screen.dart';

/// Inicio: disco girando con el icono como etiqueta, brazo que baja y una pista que avanza
/// mientras carga; todo respira suavemente. Al terminar, el menú aparece con un desvanecimiento.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, required this.store, required this.ready});
  final VinylStore store;
  final Future<void> ready;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 3))..repeat();
  final _sw = Stopwatch()..start();
  bool _ready = false, _gone = false;
  double _finish = -1; // segundos en que terminó la carga

  @override
  void initState() {
    super.initState();
    Future.any<void>([widget.ready, Future<void>.delayed(const Duration(seconds: 9))]).whenComplete(() {
      _ready = true;
    });
    _c.addListener(_tick);
  }

  void _tick() {
    final t = _sw.elapsedMilliseconds / 1000;
    if (_ready && _finish < 0 && t > 2.0) _finish = t;
    if (_finish >= 0 && t - _finish > .5 && !_gone && mounted) {
      _gone = true;
      Navigator.of(context).pushReplacement(PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 500),
        pageBuilder: (_, __, ___) => HomeScreen(store: widget.store),
        transitionsBuilder: (_, a, __, child) => FadeTransition(opacity: a, child: child),
      ));
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0B0B10),
      body: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final t = _sw.elapsedMilliseconds / 1000;
          final breathe = 1 + .018 * math.sin(t * 2.2);
          final drop = Curves.easeOutCubic.transform((t / .9).clamp(0.0, 1.0));
          var p = (1 - math.exp(-math.max(0, t - .6) / 3.2)) * .9;
          if (_finish >= 0) p = (.9 + (t - _finish) / .5 * .1).clamp(0.0, 1.0);
          final name = Curves.easeIn.transform(((t - .5) / .8).clamp(0.0, 1.0));
          return LayoutBuilder(builder: (context, c) {
            final d = math.min(c.maxWidth * .74, c.maxHeight * .46);
            return Center(
              child: Transform.scale(
                scale: breathe,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: d * 1.3,
                      height: d * 1.15,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          Positioned(
                            left: 0,
                            bottom: 0,
                            width: d,
                            height: d,
                            child: Transform.rotate(
                              angle: _c.value * 2 * math.pi,
                              child: Stack(
                                alignment: Alignment.center,
                                children: [
                                  CustomPaint(size: Size.square(d), painter: _DiscPainter()),
                                  ClipOval(child: Image.asset('assets/icon/app_icon.png', width: d * .4, height: d * .4, fit: BoxFit.cover)),
                                ],
                              ),
                            ),
                          ),
                          Positioned.fill(child: CustomPaint(painter: _ArmPainter(d, drop, p))),
                        ],
                      ),
                    ),
                    SizedBox(height: d * .12),
                    Opacity(
                      opacity: name,
                      child: const Text('Mi Biblioteca',
                          style: TextStyle(color: Color(0xFFEBDDBF), fontSize: 26, fontWeight: FontWeight.w300, letterSpacing: 2)),
                    ),
                  ],
                ),
              ),
            );
          });
        },
      ),
    );
  }
}

class _DiscPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final o = s.center(Offset.zero), r = s.width / 2;
    canvas.drawCircle(o, r, Paint()..color = const Color(0xFF101014));
    for (var k = .46; k < .98; k += .03) {
      canvas.drawCircle(o, r * k, Paint()..style = PaintingStyle.stroke..strokeWidth = .8..color = const Color(0x1AFFFFFF));
    }
    canvas.drawCircle(
      o,
      r,
      Paint()
        ..shader = const SweepGradient(colors: [Color(0x00FFFFFF), Color(0x2EFFFFFF), Color(0x00FFFFFF), Color(0x2EFFFFFF), Color(0x00FFFFFF)])
            .createShader(Rect.fromCircle(center: o, radius: r)),
    );
    canvas.drawCircle(o, r, Paint()..style = PaintingStyle.stroke..strokeWidth = 2..color = const Color(0xFF2A2A31));
  }

  @override
  bool shouldRepaint(covariant _DiscPainter o) => false;
}

class _ArmPainter extends CustomPainter {
  _ArmPainter(this.d, this.drop, this.p);
  final double d, drop, p;

  @override
  void paint(Canvas canvas, Size s) {
    final r = d / 2;
    final c = Offset(r, s.height - r); // centro del disco
    // pista que avanza (surco brillante)
    final groove = Rect.fromCircle(center: c, radius: r * .83);
    canvas.drawArc(groove, -math.pi / 2, 2 * math.pi * p, false,
        Paint()..style = PaintingStyle.stroke..strokeWidth = 3..strokeCap = StrokeCap.round..color = const Color(0xFFEBDDBF));
    // brazo: pivote arriba a la derecha, la aguja va del borde hacia el centro
    final pivot = Offset(c.dx + r * 1.12, c.dy - r * 1.02);
    final a = -math.pi / 5;
    final rad = r * (.93 - .5 * p);
    final lift = (1 - drop);
    final tip = c + Offset(math.cos(a), math.sin(a)) * rad + Offset(r * .22, -r * .3) * lift;
    canvas.drawCircle(tip + const Offset(2, 6), 5, Paint()..color = Color.fromRGBO(0, 0, 0, .35 * drop));
    final arm = Paint()..color = const Color(0xFFC9CCD2)..strokeWidth = 6..strokeCap = StrokeCap.round;
    canvas.drawLine(pivot, tip, arm);
    canvas.drawCircle(pivot, 11, Paint()..color = const Color(0xFF8D9098));
    canvas.drawCircle(pivot, 4, Paint()..color = const Color(0xFF2A2A31));
    canvas.drawCircle(tip, 6, Paint()..color = const Color(0xFFEBDDBF));
  }

  @override
  bool shouldRepaint(covariant _ArmPainter o) => true;
}
